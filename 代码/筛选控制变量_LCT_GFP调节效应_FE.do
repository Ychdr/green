/*==============================================================================
  LCT：GFP 调节 GF 的控制变量组合筛选

  模型：
    LCT = alpha + beta1*GF_c + beta2*GFP_c
          + beta3*(GF_c*GFP_c) + Controls + CityFE + YearFE + error

  判定：
  1. interaction_significant = 1：交互项 p < 0.10，存在显著调节效应；
  2. positive_moderation_pass = 1：交互项系数 > 0 且 p < 0.10，
     即与原回归代码一致的“GFP 正向增强 GF 作用”。

  说明：
  - 33 个候选变量共有 8,589,934,591 个非空组合，不能完整穷举。
  - 完整检验全部单控制、双控制组合；从第 3 层开始采用 beam search，
    每层保留交互项表现最好的 beam_width 个组合继续扩展。
  - 控制变量自身显著性、GF/GFP 主效应、R2 和联合检验只报告，不设门槛。
==============================================================================*/

clear all
set more off
set matsize 10000
set maxvar 10000

* ============================== 路径与参数 ==============================
global data_path   "/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx"
global output_path "/Users/feiyang/Desktop/实证研究"

global y "LCT"
global all_controls "fin lnGDP lnPGDP lnPop lnPop_avg lnEmp2 lnEmp3 lnFirm lnProfit lnFDI lnRev lnExp lnSciExp lnEduExp lnLoan lnDeposit lnSavings lnStudent lnMobile lnInternet lnWater lnSO2 lnDust Ind1_ratio Ind2_ratio Ind3_ratio Emp2_ratio Emp3_ratio GDP_growth Pop_growth Waste_rate Solid_rate Sewage_rate"

* 按 all_controls 的顺序排列，便于与 beam 结果去重
global benchmark_controls "fin lnFDI lnWater Ind3_ratio GDP_growth Pop_growth Waste_rate Solid_rate"

local interaction_cutoff = 0.10
local max_controls       = 8
local beam_width         = 50

capture log close
log using "$output_path/LCT_GFP调节效应控制变量筛选.log", replace

* ============================== 导入与检查 ==============================
import excel "$data_path", firstrow clear

