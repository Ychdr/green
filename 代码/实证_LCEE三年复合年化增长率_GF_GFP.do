/*=============================================================================
  LCEE三年复合年化增长率与GF/GFP：独立、可复现Stata程序

  主指标：LCT_LCEE3 = 100*{[LCEE_(t+3)/LCEE_t]^(1/3)-1}

  固定口径：
    1. 先在NDDF源表290城、2012—2023完整面板中计算动态指标；
    2. 再以基期城市—年份键合并Cleaned，不在不平衡分析面板内直接取F3；
    3. 指标记录于基期t，以GF_t、GFP_t解释t至t+3的变化；
    4. 2021—2023没有可观测t+3终点，不填补、不人工设定数值；
    5. 正文M3使用原论文八项控制；城市FE、年份FE、城市聚类标准误；
    6. 同步保存三年年化对数增长率，只用于数学恒等核验，不作为第二主指标。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

global project     "/Users/feiyang/Desktop/实证研究"
global cleaned     "$project/整合完成数据_Cleaned.xlsx"
global nddf_source "/Users/feiyang/Desktop/数据低碳转型/城市低碳转型效率NDDF.xlsx"
global out         "$project/LCEE三年复合年化增长率_独立实证结果"

global controls_m2    "GDP_growth lnFDI Ind3_ratio fin"
global controls_full8 "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

capture mkdir "$out"
capture log close _all
log using "$out/实证_LCEE三年复合年化增长率_GF_GFP.log", replace text name(lcee3)

display as result "===== 0. 输入文件与运行环境 ====="
confirm file "$cleaned"
confirm file "$nddf_source"
which xtreg
which esttab

/*-------------------- 1. 完整290城源面板测算 ------------------------*/
display as result "===== 1. 在NDDF源表完整面板测算LCEE三年复合年化增长率 ====="
import excel "$nddf_source", sheet("Sheet1") firstrow clear

isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
quietly count
assert r(N) == 3480

egen long __source_city = group(Provname Cityname)
xtset __source_city Year
by __source_city: assert _N == 12
quietly egen byte __source_tag0 = tag(__source_city)
quietly count if __source_tag0
assert r(N) == 290
drop __source_tag0

confirm numeric variable EEP
assert EEP > 0 & EEP < .
capture confirm string variable status
if !_rc assert status == "Optimal"

rename EEP LCEE_source

* 主指标：三年复合年化增长率；正值表示LCEE在三年窗口内年均改善。
generate double LCT_LCEE3 = 100*((F3.LCEE_source/LCEE_source)^(1/3)-1) ///
    if LCEE_source > 0 & F3.LCEE_source > 0

* 只作恒等核验和复现审计，不作为第二主指标进入回归。
generate double LCT_LCEE3_logcheck = (100/3)* ///
    (ln(F3.LCEE_source)-ln(LCEE_source)) ///
    if LCEE_source > 0 & F3.LCEE_source > 0

label variable LCT_LCEE3 "LCEE三年复合年化增长率(%)"
label variable LCT_LCEE3_logcheck "LCEE三年年化对数增长率(恒等核验)"

assert missing(LCT_LCEE3) if Year > 2020
assert Year <= 2020 if !missing(LCT_LCEE3)
assert abs(LCT_LCEE3_logcheck - 100*ln(1+LCT_LCEE3/100)) < 1e-9 ///
    if !missing(LCT_LCEE3_logcheck, LCT_LCEE3)

generate double __identity_error = abs(LCT_LCEE3_logcheck - ///
    100*ln(1+LCT_LCEE3/100)) if !missing(LCT_LCEE3_logcheck, LCT_LCEE3)
quietly summarize __identity_error, meanonly
scalar LCEE3_IDENTITY_MAXERR = r(max)
assert LCEE3_IDENTITY_MAXERR < 1e-9
drop __identity_error

quietly count if !missing(LCT_LCEE3)
scalar LCEE3_SOURCE_VALID_N = r(N)
assert LCEE3_SOURCE_VALID_N == 2610
quietly egen byte __source_tag = tag(__source_city) if !missing(LCT_LCEE3)
quietly count if __source_tag
scalar LCEE3_SOURCE_VALID_CITIES = r(N)
assert LCEE3_SOURCE_VALID_CITIES == 290
drop __source_tag __source_city

