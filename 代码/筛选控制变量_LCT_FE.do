/*==============================================================================
  LCT：双向固定效应下筛选 GF 显著的控制变量组合

  被解释变量：LCT
  核心解释变量：GF
  固定效应：城市 FE + 年份 FE
  标准误：城市层面聚类稳健标准误

  重要说明：
  - 33 个候选变量共有 2^33-1=8,589,934,591 个非空组合，不能完全穷举。
  - 本程序完整检验全部单变量和双变量组合；从第 3 层开始采用 beam search，
    每层保留 GF p 值最小的 beam_width 个组合继续扩展，最多加入
    max_controls 个控制变量。
  - 结果文件保存全部已测试组合，并在单独工作表筛出 GF p < gf_cutoff 的组合。
  - 控制变量自身显著性、within R2 和模型联合检验只报告，不作为筛选条件。
==============================================================================*/

clear all
set more off
set matsize 10000
set maxvar 10000

* ============================== 路径与参数 ==============================
global data_path   "/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx"
global output_path "/Users/feiyang/Desktop/实证研究"

global y "LCT"
global x "GF"

global all_controls "fin lnGDP lnPGDP lnPop lnPop_avg lnEmp2 lnEmp3 lnFirm lnProfit lnFDI lnRev lnExp lnSciExp lnEduExp lnLoan lnDeposit lnSavings lnStudent lnMobile lnInternet lnWater lnSO2 lnDust Ind1_ratio Ind2_ratio Ind3_ratio Emp2_ratio Emp3_ratio GDP_growth Pop_growth Waste_rate Solid_rate Sewage_rate"

* 论文现有八项控制变量：无论是否进入 beam 路径，均额外强制检验一次
global benchmark_controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

local gf_cutoff    = 0.10
local max_controls = 8
local beam_width   = 50

capture log close
log using "$output_path/LCT_GF控制变量组合筛选.log", replace

* ============================== 导入与检查 ==============================
import excel "$data_path", firstrow clear

capture confirm variable Cityname Year $y $x
if _rc != 0 {
    display as error "数据中缺少 Cityname、Year、$y 或 $x，请检查变量名。"
    capture log close
    exit 111
}

foreach v of global all_controls {
    capture confirm variable `v'
    if _rc != 0 {
        display as error "候选控制变量 `v' 不存在。"
        capture log close
        exit 111
    }
}

encode Cityname, gen(city_id)
xtset city_id Year

local k_controls : word count $all_controls

if `max_controls' > `k_controls' local max_controls = `k_controls'
if `beam_width' < 1 {
    display as error "beam_width 必须大于等于 1。"
    capture log close
    exit 198
}

display as text _n "================================================"
display as text "因变量: $y；核心解释变量: $x"
display as text "候选控制变量数: `k_controls'"
display as text "GF 显著性阈值: `gf_cutoff'"
display as text "最大控制变量数: `max_controls'；beam width: `beam_width'"
display as text "================================================"

* 默认数据框始终保留回归数据；frontier 数据框保存下一层需要扩展的组合
capture frame drop frontier
frame create frontier
frame frontier: clear
frame frontier: set obs 1
frame frontier: generate str244 controls = ""
frame frontier: generate int last_index = 0
frame frontier: generate double gf_p = .

tempname all_results
postfile `all_results' long test_id int nc str16 search_source str244 controls double gf_coef gf_se gf_p r2_w model_p long N byte gf_significant using "$output_path/LCT_GF_all_tested_combinations.dta", replace

local total_tested  = 0
local total_failed  = 0
local total_sig     = 0

* ============================== 分层组合搜索 ==============================
forvalues depth = 1/`max_controls' {
    frame frontier: quietly count
    local nparents = r(N)

    if `nparents' == 0 {
        display as text "第 `depth' 层没有可扩展组合，搜索提前结束。"
        continue, break
    }

    tempfile round_candidates
    tempname round_results
    postfile `round_results' str244 controls int last_index double gf_p r2_w using `round_candidates', replace

    local tested_this_depth = 0
    local sig_this_depth = 0

    forvalues p = 1/`nparents' {
        frame frontier: local parent_controls = controls[`p']
        frame frontier: local parent_last = last_index[`p']

        if `parent_last' >= `k_controls' continue

        local first_j = `parent_last' + 1

        forvalues j = `first_j'/`k_controls' {
            local add : word `j' of $all_controls
            local candidate "`parent_controls' `add'"
            local candidate : list retokenize candidate

            local total_tested = `total_tested' + 1
            local tested_this_depth = `tested_this_depth' + 1

            capture quietly xtreg $y $x `candidate' i.Year, fe vce(cluster city_id)
            if _rc != 0 {
                local total_failed = `total_failed' + 1
                continue
            }

            local gp    = 2 * ttail(e(df_r), abs(_b[$x] / _se[$x]))
            local gc    = _b[$x]
            local gs    = _se[$x]
            local r2w   = e(r2_w)
            local nobs  = e(N)
            local modelp = .

            capture quietly testparm $x `candidate'
            if _rc == 0 local modelp = r(p)

            * 所有成功回归均可竞争下一层 beam，并全部写入可审计结果
            post `round_results' ("`candidate'") (`j') (`gp') (`r2w')

            local is_sig = (`gp' < `gf_cutoff')
            post `all_results' (`total_tested') (`depth') ("beam") ("`candidate'") (`gc') (`gs') (`gp') (`r2w') (`modelp') (`nobs') (`is_sig')

            if `gp' < `gf_cutoff' {
                local total_sig = `total_sig' + 1
                local sig_this_depth = `sig_this_depth' + 1
            }
        }
    }

    postclose `round_results'

    frame frontier: use `round_candidates', clear
    frame frontier: quietly count
    local n_candidates = r(N)

    if `n_candidates' == 0 {
        display as text "第 `depth' 层没有成功估计的组合，搜索结束。"
        continue, break
    }

    * GF p 越小越优先；p 相同时 within R2 越大越优先
    frame frontier: gsort gf_p -r2_w
    local n_keep = min(`n_candidates', `beam_width')
    frame frontier: keep in 1/`n_keep'
    frame frontier: quietly summarize gf_p, meanonly
    local best_layer_p = r(min)

    display as result "第 `depth' 层：测试 `tested_this_depth' 组，GF 显著 `sig_this_depth' 组，本层最小 p=" %6.4f `best_layer_p' "，保留 `n_keep' 组进入下一层。"
}