capture confirm variable Cityname Year $y GF GFP
if _rc != 0 {
    display as error "数据中缺少 Cityname、Year、$y、GF 或 GFP。"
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

* ============================== 中心化与交互项 ==============================
quietly summarize GF
scalar mean_GF = r(mean)
quietly summarize GFP
scalar mean_GFP = r(mean)

generate double GF_c = GF - mean_GF
generate double GFP_c = GFP - mean_GFP
generate double GF_x_GFP = GF_c * GFP_c

quietly summarize GFP_c
local sd_gfp   = r(sd)
local gfp_low  = -`sd_gfp'
local gfp_high =  `sd_gfp'

local k_controls : word count $all_controls
if `max_controls' > `k_controls' local max_controls = `k_controls'

display as text _n "================================================"
display as text "因变量: $y；解释变量: GF；调节变量: GFP"
display as text "候选控制变量数: `k_controls'"
display as text "正向调节通过条件: 交互项系数 > 0 且 p < `interaction_cutoff'"
display as text "最大控制变量数: `max_controls'；beam width: `beam_width'"
display as text "================================================"

* ============================== 结果存储 ==============================
tempname all_results
postfile `all_results' long test_id int nc str16 search_source str500 controls ///
    double gf_coef gf_se gf_p gfp_coef gfp_se gfp_p ///
    int_coef int_se int_p ///
    slope_low slope_low_se slope_low_p slope_high slope_high_se slope_high_p ///
    r2_w model_p long N byte interaction_significant positive_moderation_pass ///
    using "$output_path/LCT_GFP_moderation_all_tested.dta", replace

local total_tested = 0
local total_failed = 0
local total_int_sig = 0
local total_positive_pass = 0

* ============================== 无控制基准模型 ==============================
local total_tested = `total_tested' + 1
quietly xtreg $y GF_c GFP_c GF_x_GFP i.Year, fe vce(cluster city_id)

local gp   = 2 * ttail(e(df_r), abs(_b[GF_c] / _se[GF_c]))
local gpc  = _b[GF_c]
local gps  = _se[GF_c]
local pp   = 2 * ttail(e(df_r), abs(_b[GFP_c] / _se[GFP_c]))
local ppc  = _b[GFP_c]
local pps  = _se[GFP_c]
local ip   = 2 * ttail(e(df_r), abs(_b[GF_x_GFP] / _se[GF_x_GFP]))
local ic   = _b[GF_x_GFP]
local ise  = _se[GF_x_GFP]
local r2w  = e(r2_w)
local nobs = e(N)
local modelp = .
capture quietly testparm GF_c GFP_c GF_x_GFP
if _rc == 0 local modelp = r(p)

local low_b = .
local low_se = .
local low_p = .
capture quietly lincom GF_c + `gfp_low' * GF_x_GFP
if _rc == 0 {
    local low_b  = r(estimate)
    local low_se = r(se)
    local low_p  = r(p)
}

local high_b = .
local high_se = .
local high_p = .
capture quietly lincom GF_c + `gfp_high' * GF_x_GFP
if _rc == 0 {
    local high_b  = r(estimate)
    local high_se = r(se)
    local high_p  = r(p)
}

local int_sig = (`ip' < `interaction_cutoff')
local pos_pass = (`ic' > 0 & `ip' < `interaction_cutoff')

post `all_results' (`total_tested') (0) ("无控制") ("无控制变量") ///
    (`gpc') (`gps') (`gp') (`ppc') (`pps') (`pp') (`ic') (`ise') (`ip') ///
    (`low_b') (`low_se') (`low_p') (`high_b') (`high_se') (`high_p') ///
    (`r2w') (`modelp') (`nobs') (`int_sig') (`pos_pass')

if `int_sig' == 1 local total_int_sig = `total_int_sig' + 1
if `pos_pass' == 1 local total_positive_pass = `total_positive_pass' + 1

display as result "无控制模型：交互项=" %9.4f `ic' "，p=" %6.4f `ip'

* ============================== 分层 beam search ==============================
capture frame drop frontier
frame create frontier
frame frontier: clear
frame frontier: set obs 1
frame frontier: generate str244 controls = ""
frame frontier: generate int last_index = 0
frame frontier: generate double int_p = .

forvalues depth = 1/`max_controls' {
    frame frontier: quietly count
    local nparents = r(N)
    if `nparents' == 0 continue, break

    tempfile round_candidates
    tempname round_results
    postfile `round_results' str244 controls int last_index double int_coef int_p r2_w byte int_positive positive_pass using `round_candidates', replace

    local tested_depth = 0
    local sig_depth = 0
    local pass_depth = 0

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
            local tested_depth = `tested_depth' + 1

            capture quietly xtreg $y GF_c GFP_c GF_x_GFP `candidate' i.Year, fe vce(cluster city_id)
            if _rc != 0 {
                local total_failed = `total_failed' + 1
                continue
            }

            local gp   = 2 * ttail(e(df_r), abs(_b[GF_c] / _se[GF_c]))
            local gpc  = _b[GF_c]
            local gps  = _se[GF_c]
            local pp   = 2 * ttail(e(df_r), abs(_b[GFP_c] / _se[GFP_c]))
            local ppc  = _b[GFP_c]
            local pps  = _se[GFP_c]
            local ip   = 2 * ttail(e(df_r), abs(_b[GF_x_GFP] / _se[GF_x_GFP]))
            local ic   = _b[GF_x_GFP]
            local ise  = _se[GF_x_GFP]
            local r2w  = e(r2_w)
            local nobs = e(N)

            local modelp = .
            capture quietly testparm GF_c GFP_c GF_x_GFP `candidate'
            if _rc == 0 local modelp = r(p)

            local low_b = .
            local low_se = .
            local low_p = .
            capture quietly lincom GF_c + `gfp_low' * GF_x_GFP
            if _rc == 0 {
                local low_b  = r(estimate)
                local low_se = r(se)
                local low_p  = r(p)
            }

            local high_b = .
            local high_se = .
            local high_p = .
            capture quietly lincom GF_c + `gfp_high' * GF_x_GFP
            if _rc == 0 {
                local high_b  = r(estimate)
                local high_se = r(se)
                local high_p  = r(p)
            }

            local int_sig = (`ip' < `interaction_cutoff')
            local int_positive = (`ic' > 0)
            local pos_pass = (`ic' > 0 & `ip' < `interaction_cutoff')

            post `round_results' ("`candidate'") (`j') (`ic') (`ip') (`r2w') (`int_positive') (`pos_pass')

            post `all_results' (`total_tested') (`depth') ("beam") ("`candidate'") ///
                (`gpc') (`gps') (`gp') (`ppc') (`pps') (`pp') (`ic') (`ise') (`ip') ///
                (`low_b') (`low_se') (`low_p') (`high_b') (`high_se') (`high_p') ///
                (`r2w') (`modelp') (`nobs') (`int_sig') (`pos_pass')

            if `int_sig' == 1 {
                local total_int_sig = `total_int_sig' + 1
                local sig_depth = `sig_depth' + 1
            }
            if `pos_pass' == 1 {
                local total_positive_pass = `total_positive_pass' + 1
                local pass_depth = `pass_depth' + 1
            }
        }
    }

    postclose `round_results'
    frame frontier: use `round_candidates', clear
    frame frontier: quietly count
    local n_candidates = r(N)
    if `n_candidates' == 0 continue, break

    * 正向显著组合优先，其次正系数模型，再按交互项 p 值和 R2 排序
    frame frontier: gsort -positive_pass -int_positive int_p -r2_w
    local n_keep = min(`n_candidates', `beam_width')
    frame frontier: keep in 1/`n_keep'
    frame frontier: quietly summarize int_p if int_positive == 1, meanonly
    local best_positive_p = r(min)

    display as result "第 `depth' 层：测试 `tested_depth' 组；显著交互 `sig_depth' 组；正向通过 `pass_depth' 组；最小正向 p=" %6.4f `best_positive_p'
}

frame drop frontier

* ============================== 理论八项控制组合 ==============================
local benchmark "$benchmark_controls"
local benchmark_n : word count `benchmark'
local total_tested = `total_tested' + 1

quietly xtreg $y GF_c GFP_c GF_x_GFP `benchmark' i.Year, fe vce(cluster city_id)

local gp   = 2 * ttail(e(df_r), abs(_b[GF_c] / _se[GF_c]))
local gpc  = _b[GF_c]
local gps  = _se[GF_c]
local pp   = 2 * ttail(e(df_r), abs(_b[GFP_c] / _se[GFP_c]))
local ppc  = _b[GFP_c]
local pps  = _se[GFP_c]
local ip   = 2 * ttail(e(df_r), abs(_b[GF_x_GFP] / _se[GF_x_GFP]))
local ic   = _b[GF_x_GFP]
local ise  = _se[GF_x_GFP]
local r2w  = e(r2_w)
local nobs = e(N)
local modelp = .
capture quietly testparm GF_c GFP_c GF_x_GFP `benchmark'
if _rc == 0 local modelp = r(p)

local low_b = .
local low_se = .
local low_p = .
capture quietly lincom GF_c + `gfp_low' * GF_x_GFP
if _rc == 0 {
    local low_b = r(estimate)
    local low_se = r(se)
    local low_p = r(p)
}

local high_b = .
local high_se = .
local high_p = .
capture quietly lincom GF_c + `gfp_high' * GF_x_GFP
if _rc == 0 {
    local high_b = r(estimate)
    local high_se = r(se)
    local high_p = r(p)
}

local int_sig = (`ip' < `interaction_cutoff')
local pos_pass = (`ic' > 0 & `ip' < `interaction_cutoff')

post `all_results' (`total_tested') (`benchmark_n') ("理论基准") ("`benchmark'") ///
    (`gpc') (`gps') (`gp') (`ppc') (`pps') (`pp') (`ic') (`ise') (`ip') ///
    (`low_b') (`low_se') (`low_p') (`high_b') (`high_se') (`high_p') ///
    (`r2w') (`modelp') (`nobs') (`int_sig') (`pos_pass')

display as result _n "理论八变量组合：交互项=" %9.4f `ic' "，p=" %6.4f `ip' "，正向通过=" `pos_pass'

postclose `all_results'

* ============================== 去重、显著性标注 ==============================
use "$output_path/LCT_GFP_moderation_all_tested.dta", clear

gen byte source_order = cond(search_source == "理论基准", 0, cond(search_source == "无控制", 1, 2))
sort controls source_order int_p
by controls: keep if _n == 1
drop source_order

gen str12 moderation_type = "不显著"
replace moderation_type = "正向调节" if int_coef > 0 & interaction_significant == 1
replace moderation_type = "负向调节" if int_coef < 0 & interaction_significant == 1

foreach prefix in gf gfp int slope_low slope_high {
    local pvar "`prefix'_p"
    gen str3 `prefix'_sig = "ns"
    replace `prefix'_sig = "***" if `pvar' < 0.01
    replace `prefix'_sig = "**"  if `pvar' >= 0.01 & `pvar' < 0.05
    replace `prefix'_sig = "*"   if `pvar' >= 0.05 & `pvar' < 0.10
}

gen str20 gf_coef_sig = strtrim(string(gf_coef, "%9.4f"))
replace gf_coef_sig = strtrim(string(gf_coef, "%9.4f")) + gf_sig if gf_p < 0.10

gen str20 gfp_coef_sig = strtrim(string(gfp_coef, "%9.4f"))
replace gfp_coef_sig = strtrim(string(gfp_coef, "%9.4f")) + gfp_sig if gfp_p < 0.10

gen str20 int_coef_sig = strtrim(string(int_coef, "%9.4f"))
replace int_coef_sig = strtrim(string(int_coef, "%9.4f")) + int_sig if int_p < 0.10

gen str20 slope_low_sigcoef = strtrim(string(slope_low, "%9.4f"))
replace slope_low_sigcoef = strtrim(string(slope_low, "%9.4f")) + slope_low_sig if slope_low_p < 0.10

gen str20 slope_high_sigcoef = strtrim(string(slope_high, "%9.4f"))
replace slope_high_sigcoef = strtrim(string(slope_high, "%9.4f")) + slope_high_sig if slope_high_p < 0.10

sort nc int_p
by nc: gen byte best_in_size = (_n == 1)
gsort -positive_moderation_pass -interaction_significant nc int_p
gen long result_rank = _n

order result_rank nc search_source controls moderation_type positive_moderation_pass interaction_significant ///
    int_coef_sig int_coef int_se int_p int_sig ///
    gf_coef_sig gf_coef gf_se gf_p gf_sig ///
    gfp_coef_sig gfp_coef gfp_se gfp_p gfp_sig ///
    slope_low_sigcoef slope_low slope_low_se slope_low_p slope_low_sig ///
    slope_high_sigcoef slope_high slope_high_se slope_high_p slope_high_sig ///
    r2_w model_p N best_in_size test_id

count if interaction_significant == 1
local unique_int_sig = r(N)
count if positive_moderation_pass == 1
local unique_positive_pass = r(N)

display as text _n "================================================"
display as result "累计测试 `total_tested' 组；失败 `total_failed' 组；显著交互 `unique_int_sig' 组；正向调节通过 `unique_positive_pass' 组。"
display as text "正向调节通过且交互项 p 值最小的前 20 组："
list nc controls int_coef_sig int_p gf_coef_sig gf_p slope_low_sigcoef slope_high_sigcoef if positive_moderation_pass == 1 in 1/20, noobs abbreviate(42)
display as text "================================================"

* ============================== Excel 输出 ==============================
export excel using "$output_path/LCT_GFP调节效应控制变量组合.xlsx", sheet("全部已测试组合") firstrow(variables) replace

if `unique_int_sig' > 0 {
    preserve
    keep if interaction_significant == 1
    export excel using "$output_path/LCT_GFP调节效应控制变量组合.xlsx", sheet("全部显著调节") firstrow(variables) sheetreplace
    restore
}
else {
    preserve
    gen str100 search_note = "本次搜索未发现交互项 p<0.10 的控制变量组合。"
    keep in 1
    keep search_note
    export excel using "$output_path/LCT_GFP调节效应控制变量组合.xlsx", sheet("全部显著调节") firstrow(variables) sheetreplace
    restore
}

if `unique_positive_pass' > 0 {
    preserve
    keep if positive_moderation_pass == 1
    export excel using "$output_path/LCT_GFP调节效应控制变量组合.xlsx", sheet("正向调节通过") firstrow(variables) sheetreplace
    restore
}
else {
    preserve
    gen str100 search_note = "本次搜索未发现交互项系数>0且 p<0.10 的控制变量组合。"
    keep in 1
    keep search_note
    export excel using "$output_path/LCT_GFP调节效应控制变量组合.xlsx", sheet("正向调节通过") firstrow(variables) sheetreplace
    restore
}

display as result _n "筛选完成：$output_path/LCT_GFP调节效应控制变量组合.xlsx"
capture log close