keep Provname Cityname Year LCEE_source LCT_LCEE3 LCT_LCEE3_logcheck
tempfile lcee3_source
save `lcee3_source', replace

/*-------------------- 2. 按基期合并Cleaned --------------------------*/
display as result "===== 2. 按基期城市—年份键合并Cleaned ====="
import excel "$cleaned", sheet("Sheet1") firstrow clear

isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
quietly count
assert r(N) == 3325

egen byte __citytag0 = tag(Provname Cityname)
quietly count if __citytag0
assert r(N) == 282
drop __citytag0

foreach v in LCEE GF GFP $controls_full8 {
    confirm numeric variable `v'
}
foreach v in GF GFP $controls_full8 {
    assert !missing(`v')
}

merge 1:1 Provname Cityname Year using `lcee3_source'
assert _merge != 1
drop if _merge == 2
assert _merge == 3
drop _merge

* 核验Cleaned中的LCEE没有偏离原NDDF/EEP源表。
generate double __lcee_diff = abs(LCEE-LCEE_source)
quietly summarize __lcee_diff, meanonly
scalar LCEE_SOURCE_MAXDIFF = r(max)
assert LCEE_SOURCE_MAXDIFF == 0
drop __lcee_diff

egen long city_id = group(Provname Cityname), label
isid city_id Year
xtset city_id Year
generate double GFxGFP = GF*GFP
label variable GFxGFP "GF×GFP"

quietly count if !missing(LCT_LCEE3)
scalar LCEE3_ANALYSIS_AVAILABLE_N = r(N)
quietly egen byte __valid_tag = tag(city_id) if !missing(LCT_LCEE3)
quietly count if __valid_tag
scalar LCEE3_ANALYSIS_AVAILABLE_CITIES = r(N)
drop __valid_tag

quietly summarize LCT_LCEE3, detail
scalar LCEE3_MEAN = r(mean)
scalar LCEE3_SD   = r(sd)
scalar LCEE3_MIN  = r(min)
scalar LCEE3_P1   = r(p1)
scalar LCEE3_P50  = r(p50)
scalar LCEE3_P99  = r(p99)
scalar LCEE3_MAX  = r(max)
quietly count if LCT_LCEE3 > 0 & !missing(LCT_LCEE3)
scalar LCEE3_POSITIVE_SHARE = r(N)/LCEE3_ANALYSIS_AVAILABLE_N

order Provname Cityname Year city_id LCT_LCEE3 LCT_LCEE3_logcheck ///
    LCEE LCEE_source GF GFP GFxGFP
sort city_id Year
compress
save "$out/LCEE三年复合年化增长率_分析面板.dta", replace
export delimited using "$out/LCEE三年复合年化增长率_分析面板.csv", replace

/*-------------------- 3. M1/M2/M3主效应与调节效应 ------------------*/
display as result "===== 3. M1/M2/M3：城市FE、年份FE、城市聚类标准误 ====="
tempname resh margh
postfile `resh' str4 stage str24 specification str12 model str12 effect ///
    str3 city_fe str3 year_fe double b se t p ci_low ci_high N cities ///
    r2_within year_min year_max using ///
    "$out/LCEE三年复合年化增长率_全部模型_完整精度.dta", replace
global RESH "`resh'"

postfile `margh' str4 stage str24 specification str8 support double GFP_value ///
    marginal_b se p ci_low ci_high N cities r2_within using ///
    "$out/LCEE三年复合年化增长率_边际效应_完整精度.dta", replace
global MARGH "`margh'"

capture program drop lcee3_fit
program define lcee3_fit
    args stage specification controls estmain estmod

    quietly xtreg LCT_LCEE3 GF `controls' i.Year, fe vce(cluster city_id)
    eststo `estmain'
    estadd local city_fe "Yes"
    estadd local year_fe "Yes"
    local b  = _b[GF]
    local se = _se[GF]
    local t  = `b'/`se'
    local p  = 2*ttail(e(df_r), abs(`t'))
    local cv = invttail(e(df_r), 0.025)
    quietly summarize Year if e(sample), meanonly
    post $RESH ("`stage'") ("`specification'") ("main") ("GF") ///
        ("Yes") ("Yes") (`b') (`se') (`t') (`p') ///
        (`b'-`cv'*`se') (`b'+`cv'*`se') (e(N)) (e(N_g)) (e(r2_w)) ///
        (r(min)) (r(max))

    quietly xtreg LCT_LCEE3 GF GFP GFxGFP `controls' i.Year, ///
        fe vce(cluster city_id)
    eststo `estmod'
    estadd local city_fe "Yes"
    estadd local year_fe "Yes"
    local modN = e(N)
    local modcities = e(N_g)
    local modr2 = e(r2_w)
    foreach x in GF GFP GFxGFP {
        local b  = _b[`x']
        local se = _se[`x']
        local t  = `b'/`se'
        local p  = 2*ttail(e(df_r), abs(`t'))
        local cv = invttail(e(df_r), 0.025)
        quietly summarize Year if e(sample), meanonly
        post $RESH ("`stage'") ("`specification'") ("moderation") ("`x'") ///
            ("Yes") ("Yes") (`b') (`se') (`t') (`p') ///
            (`b'-`cv'*`se') (`b'+`cv'*`se') (e(N)) (e(N_g)) (e(r2_w)) ///
            (r(min)) (r(max))
    }

    quietly summarize GFP if e(sample), detail
    local g0  = 0
    local g75 = r(p75)
    local g90 = r(p90)
    local g95 = r(p95)
    foreach s in g0 g75 g90 g95 {
        local z = ``s''
        quietly lincom GF + `z'*GFxGFP
        post $MARGH ("`stage'") ("`specification'") ("`s'") (`z') ///
            (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) ///
            (`modN') (`modcities') (`modr2')
    }
end

eststo clear
lcee3_fit "M1" "M1_no_controls" ""                "M1_main" "M1_mod"
lcee3_fit "M2" "M2_partial4"    "$controls_m2"    "M2_main" "M2_mod"
lcee3_fit "M3" "M3_full8_main"  "$controls_full8" "M3_main" "M3_mod"

postclose `resh'
postclose `margh'
macro drop RESH MARGH

/*-------------------- 4. 回归表与四位小数结果 -----------------------*/
esttab M1_main M2_main M3_main using ///
    "$out/LCEE三年复合年化增长率_GF主效应.rtf", replace ///
    keep(GF) b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N N_g r2_w city_fe year_fe, fmt(%9.0f %9.0f %9.4f %s %s) ///
        labels("观测值" "城市数" "R-squared(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("M1" "M2" "M3八项控制") ///
    title("GF与LCEE三年复合年化增长率：主效应") ///
    addnotes("M3使用原论文八项控制变量" ///
             "括号内为城市层面聚类稳健标准误") compress nogaps

esttab M1_mod M2_mod M3_mod using ///
    "$out/LCEE三年复合年化增长率_GF_GFP调节效应.rtf", replace ///
    keep(GF GFP GFxGFP) b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N N_g r2_w city_fe year_fe, fmt(%9.0f %9.0f %9.4f %s %s) ///
        labels("观测值" "城市数" "R-squared(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("M1" "M2" "M3八项控制") ///
    title("GF、GFP与LCEE三年复合年化增长率：调节效应") ///
    addnotes("交互模型同时纳入GF、GFP和GF乘GFP" ///
             "括号内为城市层面聚类稳健标准误") compress nogaps

use "$out/LCEE三年复合年化增长率_全部模型_完整精度.dta", clear
sort stage model effect
save "$out/LCEE三年复合年化增长率_全部模型_完整精度.dta", replace
preserve
foreach v in b se t p ci_low ci_high r2_within {
    tostring `v', generate(__`v') format(%12.4f) force
    drop `v'
    rename __`v' `v'
}
export delimited using "$out/LCEE三年复合年化增长率_全部模型_四位小数.csv", replace
restore

use "$out/LCEE三年复合年化增长率_边际效应_完整精度.dta", clear
sort stage support
save "$out/LCEE三年复合年化增长率_边际效应_完整精度.dta", replace
preserve
foreach v in GFP_value marginal_b se p ci_low ci_high r2_within {
    tostring `v', generate(__`v') format(%12.4f) force
    drop `v'
    rename __`v' `v'
}
export delimited using "$out/LCEE三年复合年化增长率_边际效应_四位小数.csv", replace
restore

/*-------------------- 5. 指标审计与完成标记 -------------------------*/
clear
set obs 1
generate str24 indicator = "LCT_LCEE3"
generate str72 formula = "100*{[LCEE_(t+3)/LCEE_t]^(1/3)-1}"
generate str20 source_period = "2012-2023"
generate str20 base_period = "2012-2020"
generate double source_valid_N = LCEE3_SOURCE_VALID_N
generate double source_valid_cities = LCEE3_SOURCE_VALID_CITIES
generate double merged_valid_N = LCEE3_ANALYSIS_AVAILABLE_N
generate double merged_valid_cities = LCEE3_ANALYSIS_AVAILABLE_CITIES
generate double mean = LCEE3_MEAN
generate double sd = LCEE3_SD
generate double min = LCEE3_MIN
generate double p1 = LCEE3_P1
generate double p50 = LCEE3_P50
generate double p99 = LCEE3_P99
generate double max = LCEE3_MAX
generate double positive_share = LCEE3_POSITIVE_SHARE
generate double identity_max_error = LCEE3_IDENTITY_MAXERR
generate double cleaned_source_maxdiff = LCEE_SOURCE_MAXDIFF
save "$out/LCEE三年复合年化增长率_指标审计.dta", replace
preserve
foreach v in mean sd min p1 p50 p99 max positive_share ///
    identity_max_error cleaned_source_maxdiff {
    tostring `v', generate(__`v') format(%12.4f) force
    drop `v'
    rename __`v' `v'
}
export delimited using "$out/LCEE三年复合年化增长率_指标审计_四位小数.csv", replace
restore

display as result _n "===== 运行验收摘要 ====="
display as result "源表有效LCT_LCEE3观测 = " %12.0f LCEE3_SOURCE_VALID_N
display as result "合并后有效LCT_LCEE3观测 = " %12.0f LCEE3_ANALYSIS_AVAILABLE_N
display as result "合并后覆盖城市 = " %12.0f LCEE3_ANALYSIS_AVAILABLE_CITIES
display as result "CAGR与对数增长恒等式最大误差 = " %12.4e LCEE3_IDENTITY_MAXERR
display as result "Cleaned LCEE与源表最大绝对差 = " %12.4e LCEE_SOURCE_MAXDIFF
display as result "输出目录：$out"
display as result "LCEE3_CAGR_STATA_RUN_COMPLETED"

log close lcee3