* ============================== 强制检验理论八变量组合 ==============================
local benchmark "$benchmark_controls"
local benchmark_n : word count `benchmark'
local total_tested = `total_tested' + 1

capture quietly xtreg $y $x `benchmark' i.Year, fe vce(cluster city_id)
if _rc == 0 {
    local gp    = 2 * ttail(e(df_r), abs(_b[$x] / _se[$x]))
    local gc    = _b[$x]
    local gs    = _se[$x]
    local r2w   = e(r2_w)
    local nobs  = e(N)
    local modelp = .
    capture quietly testparm $x `benchmark'
    if _rc == 0 local modelp = r(p)

    local is_sig = (`gp' < `gf_cutoff')
    post `all_results' (`total_tested') (`benchmark_n') ("理论基准") ("`benchmark'") (`gc') (`gs') (`gp') (`r2w') (`modelp') (`nobs') (`is_sig')

    if `gp' < `gf_cutoff' {
        local total_sig = `total_sig' + 1
    }

    display as result _n "理论八变量组合：GF=" %9.4f `gc' "，p=" %6.4f `gp' "，R2_w=" %6.4f `r2w'
}
else {
    local total_failed = `total_failed' + 1
    display as error "理论八变量组合回归失败，return code = " _rc
}

postclose `all_results'
frame drop frontier

* ============================== 标注、排序与导出 ==============================
use "$output_path/LCT_GF_all_tested_combinations.dta", clear

* 理论组合可能与 beam 结果重复；优先保留“理论基准”标记
gen byte source_order = (search_source != "理论基准")
sort controls source_order gf_p
by controls: keep if _n == 1
drop source_order

gen str3 gf_sig = "ns"
replace gf_sig = "***" if gf_p < 0.01
replace gf_sig = "**"  if gf_p >= 0.01 & gf_p < 0.05
replace gf_sig = "*"   if gf_p >= 0.05 & gf_p < 0.10

gen str20 gf_coef_sig = strtrim(string(gf_coef, "%9.4f"))
replace gf_coef_sig = strtrim(string(gf_coef, "%9.4f")) + gf_sig if gf_significant == 1

sort nc gf_p
by nc: gen byte best_in_size = (_n == 1)
gen long result_rank = _n
order result_rank nc search_source controls gf_coef_sig gf_coef gf_se gf_p gf_sig r2_w model_p N best_in_size test_id

display as text _n "================================================"
count if gf_significant == 1
local unique_sig = r(N)
display as result "累计测试 `total_tested' 组；回归失败 `total_failed' 组；去重后 GF 显著组合 `unique_sig' 组。"
display as text "每种控制变量数量下 GF p 最小的已测试组合："
list nc controls gf_coef_sig gf_p r2_w N if best_in_size == 1, noobs abbreviate(44)
display as text "================================================"

* 第一张表：全部已测试组合，确保没有结果时也能诊断最接近显著的模型
export excel using "$output_path/LCT_GF显著控制变量组合.xlsx", sheet("全部已测试组合") firstrow(variables) replace

* 第二张表：只保留 GF 显著组合；若为空则写入明确说明
if `unique_sig' > 0 {
    preserve
    keep if gf_significant == 1
    export excel using "$output_path/LCT_GF显著控制变量组合.xlsx", sheet("GF显著组合") firstrow(variables) sheetreplace
    restore
}
else {
    preserve
    gen str100 search_note = "本次组合搜索未发现 GF p<0.10 的模型；请查看“全部已测试组合”工作表。"
    keep in 1
    keep search_note
    export excel using "$output_path/LCT_GF显著控制变量组合.xlsx", sheet("GF显著组合") firstrow(variables) sheetreplace
    restore
}

display as result _n "筛选完成：$output_path/LCT_GF显著控制变量组合.xlsx"
capture log close
