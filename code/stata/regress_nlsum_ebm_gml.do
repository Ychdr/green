/*=============================================================================
  含CO2非期望产出的EBM-GML动态指标：GF主效应与GF×GFP调节效应

  预注册口径：
    1. 基期t的GF/GFP解释t→t+1的EBM-GML（_f1）。
    2. regular strict_tone为可复现主口径；common_eps_extension并列报告。
    3. carbon_slack_extension为事前固定的碳松弛构念敏感性；
       本轮与前两者事前并列，不按显著性选参。
    4. 公开式j!=k的super EBM存在不可行观测，只在可行链接
       子样本跑诊断回归，不纳入标题结论。
    5. 回归均为城市FE+年份FE，城市聚类标准误。
    6. GF与GFP直接来自整合完成数据_Cleaned.xlsx；本do不重构GF。
    7. 完整精度保存DTA，CSV/RTF仅展示四位小数；不按p值筛选。

  可配置调用：
    do "regress_nlsum_ebm_gml.do" ///
       "/path/to/empirical-project" ///
       "/path/to/LCT_超效率EBM_GML_Stata短名.csv" ///
       "/path/to/output"

  若不传参：项目根目录优先读环境变量 LCT_EMP_ROOT，否则用c(pwd)。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

args project_override measure_override out_override

local env_project : environment LCT_EMP_ROOT
if `"`project_override'"' == "" {
    if `"`env_project'"' != "" global project `"`env_project'"'
    else global project `"`c(pwd)'"'
}
else global project `"`project_override'"'

if `"`measure_override'"' == "" {
    global measure "$project/../数据低碳转型/LCT超效率EBM_GML重测/结果_2012_2023/NLSUM主候选/LCT_EBM_GML_2012_2023_Stata短名.csv"
}
else global measure `"`measure_override'"'

if `"`out_override'"' == "" {
    global out "$project/超效率EBM_GML_LCT_GF_GFP结果"
}
else global out `"`out_override'"'

global cleaned "$project/整合完成数据_Cleaned.xlsx"
global partial_controls "GDP_growth lnFDI Ind3_ratio fin"
global full_controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

capture mkdir "$out"
capture log close _all
log using "$out/实证_超效率EBM_GML_GF_GFP.log", replace text name(ebmgml)

confirm file "$measure"
confirm file "$cleaned"
capture which esttab
if _rc {
    display as error "缺少esttab/eststo（estout）。"
    log close ebmgml
    exit 199
}

/*------------------------- 1. 测度数据验收 -------------------------*/
display as result "===== 1. EBM-GML测度数据验收 ====="
import delimited using "$measure", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble

foreach v in Provname Cityname Year {
    confirm variable `v'
}
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
quietly count
assert r(N) == 3276
scalar MEASURE_N = r(N)
egen byte __mtag = tag(Provname Cityname)
quietly count if __mtag
assert r(N) == 273
scalar MEASURE_CITIES = r(N)
drop __mtag
quietly summarize Year, meanonly
scalar MEASURE_YMIN = r(min)
scalar MEASURE_YMAX = r(max)

local regular_specs "st ce cb"
local super_specs   "st ce cb"
foreach s of local regular_specs {
    foreach v in eg_nls_r_`s' lct_nls_r_`s' lct_nls_r_`s'_f1 ///
        lct_nls_r_`s'_a1 lct_nls_r_`s'_a3 lct_nls_r_`s'_a5 {
        confirm numeric variable `v'
        assert `v' > 0 if !missing(`v')
    }
    assert eg_nls_r_`s' <= 1 + 1e-8
    assert missing(lct_nls_r_`s'_f1) if Year == 2023
    assert !missing(lct_nls_r_`s'_f1) if Year <= 2022
    tempvar __ann1diff
    generate double `__ann1diff' = abs(lct_nls_r_`s'_a1 - ///
        lct_nls_r_`s'_f1) if !missing(lct_nls_r_`s'_a1, lct_nls_r_`s'_f1)
    quietly summarize `__ann1diff', meanonly
    assert r(max) <= 1e-10
    drop `__ann1diff'
    quietly count if !missing(lct_nls_r_`s'_f1)
    assert r(N) == 3003
}

foreach s of local super_specs {
    foreach v in eg_nls_s_`s' eg_nls_s_`s'_ok lct_nls_s_`s'_f1 {
        confirm numeric variable `v'
    }
    assert inlist(eg_nls_s_`s'_ok, 0, 1)
    assert eg_nls_s_`s'_ok == !missing(eg_nls_s_`s')
    quietly count if eg_nls_s_`s'_ok == 0
    assert r(N) == 1
    assert Provname == "广东" & Cityname == "深圳市" & Year == 2023 ///
        if eg_nls_s_`s'_ok == 0
    quietly count if !missing(lct_nls_s_`s'_f1)
    assert r(N) == 3002
}

egen long __measure_city = group(Provname Cityname), label
xtset __measure_city Year
foreach s of local regular_specs {
    tempvar __diff
    generate double `__diff' = abs(lct_nls_r_`s'_f1 - F.lct_nls_r_`s') ///
        if !missing(lct_nls_r_`s'_f1, F.lct_nls_r_`s')
    quietly count if !missing(`__diff')
    assert r(N) == 3003
    quietly summarize `__diff', meanonly
    assert r(max) <= 1e-10
    drop `__diff'
}
drop __measure_city

tempfile measured
save `measured', replace

/*---------------------- 2. 合并冻结GF/GFP主面板 ---------------------*/
display as result "===== 2. 合并Cleaned并冻结GF/GFP ====="
import excel "$cleaned", sheet("Sheet1") firstrow clear
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
quietly count
scalar CLEANED_N = r(N)
egen byte __ctag = tag(Provname Cityname)
quietly count if __ctag
scalar CLEANED_CITIES = r(N)
drop __ctag

foreach v in GF GFP $full_controls {
    confirm numeric variable `v'
    assert !missing(`v')
}
clonevar __GF_frozen = GF
clonevar __GFP_frozen = GFP

merge 1:1 Provname Cityname Year using `measured'
quietly count if _merge == 1
scalar MERGE_MASTER_ONLY = r(N)
quietly count if _merge == 2
scalar MERGE_USING_ONLY = r(N)
quietly count if _merge == 3
scalar MERGE_MATCHED = r(N)
assert MERGE_MATCHED > 0
assert MERGE_MATCHED == 3201
assert MERGE_MASTER_ONLY == 124
assert MERGE_USING_ONLY == 75

* 不匹配键全量输出；不作静默填补。
preserve
    keep if _merge != 3
    generate str24 merge_status = cond(_merge == 1, ///
        "Cleaned_only", "Measurement_only")
    keep Provname Cityname Year merge_status
    sort merge_status Provname Cityname Year
    save "$out/测度与Cleaned未匹配键_完整精度.dta", replace
    export delimited using "$out/测度与Cleaned未匹配键.csv", replace
restore
drop if _merge == 2
drop _merge

generate double __gf_diff = abs(GF - __GF_frozen)
generate double __gfp_diff = abs(GFP - __GFP_frozen)
quietly summarize __gf_diff, meanonly
scalar GF_MERGE_NONMUTATION_MAXDIFF = r(max)
quietly summarize __gfp_diff, meanonly
scalar GFP_MERGE_NONMUTATION_MAXDIFF = r(max)
assert GF_MERGE_NONMUTATION_MAXDIFF <= 1e-12
assert GFP_MERGE_NONMUTATION_MAXDIFF <= 1e-12
drop __GF_frozen __GFP_frozen __gf_diff __gfp_diff

egen long city_id = group(Provname Cityname), label
isid city_id Year
xtset city_id Year

egen int __common_miss = rowmiss(lct_nls_r_st_f1 lct_nls_r_ce_f1 ///
    lct_nls_r_cb_f1 GF GFP $full_controls)
generate byte common_regular = (__common_miss == 0)
drop __common_miss
label variable common_regular "三个regular NLSUM参数口径全控制共同样本"
quietly count if common_regular == 1
assert r(N) == 2931
egen byte __common_citytag = tag(city_id) if common_regular == 1
quietly count if __common_citytag
assert r(N) == 271
drop __common_citytag

compress
save "$out/实证面板_超效率EBM_GML_GF_GFP.dta", replace

/*---------------------- 3. 回归和边际效应收集 ---------------------*/
display as result "===== 3. 城市/年份FE回归 ====="
tempname regpost margpost
postfile `regpost' str18 analysis_set str28 method str32 outcome str16 timing ///
    str8 model str12 equation str12 control_set str28 term str12 effect_role ///
    str12 report_tier double coefficient std_error p_value ci_low ci_high ///
    N cities r2_within year_min year_max str4 city_fe str4 year_fe ///
    str8 se_cluster str60 sample_definition ///
    using "$out/回归结果_完整精度.dta", replace
global REGPOST `"`regpost'"'

postfile `margpost' str28 method str32 outcome str18 analysis_set ///
    str12 support_point str12 report_tier double GFP_value marginal_effect ///
    std_error p_value ci_low ci_high N cities ///
    using "$out/调节边际效应_完整精度.dta", replace
global MARGPOST `"`margpost'"'

capture program drop ebm_post_model
program define ebm_post_model
    args analysis_set method outcome timing model equation control_set ///
        rhs termlist sample_definition filter report_tier

    quietly xtreg `outcome' `rhs' i.Year if `filter', ///
        fe vce(cluster city_id)
    local N = e(N)
    local cities = e(N_g)
    local r2w = e(r2_w)
    local dfr = e(df_r)
    quietly summarize Year if e(sample), meanonly
    local ymin = r(min)
    local ymax = r(max)

    foreach term of local termlist {
        capture local b = _b[`term']
        if _rc {
            display as error "缺少预设回归项：`method'/`outcome'/`equation'/`term'"
            exit 459
        }
        local se = _se[`term']
        local p = 2 * ttail(`dfr', abs(`b' / `se'))
        local crit = invttail(`dfr', 0.025)
        local lb = `b' - `crit' * `se'
        local ub = `b' + `crit' * `se'
        local role "other"
        if "`term'" == "GF" local role "GF_main"
        if "`term'" == "GFP" local role "GFP_main"
        if "`term'" == "c.GF#c.GFP" local role "GFxGFP"

        post $REGPOST ("`analysis_set'") ("`method'") ("`outcome'") ///
            ("`timing'") ("`model'") ("`equation'") ("`control_set'") ///
            ("`term'") ("`role'") ("`report_tier'") (`b') (`se') (`p') ///
            (`lb') (`ub') (`N') (`cities') (`r2w') (`ymin') (`ymax') ///
            ("Yes") ("Yes") ("City") ("`sample_definition'")
    }

    * 每个相邻regular口径的全控制调节模型，在实际支持点报告GF边际效应。
    if "`analysis_set'" == "model_specific" & "`equation'" == "moderation" ///
        & "`model'" == "M3" {
        quietly summarize GFP if e(sample), detail
        local g75 = r(p75)
        local g90 = r(p90)
        local g95 = r(p95)
        local gvalues "0 `g75' `g90' `g95'"
        local glabels "GFP_0 GFP_P75 GFP_P90 GFP_P95"
        local j = 0
        foreach g of local gvalues {
            local ++j
            local glabel : word `j' of `glabels'
            quietly lincom GF + (`g') * c.GF#c.GFP
            post $MARGPOST ("`method'") ("`outcome'") ///
                ("`analysis_set'") ("`glabel'") ("`report_tier'") ///
                (`g') (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) ///
                (`N') (`cities')
        }
    }
end

capture program drop ebm_run_six
program define ebm_run_six
    args method outcome report_tier
    ebm_post_model "model_specific" "`method'" "`outcome'" ///
        "base_t_to_t1" "M1" "main" "none" "GF" "GF" ///
        "own_available" "1" "`report_tier'"
    ebm_post_model "model_specific" "`method'" "`outcome'" ///
        "base_t_to_t1" "M2" "main" "partial" ///
        "GF $partial_controls" "GF" "own_available" "1" "`report_tier'"
    ebm_post_model "model_specific" "`method'" "`outcome'" ///
        "base_t_to_t1" "M3" "main" "full" ///
        "GF $full_controls" "GF" "own_available" "1" "`report_tier'"

    ebm_post_model "model_specific" "`method'" "`outcome'" ///
        "base_t_to_t1" "M1" "moderation" "none" ///
        "c.GF##c.GFP" "GF GFP c.GF#c.GFP" ///
        "own_available" "1" "`report_tier'"
    ebm_post_model "model_specific" "`method'" "`outcome'" ///
        "base_t_to_t1" "M2" "moderation" "partial" ///
        "c.GF##c.GFP $partial_controls" "GF GFP c.GF#c.GFP" ///
        "own_available" "1" "`report_tier'"
    ebm_post_model "model_specific" "`method'" "`outcome'" ///
        "base_t_to_t1" "M3" "moderation" "full" ///
        "c.GF##c.GFP $full_controls" "GF GFP c.GF#c.GFP" ///
        "own_available" "1" "`report_tier'"

    * 三个事前注册构念口径的全控制共同样本对照。
    ebm_post_model "common_regular" "`method'" "`outcome'" ///
        "base_t_to_t1" "M3" "main" "full" ///
        "GF $full_controls" "GF" "common_three_regular" ///
        "common_regular == 1" "No"
    ebm_post_model "common_regular" "`method'" "`outcome'" ///
        "base_t_to_t1" "M3" "moderation" "full" ///
        "c.GF##c.GFP $full_controls" "GF GFP c.GF#c.GFP" ///
        "common_three_regular" "common_regular == 1" "No"
end

ebm_run_six "strict_tone" "lct_nls_r_st_f1" "Primary"
ebm_run_six "common_eps_extension" "lct_nls_r_ce_f1" "Parallel"
ebm_run_six "carbon_slack_extension" "lct_nls_r_cb_f1" "CarbonSens"

* super可行链接子样本诊断：仅全控制，不作标题结论。
foreach pair in "strict_tone lct_nls_s_st_f1" ///
    "common_eps_extension lct_nls_s_ce_f1" ///
    "carbon_slack_extension lct_nls_s_cb_f1" {
    local smethod : word 1 of `pair'
    local sy      : word 2 of `pair'
    ebm_post_model "super_diagnostic" "super_`smethod'" "`sy'" ///
        "base_t_to_t1" "M3" "main" "full" ///
        "GF $full_controls" "GF" "feasible_links_only" "1" "Diagnostic"
    ebm_post_model "super_diagnostic" "super_`smethod'" "`sy'" ///
        "base_t_to_t1" "M3" "moderation" "full" ///
        "c.GF##c.GFP $full_controls" "GF GFP c.GF#c.GFP" ///
        "feasible_links_only" "1" "Diagnostic"
}

* 1/3/5年年化速度：ann1与f1数学相同，仍明示收集以核对。
foreach method in strict_tone common_eps_extension carbon_slack_extension {
    local code "st"
    if "`method'" == "common_eps_extension" local code "ce"
    if "`method'" == "carbon_slack_extension" local code "cb"
    foreach h in 1 3 5 {
        local hy "lct_nls_r_`code'_a`h'"
        ebm_post_model "horizon_full" "`method'_ann`h'" "`hy'" ///
            "base_t_to_tplus`h'" "H`h'" "main" "full" ///
            "GF $full_controls" "GF" "own_horizon" "1" "Sensitivity"
        ebm_post_model "horizon_full" "`method'_ann`h'" "`hy'" ///
            "base_t_to_tplus`h'" "H`h'" "moderation" "full" ///
            "c.GF##c.GFP $full_controls" "GF GFP c.GF#c.GFP" ///
            "own_horizon" "1" "Sensitivity"
    }
}

postclose `regpost'
postclose `margpost'
macro drop REGPOST MARGPOST

/*-------------------- 4. 完整精度与四位小数表 -------------------*/
display as result "===== 4. 结果数据与表格 ====="
use "$out/回归结果_完整精度.dta", clear
assert !missing(coefficient, std_error, p_value, ci_low, ci_high, N, cities)
generate long result_id = _n
generate str32 bh_family = ""
replace bh_family = "core_M3_GF" if analysis_set == "model_specific" ///
    & model == "M3" & equation == "main" & effect_role == "GF_main" ///
    & inlist(method, "strict_tone", "common_eps_extension", ///
        "carbon_slack_extension")
replace bh_family = "parameter_M3_GF" if analysis_set == "model_specific" ///
    & model == "M3" & equation == "main" & effect_role == "GF_main" ///
    & inlist(method, "fixed_epsilon_0", "fixed_epsilon_05", ///
        "fixed_epsilon_1")
replace bh_family = "core_M3_GFxGFP" if analysis_set == "model_specific" ///
    & model == "M3" & equation == "moderation" & effect_role == "GFxGFP" ///
    & inlist(method, "strict_tone", "common_eps_extension", ///
        "carbon_slack_extension")
replace bh_family = "parameter_M3_GFxGFP" if analysis_set == "model_specific" ///
    & model == "M3" & equation == "moderation" & effect_role == "GFxGFP" ///
    & inlist(method, "fixed_epsilon_0", "fixed_epsilon_05", ///
        "fixed_epsilon_1")

preserve
    keep if bh_family != ""
    sort bh_family p_value result_id
    by bh_family: generate int bh_rank = _n
    by bh_family: generate int bh_tests = _N
    generate double __q_raw = p_value * bh_tests / bh_rank
    gsort bh_family -bh_rank
    by bh_family: generate double q_value = __q_raw if _n == 1
    by bh_family: replace q_value = min(__q_raw, q_value[_n-1]) if _n > 1
    replace q_value = min(q_value, 1)
    keep result_id bh_rank bh_tests q_value
    tempfile bh_values
    save `bh_values', replace
restore
merge 1:1 result_id using `bh_values', nogen
assert q_value + 1e-12 >= p_value if !missing(q_value)
sort analysis_set method timing equation model term
save "$out/回归结果_完整精度.dta", replace
preserve
    format coefficient std_error p_value q_value ci_low ci_high r2_within %12.4f
    format N cities year_min year_max %12.0f
    export delimited using "$out/回归结果_四位小数.csv", replace datafmt
restore
preserve
    keep if !missing(q_value)
    sort bh_family p_value method
    save "$out/BH预设M3检验_完整精度.dta", replace
    format coefficient std_error p_value q_value ci_low ci_high r2_within %12.4f
    format N cities year_min year_max %12.0f
    export delimited using "$out/BH预设M3检验_四位小数.csv", ///
        replace datafmt
restore

use "$out/调节边际效应_完整精度.dta", clear
sort method support_point
save "$out/调节边际效应_完整精度.dta", replace
preserve
    format GFP_value marginal_effect std_error p_value ci_low ci_high %12.4f
    format N cities %12.0f
    export delimited using "$out/调节边际效应_四位小数.csv", replace datafmt
restore

/*----------------------- 5. 四位小数RTF主表 -----------------------*/
use "$out/实证面板_超效率EBM_GML_GF_GFP.dta", clear
xtset city_id Year

capture program drop ebm_export_rtf
program define ebm_export_rtf
    args outcome stem title_note
    eststo clear
    quietly xtreg `outcome' GF i.Year, fe vce(cluster city_id)
    eststo MAIN1
    quietly xtreg `outcome' GF $partial_controls i.Year, ///
        fe vce(cluster city_id)
    eststo MAIN2
    quietly xtreg `outcome' GF $full_controls i.Year, ///
        fe vce(cluster city_id)
    eststo MAIN3
    quietly xtreg `outcome' c.GF##c.GFP i.Year, ///
        fe vce(cluster city_id)
    eststo MOD1
    quietly xtreg `outcome' c.GF##c.GFP $partial_controls i.Year, ///
        fe vce(cluster city_id)
    eststo MOD2
    quietly xtreg `outcome' c.GF##c.GFP $full_controls i.Year, ///
        fe vce(cluster city_id)
    eststo MOD3

    esttab MAIN1 MAIN2 MAIN3 MOD1 MOD2 MOD3 ///
        using "$out/回归表_`stem'.rtf", replace ///
        cells("b(star fmt(4)) se(par fmt(4)) p(fmt(4))") ///
        star(* 0.10 ** 0.05 *** 0.01) drop(*.Year) compress nogaps ///
        stats(N N_g r2_w, fmt(0 0 4) ///
        labels("观测值" "城市数" "Within R-squared")) ///
        mtitles("MAIN-M1" "MAIN-M2" "MAIN-M3" ///
        "MOD-M1" "MOD-M2" "MOD-M3") ///
        title("`title_note'") ///
        addnotes("基期t的GF/GFP解释tt+1的EBM-GML" ///
        "城市与年份双向固定效应；城市聚类标准误" ///
        "*** p<0.01, ** p<0.05, * p<0.10")
end

ebm_export_rtf lct_nls_r_st_f1 strict_tone ///
    "Regular EBM-GML: strict Tone singleton rule"
ebm_export_rtf lct_nls_r_ce_f1 common_eps_extension ///
    "Regular EBM-GML: common-epsilon extension"
ebm_export_rtf lct_nls_r_cb_f1 carbon_slack_extension ///
    "Regular EBM-GML: carbon-slack extension"

/*--------------------- 6. 0—P95边际效应曲线 --------------------*/
capture program drop ebm_margin_curve
program define ebm_margin_curve
    args outcome stem title_note
    quietly xtreg `outcome' c.GF##c.GFP $full_controls i.Year, ///
        fe vce(cluster city_id)
    quietly summarize GFP if e(sample), detail
    local p95 = r(p95)
    assert `p95' > 0
    local step = `p95' / 20
    quietly margins, dydx(GF) at(GFP=(0(`step')`p95')) ///
        saving("$out/边际效应曲线_`stem'_完整精度.dta", replace)
    marginsplot, recast(line) recastci(rarea) ///
        yline(0, lpattern(dash) lcolor(gs8)) ///
        title("`title_note'") ///
        xtitle("GFP（0—样本P95）") ytitle("GF对EBM-GML的边际效应") ///
        name(g_`stem', replace)
    graph export "$out/边际效应曲线_`stem'.png", replace width(2400)
    preserve
        use "$out/边际效应曲线_`stem'_完整精度.dta", clear
        format _margin _se _ci_lb _ci_ub %12.4f
        export delimited using "$out/边际效应曲线_`stem'_四位小数.csv", ///
            replace datafmt
    restore
end

ebm_margin_curve lct_nls_r_st_f1 strict_tone "GF边际效应：strict Tone"
ebm_margin_curve lct_nls_r_ce_f1 common_eps "GF边际效应：common epsilon"
ebm_margin_curve lct_nls_r_cb_f1 carbon_slack "GF边际效应：carbon slack"

/*-------------------------- 7. 数据质量 --------------------------*/
quietly count if GFP == 0
scalar GFP_ZERO_N = r(N)
scalar GFP_ZERO_SHARE = r(N) / CLEANED_N
quietly summarize GFP, detail
scalar GFP_MIN = r(min)
scalar GFP_P75 = r(p75)
scalar GFP_P90 = r(p90)
scalar GFP_P95 = r(p95)
scalar GFP_MAX = r(max)
quietly count if common_regular == 1
scalar COMMON_N = r(N)

tempname qpost
postfile `qpost' str52 check double value str110 note ///
    using "$out/数据与样本核验_完整精度.dta", replace
post `qpost' ("Measurement_rows") (MEASURE_N) ("NLSUM严格273城x12年")
post `qpost' ("Measurement_cities") (MEASURE_CITIES) ("Provname-Cityname")
post `qpost' ("Measurement_year_min") (MEASURE_YMIN) ("NLSUM起点")
post `qpost' ("Measurement_year_max") (MEASURE_YMAX) ("NLSUM终点")
post `qpost' ("Cleaned_rows") (CLEANED_N) ("GF/GFP与控制变量主数据")
post `qpost' ("Cleaned_cities") (CLEANED_CITIES) ("Cleaned城市数")
post `qpost' ("Merge_matched") (MERGE_MATCHED) ///
    ("Cleaned与NLSUM测度1:1匹配；实际为3201")
post `qpost' ("Merge_master_only") (MERGE_MASTER_ONLY) ("Cleaned有而NLSUM测度无")
post `qpost' ("Merge_using_only") (MERGE_USING_ONLY) ///
    ("75条NLSUM测度键在Cleaned中缺失；全量输出且未填补")
post `qpost' ("GF_merge_nonmutation_maxdiff") ///
    (GF_MERGE_NONMUTATION_MAXDIFF) ///
    ("GF只读Cleaned；这是merge前后非突变检查，非独立冻结源复核")
post `qpost' ("GFP_merge_nonmutation_maxdiff") ///
    (GFP_MERGE_NONMUTATION_MAXDIFF) ///
    ("GFP只读Cleaned；这是merge前后非突变检查，非独立版本复核")
post `qpost' ("Super_infeasible_each_spec") (1) ("广东-深圳市-2023；三构念口径相同")
post `qpost' ("Regular_forward_links_each") (3003) ("273城x11条t到t+1链接")
post `qpost' ("Super_forward_links_each") (3002) ("2023末点不可行使一条前向链接缺失")
post `qpost' ("Common_regular_fullcontrol_N") (COMMON_N) ("三个regular口径全控制共同样本")
post `qpost' ("GFP_zero_rows") (GFP_ZERO_N) ("政策关注度零值")
post `qpost' ("GFP_zero_share") (GFP_ZERO_SHARE) ("政策关注度零值比例")
post `qpost' ("GFP_min") (GFP_MIN) ("全Cleaned支持区间")
post `qpost' ("GFP_p75") (GFP_P75) ("全Cleaned支持点")
post `qpost' ("GFP_p90") (GFP_P90) ("全Cleaned支持点")
post `qpost' ("GFP_p95") (GFP_P95) ("全Cleaned支持点")
post `qpost' ("GFP_max") (GFP_MAX) ("全Cleaned支持区间")
post `qpost' ("Significance_based_filtering") (0) ("未按符号或p值选参")
postclose `qpost'

use "$out/数据与样本核验_完整精度.dta", clear
format value %16.4f
export delimited using "$out/数据与样本核验_四位小数.csv", replace datafmt

display as result "===== EBM-GML GF/GFP实证完成 ====="
display as text "注意：NLSUM覆盖2012—2023；_f1模型基期年为2012—2022。"
display as text "super仅为可行子样本诊断，不作主结论。"
display as text "输出目录：$out"
log close ebmgml
