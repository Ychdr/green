/*==============================================================================
  双向固定效应：穷举控制变量组合，仅按 GF 显著性筛选

  默认候选池为论文冻结的八项控制变量：
  GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin

  对八项变量的全部非空子集进行回归，共 2^8-1=255 个组合。
  唯一保留条件：GF p < gf_cutoff。
  控制变量自身显著性、within R2 和联合检验结果只报告，不作为约束。

  固定效应：城市 FE + 年份 FE
  标准误：城市层面聚类稳健标准误
==============================================================================*/

clear all
set more off
set matsize 10000
set maxvar 10000

* ============================== 路径与变量 ==============================
global data_path   "/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx"
global output_path "/Users/feiyang/Desktop/实证研究"

global y "LCEE"
global x "GF"

* 穷举范围：这 8 个控制变量的全部非空组合
global screening_controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

* *** p<0.01，** p<0.05，* p<0.10，因此以 10% 为保留阈值
local gf_cutoff = 0.10

capture log close
log using "$output_path/FE筛选_增强版.log", replace

* ============================== 导入与检查 ==============================
import excel "$data_path", firstrow clear

capture confirm variable Cityname Year $y $x
if _rc != 0 {
    display as error "数据中缺少 Cityname、Year、$y 或 $x，请检查变量名。"
    capture log close
    exit 111
}

foreach v of global screening_controls {
    capture confirm variable `v'
    if _rc != 0 {
        display as error "候选控制变量 `v' 不存在。"
        capture log close
        exit 111
    }
}

encode Cityname, gen(city_id)
xtset city_id Year

local k_controls : word count $screening_controls

* 33 个变量会产生约 85.9 亿个组合；设置保护阈值，防止误改后失控运行
if `k_controls' > 15 {
    display as error "候选变量共 `k_controls' 个，组合数过大。请把 screening_controls 缩小到 15 个以内。"
    capture log close
    exit 498
}

local total_combinations = 2^`k_controls' - 1

display as text _n "================================================"
display as text "候选控制变量: $screening_controls"
display as text "控制变量数: `k_controls'"
display as text "需要穷举的非空组合数: `total_combinations'"
display as text "唯一筛选条件: GF p < `gf_cutoff'"
display as text "================================================"

* ============================== 穷举全部组合 ==============================
tempname combo_results
postfile `combo_results' long combo_id int nc str244 controls double gf_coef gf_se gf_p r2_w model_p long N using "$output_path/screening_results_fe.dta", replace

local regression_failures = 0
local retained_models = 0

forvalues mask = 1/`total_combinations' {
    local controls ""
    local nc = 0

    * mask 的每个二进制位表示相应控制变量是否进入本次回归
    forvalues j = 1/`k_controls' {
        local bit = 2^(`j' - 1)
        if mod(floor(`mask' / `bit'), 2) == 1 {
            local v : word `j' of $screening_controls
            local controls "`controls' `v'"
            local nc = `nc' + 1
        }
    }

    local controls : list retokenize controls

    capture quietly xtreg $y $x `controls' i.Year, fe vce(cluster city_id)
    if _rc != 0 {
        local regression_failures = `regression_failures' + 1
        display as error "组合 `mask' 回归失败: `controls'，return code = " _rc
        continue
    }

    local gp    = 2 * ttail(e(df_r), abs(_b[$x] / _se[$x]))
    local gc    = _b[$x]
    local gs    = _se[$x]
    local r2w   = e(r2_w)
    local nobs  = e(N)
    local modelp = .

    capture quietly testparm $x `controls'
    if _rc == 0 local modelp = r(p)

    * 唯一筛选条件：GF 显著；不限制任何控制变量自身的 p 值
    if `gp' < `gf_cutoff' {
        post `combo_results' (`mask') (`nc') ("`controls'") (`gc') (`gs') (`gp') (`r2w') (`modelp') (`nobs')
        local retained_models = `retained_models' + 1
    }

    if mod(`mask', 50) == 0 | `mask' == `total_combinations' {
        display as text "进度: `mask'/`total_combinations'；已保留 `retained_models' 个 GF 显著组合"
    }
}

postclose `combo_results'

* ============================== 标注与导出 ==============================
use "$output_path/screening_results_fe.dta", clear

if _N == 0 {
    display as error "没有任何组合满足 GF p < `gf_cutoff'。"
    capture log close
    exit 2000
}

gen str3 gf_sig = ""
replace gf_sig = "***" if gf_p < 0.01
replace gf_sig = "**"  if gf_p >= 0.01 & gf_p < 0.05
replace gf_sig = "*"   if gf_p >= 0.05 & gf_p < 0.10

gen str20 gf_coef_sig = strtrim(string(gf_coef, "%9.4f")) + gf_sig
gen byte full_8_controls = (nc == `k_controls')

* 先按控制变量个数排列，同一数量下 GF p 值越小越靠前
sort nc gf_p
gen long result_rank = _n
order result_rank combo_id nc controls gf_coef_sig gf_coef gf_se gf_p gf_sig r2_w model_p N full_8_controls

display as text _n "================================================"
display as result "共完成 `total_combinations' 个组合；GF 显著组合 `retained_models' 个；回归失败 `regression_failures' 个。"
display as text "完整八项控制变量组合："
list controls gf_coef_sig gf_se gf_p r2_w model_p N if full_8_controls == 1, noobs abbreviate(40)
display as text "================================================"

export excel using "$output_path/FE筛选结果_增强版.xlsx", sheet("GF显著组合") firstrow(variables) replace

display as result _n "筛选完成：$output_path/FE筛选结果_增强版.xlsx"
capture log close
