/*=============================================================================
  探索性规格全集：经济低碳转型（LCT）的未来时间尺度诊断

  研究目的：
    1. 不是寻找显著结果，而是一次性、完整地检验具有事前理论依据的
       1年、3年和5年未来变化口径；
    2. 将政策/金融条件置于基期t，结果变量测量t之后的变化，避免把
       t-1→t的变化与t期GF机械地解释为政策传导；
    3. 保留全部规格并分别对GF主效应和GF×GFP交互项实施BH多重检验。

  冻结的结果变量（均为“数值越大表示改善”）：
    Radial_GML_h = 100/h * sum_{s=1}^h ln(LCT_{t+s})
    SBM_GML_h    = 100/h * sum_{s=1}^h ln(LCT_SBM_{t+s})
    CEI_h        = 100/h * [ln(CEI_{t+h})  - ln(CEI_t)]
    LCEE_h       = 100/h * [ln(LCEE_{t+h}) - ln(LCEE_t)]
    h = 1, 3, 5。

  注意：
    - 原径向GML与SBM-GML乘积仅使用2013年及以后的真实相邻期指数；
      2012年人为展示值1绝不进入乘积。
    - 每个观测的GF、GFP和控制变量均取基期t。
    - 回归统一为城市FE + 基期年份FE，城市层面聚类稳健标准误。
    - primary使用各模型自身可用样本；common_h5将所有规格限制在四类
      5年结果变量共同可用的基期样本，专门识别样本变化影响。
    - 本文件不按系数方向或显著性筛选、删除或追加规格。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

global project "/Users/feiyang/Desktop/实证研究"
global source  "$project/整合完成数据_Cleaned.xlsx"
global sbm     "/Users/feiyang/Desktop/数据低碳转型/LCT_SBM_GML结果/LCT_SBM_GML_稳健口径_290.csv"
global out     "$project/LCT探索性规格全集_不按显著性筛选"

capture mkdir "$out"
capture log close _all
log using "$out/探索性规格全集_LCT未来时间尺度.log", replace text name(multilog)

global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

/*-------------------------- 1. 数据读取与核验 --------------------------*/
display as result "===== 1. 读取Cleaned与290城SBM-GML数据 ====="
confirm file "$source"
confirm file "$sbm"

import delimited using "$sbm", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
confirm numeric variable LCT_SBM_GML_actual
assert missing(LCT_SBM_GML_actual) if Year == 2012
assert LCT_SBM_GML_actual > 0 if Year >= 2013
keep Provname Cityname Year LCT_SBM_GML_actual
tempfile sbm290
save `sbm290', replace

import excel "$source", sheet("Sheet1") firstrow clear
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
quietly count
scalar SOURCE_N = r(N)
assert SOURCE_N == 3325

foreach v in LCT LCEE CEI GF GFP $controls {
    confirm numeric variable `v'
    assert !missing(`v')
}
assert LCT > 0
assert LCT == 1 if Year == 2012
assert LCEE > 0
assert CEI > 0
assert inrange(GFP, 0, 1)

merge 1:1 Provname Cityname Year using `sbm290', keep(master match)
quietly count if _merge == 1
scalar SBM_UNMATCHED = r(N)
assert SBM_UNMATCHED == 0
drop _merge
rename LCT_SBM_GML_actual LCT_SBM
assert missing(LCT_SBM) if Year == 2012
assert LCT_SBM > 0 if Year >= 2013

egen long city_id = group(Provname Cityname), label
isid city_id Year
xtset city_id Year
egen byte __citytag = tag(city_id)
quietly count if __citytag
scalar SOURCE_CITIES = r(N)
assert SOURCE_CITIES == 282
drop __citytag

/*---------------------- 2. 冻结的未来变化规格全集 ----------------------*/
display as result "===== 2. 构造1年、3年和5年未来变化指标 ====="

foreach h in 1 3 5 {
    * 原径向GML：未来h个真实相邻期指数的几何平均对数变化。
    generate double Radial_GML_`h' = 0
    generate byte __n_rad_`h' = 0
    forvalues s = 1/`h' {
        replace Radial_GML_`h' = Radial_GML_`h' + ln(F`s'.LCT) ///
            if !missing(F`s'.LCT) & F`s'.LCT > 0
        replace __n_rad_`h' = __n_rad_`h' + 1 ///
            if !missing(F`s'.LCT) & F`s'.LCT > 0
    }
    replace Radial_GML_`h' = 100 / `h' * Radial_GML_`h' ///
        if __n_rad_`h' == `h'
    replace Radial_GML_`h' = . if __n_rad_`h' < `h'
    assert Year + `h' <= 2023 if !missing(Radial_GML_`h')
    drop __n_rad_`h'

    * SBM-GML：只使用LCT_SBM真实值；2012年在该变量中本来就是缺失。
    generate double SBM_GML_`h' = 0
    generate byte __n_sbm_`h' = 0
    forvalues s = 1/`h' {
        replace SBM_GML_`h' = SBM_GML_`h' + ln(F`s'.LCT_SBM) ///
            if !missing(F`s'.LCT_SBM) & F`s'.LCT_SBM > 0
        replace __n_sbm_`h' = __n_sbm_`h' + 1 ///
            if !missing(F`s'.LCT_SBM) & F`s'.LCT_SBM > 0
    }
    replace SBM_GML_`h' = 100 / `h' * SBM_GML_`h' ///
        if __n_sbm_`h' == `h'
    replace SBM_GML_`h' = . if __n_sbm_`h' < `h'
    assert Year + `h' <= 2023 if !missing(SBM_GML_`h')
    drop __n_sbm_`h'

    * CEI与LCEE：未来h年端点相对基期的年均对数改善。
    generate double CEI_`h' = 100 / `h' * (ln(F`h'.CEI) - ln(CEI)) ///
        if CEI > 0 & F`h'.CEI > 0
    generate double LCEE_`h' = 100 / `h' * (ln(F`h'.LCEE) - ln(LCEE)) ///
        if LCEE > 0 & F`h'.LCEE > 0
    assert Year + `h' <= 2023 if !missing(CEI_`h')
    assert Year + `h' <= 2023 if !missing(LCEE_`h')

    label variable Radial_GML_`h' "原径向GML未来`h'年年均对数变化(%)"
    label variable SBM_GML_`h'    "SBM-GML未来`h'年年均对数变化(%)"
    label variable CEI_`h'        "CEI未来`h'年年均对数改善(%)"
    label variable LCEE_`h'       "LCEE未来`h'年年均对数改善(%)"
}

* 数值恒等式抽查：一年GML规格应等于下一期真实指数的100倍对数。
assert abs(Radial_GML_1 - 100 * ln(F.LCT)) < 1e-10 ///
    if !missing(Radial_GML_1)
assert abs(SBM_GML_1 - 100 * ln(F.LCT_SBM)) < 1e-10 ///
    if !missing(SBM_GML_1)

egen byte __miss_common = rowmiss(Radial_GML_5 SBM_GML_5 CEI_5 LCEE_5 ///
    GF GFP $controls)
generate byte common_h5 = (__miss_common == 0)
drop __miss_common
quietly count if common_h5
scalar COMMON_N = r(N)
egen byte __commontag = tag(city_id) if common_h5
quietly count if __commontag == 1
scalar COMMON_CITIES = r(N)
drop __commontag
quietly summarize Year if common_h5, meanonly
scalar COMMON_MIN_YEAR = r(min)
scalar COMMON_MAX_YEAR = r(max)

sort city_id Year
compress
save "$out/探索面板_LCT未来时间尺度.dta", replace
export delimited using "$out/探索面板_LCT未来时间尺度.csv", replace

/*------------------------- 3. 指标描述性统计 ---------------------------*/
tempname descpost
postfile `descpost' str12 construct byte horizon str24 outcome ///
    double N cities mean sd min p25 median p75 max positive_share ///
    using "$out/指标描述性统计.dta", replace

foreach c in Radial_GML SBM_GML CEI LCEE {
    foreach h in 1 3 5 {
        local y "`c'_`h'"
        quietly summarize `y', detail
        local n = r(N)
        local mean = r(mean)
        local sd = r(sd)
        local min = r(min)
        local p25 = r(p25)
        local med = r(p50)
        local p75 = r(p75)
        local max = r(max)
        quietly count if `y' > 0 & !missing(`y')
        local pos = r(N) / `n'
        egen byte __ytag = tag(city_id) if !missing(`y')
        quietly count if __ytag == 1
        local cities = r(N)
        drop __ytag
        post `descpost' ("`c'") (`h') ("`y'") (`n') (`cities') ///
            (`mean') (`sd') (`min') (`p25') (`med') (`p75') (`max') (`pos')
    }
}
postclose `descpost'

/*------------------------- 4. 回归结果收集程序 -------------------------*/
capture program drop post_one_model
program define post_one_model
    args analysis_set construct horizon outcome model_type rhs filter

    quietly xtreg `outcome' `rhs' i.Year if `filter', fe vce(cluster city_id)
    local N = e(N)
    local cities = e(N_g)
    local r2w = e(r2_w)
    local dfr = e(df_r)
    quietly summarize Year if e(sample), meanonly
    local minyear = r(min)
    local maxyear = r(max)

    if "`model_type'" == "main" local terms "GF"
    if "`model_type'" == "moderation" local terms "GF GFP c.GF#c.GFP"

    foreach term of local terms {
        local b = _b[`term']
        local se = _se[`term']
        local p = 2 * ttail(`dfr', abs(`b' / `se'))
        local crit = invttail(`dfr', 0.025)
        local lb = `b' - `crit' * `se'
        local ub = `b' + `crit' * `se'
        post $REGPOST ("`analysis_set'") ("`construct'") (`horizon') ///
            ("`outcome'") ("`model_type'") ("`term'") ///
            (`b') (`se') (`p') (`lb') (`ub') (`N') (`cities') (`r2w') ///
            (`minyear') (`maxyear') ("Yes") ("Yes") ("City")
    }
end

tempname regpost
postfile `regpost' str16 analysis_set str12 construct byte horizon ///
    str24 outcome str16 model_type str24 term ///
    double coefficient std_error p_value ci_low ci_high N cities r2_within ///
    base_year_min base_year_max str4 city_fe str4 base_year_fe str8 se_cluster ///
    using "$out/规格全集回归结果_全部.dta", replace
global REGPOST "`regpost'"

display as result "===== 3. 模型自身样本：全部12个结果变量 ====="
foreach c in Radial_GML SBM_GML CEI LCEE {
    foreach h in 1 3 5 {
        local y "`c'_`h'"
        post_one_model "primary" "`c'" `h' "`y'" "main" ///
            "GF $controls" "1"
        post_one_model "primary" "`c'" `h' "`y'" "moderation" ///
            "c.GF##c.GFP $controls" "1"
    }
}

display as result "===== 4. 共同h=5基期样本：全部12个结果变量 ====="
foreach c in Radial_GML SBM_GML CEI LCEE {
    foreach h in 1 3 5 {
        local y "`c'_`h'"
        post_one_model "common_h5" "`c'" `h' "`y'" "main" ///
            "GF $controls" "common_h5 == 1"
        post_one_model "common_h5" "`c'" `h' "`y'" "moderation" ///
            "c.GF##c.GFP $controls" "common_h5 == 1"
    }
}

postclose `regpost'
macro drop REGPOST

/*-------------------------- 5. BH多重检验 -----------------------------*/
use "$out/规格全集回归结果_全部.dta", clear
assert _N == 96
assert !missing(coefficient, std_error, p_value, ci_low, ci_high, N, cities)
generate long result_id = _n
generate byte expected_positive = 1
generate byte direction_positive = (coefficient > 0) if !missing(coefficient)
generate byte raw_p_lt_10 = (p_value < .10) if !missing(p_value)
generate byte raw_p_lt_05 = (p_value < .05) if !missing(p_value)

generate str36 bh_family = ""
replace bh_family = analysis_set + "_GF_main" ///
    if model_type == "main" & term == "GF"
replace bh_family = analysis_set + "_GFxGFP" ///
    if model_type == "moderation" & term == "c.GF#c.GFP"

preserve
    keep if bh_family != ""
    sort bh_family p_value result_id
    by bh_family: generate int bh_rank = _n
    by bh_family: generate int bh_tests = _N
    generate double __q_raw = p_value * bh_tests / bh_rank
    gsort bh_family -bh_rank
    by bh_family: generate double p_bh = __q_raw if _n == 1
    by bh_family: replace p_bh = min(__q_raw, p_bh[_n-1]) if _n > 1
    replace p_bh = min(p_bh, 1)
    keep result_id bh_family bh_rank bh_tests p_bh
    tempfile bhvals
    save `bhvals', replace
restore

drop bh_family
merge 1:1 result_id using `bhvals', nogen
quietly count if !missing(p_bh)
assert r(N) == 48
assert bh_tests == 12 if !missing(p_bh)
assert p_bh + 1e-12 >= p_value if !missing(p_bh)
generate byte bh_p_lt_10 = (p_bh < .10) if !missing(p_bh)
generate byte bh_p_lt_05 = (p_bh < .05) if !missing(p_bh)
order result_id analysis_set construct horizon outcome model_type term ///
    coefficient std_error p_value p_bh bh_family bh_rank bh_tests ///
    ci_low ci_high direction_positive raw_p_lt_10 raw_p_lt_05 ///
    bh_p_lt_10 bh_p_lt_05 N cities r2_within base_year_min base_year_max ///
    city_fe base_year_fe se_cluster
sort analysis_set construct horizon model_type term
format coefficient std_error p_value p_bh ci_low ci_high r2_within %12.8f
format N cities base_year_min base_year_max %12.0f
save "$out/规格全集回归结果_全部.dta", replace
export delimited using "$out/规格全集回归结果_全部.csv", replace datafmt

preserve
    keep if bh_family != ""
    sort analysis_set bh_family p_value construct horizon
    save "$out/BH校正核心检验.dta", replace
    export delimited using "$out/BH校正核心检验.csv", replace datafmt
restore

preserve
    format coefficient std_error p_value p_bh ci_low ci_high r2_within %12.4f
    export delimited using "$out/规格全集回归结果_四位小数.csv", replace datafmt
restore

/*------------------------- 6. 结果方向汇总 -----------------------------*/
preserve
    keep if bh_family != ""
    collapse (count) tests=p_value ///
        (sum) positive=direction_positive raw_sig_10=raw_p_lt_10 ///
        raw_sig_05=raw_p_lt_05 bh_sig_10=bh_p_lt_10 bh_sig_05=bh_p_lt_05, ///
        by(analysis_set bh_family)
    generate double positive_share = positive / tests
    order analysis_set bh_family tests positive positive_share ///
        raw_sig_10 raw_sig_05 bh_sig_10 bh_sig_05
    format positive_share %9.4f
    save "$out/多重检验汇总.dta", replace
    export delimited using "$out/多重检验汇总.csv", replace datafmt
restore

/*------------------------- 7. 数据质量清单 -----------------------------*/
preserve
    clear
    set obs 10
    generate str56 check = ""
    generate double value = .
    replace check = "Cleaned_source_rows" in 1
    replace value = SOURCE_N in 1
    replace check = "Cleaned_source_cities" in 2
    replace value = SOURCE_CITIES in 2
    replace check = "SBM_unmatched_rows" in 3
    replace value = SBM_UNMATCHED in 3
    replace check = "Common_h5_rows" in 4
    replace value = COMMON_N in 4
    replace check = "Common_h5_cities" in 5
    replace value = COMMON_CITIES in 5
    replace check = "Common_h5_base_year_min" in 6
    replace value = COMMON_MIN_YEAR in 6
    replace check = "Common_h5_base_year_max" in 7
    replace value = COMMON_MAX_YEAR in 7
    replace check = "Primary_GF_tests_for_BH" in 8
    replace value = 12 in 8
    replace check = "Primary_interaction_tests_for_BH" in 9
    replace value = 12 in 9
    replace check = "Significance_based_filtering" in 10
    replace value = 0 in 10
    format value %16.4f
    export delimited using "$out/样本与规格核验.csv", replace datafmt
restore

use "$out/指标描述性统计.dta", clear
format N cities %12.0f
format mean sd min p25 median p75 max positive_share %12.4f
sort construct horizon
save "$out/指标描述性统计.dta", replace
export delimited using "$out/指标描述性统计.csv", replace datafmt

display as result "===== 探索性规格全集运行完成 ====="
display as text "所有规格均已保留；未根据系数方向、原始p值或BH校正结果筛选。"
display as text "结果目录：$out"
log close multilog
exit, clear
