/* 只改变CO2弱可处置等式/自由处置不等式的GML诊断，所有结果另存。 */
version 18.0
clear all
set more off
set linesize 255

global project "/Users/feiyang/Desktop/实证研究"
global out "$project/GML约束差异诊断"
global compare "$out/GML等式与不等式_290城逐键比较.csv"
global cleaned "$project/整合完成数据_Cleaned.xlsx"
global strict "/Users/feiyang/Desktop/数据低碳转型/LCT_GML结果/LCT_主口径_273.csv"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

capture mkdir "$out"
capture log close _all
log using "$out/诊断_GML_CO2约束等式与不等式.log", replace text name(gmlconstraint)

confirm file "$compare"
confirm file "$cleaned"
confirm file "$strict"
import delimited using "$strict", clear varnames(1) encoding("utf-8") case(preserve)
keep Provname Cityname
duplicates drop
isid Provname Cityname
generate byte strict273_source = 1
tempfile strictcities
save `strictcities', replace

import delimited using "$compare", clear varnames(1) encoding("utf-8") case(preserve) asdouble
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
assert missing(LCT_GML_equality_actual) if Year == 2012
assert missing(LCT_GML_inequality_actual) if Year == 2012
assert missing(LCT_GML_equality_f1) if Year == 2023
assert missing(LCT_GML_inequality_f1) if Year == 2023
tempfile gmlcompare
save `gmlcompare', replace

import excel "$cleaned", sheet("Sheet1") firstrow clear
isid Provname Cityname Year
foreach variable in GF GFP $controls {
    confirm numeric variable `variable'
    assert !missing(`variable')
}
merge 1:1 Provname Cityname Year using `gmlcompare', keep(master match)
assert _merge == 3
drop _merge
merge m:1 Provname Cityname using `strictcities', keep(master match)
generate byte strict273_cleaned = (_merge == 3)
drop _merge
egen long city_id = group(Provname Cityname), label
xtset city_id Year
tempfile empirical
save `empirical', replace

tempname resultsh
postfile `resultsh' str12 constraint str8 model str24 term double coefficient ///
    std_error p_value ci_low ci_high N cities r2_within using "$out/GML约束回归结果_完整精度.dta", replace
global RESULTH "`resultsh'"

capture program drop post_model
program define post_model
    args constraint outcome model rhs terms
    quietly xtreg `outcome' `rhs' i.Year, fe vce(cluster city_id)
    local dfr = e(df_r)
    local crit = invttail(`dfr', .025)
    foreach term of local terms {
        local b = _b[`term']
        local se = _se[`term']
        local p = 2 * ttail(`dfr', abs(`b'/`se'))
        local lb = `b' - `crit' * `se'
        local ub = `b' + `crit' * `se'
        post $RESULTH ("`constraint'") ("`model'") ("`term'") (`b') (`se') (`p') ///
            (`lb') (`ub') (e(N)) (e(N_g)) (e(r2_w))
    }
end

foreach constraint in equality inequality {
    local outcome LCT_GML_`constraint'_f1
    post_model "`constraint'" `outcome' M1 "GF" "GF"
    post_model "`constraint'" `outcome' M3 "GF $controls" "GF"
    post_model "`constraint'" `outcome' MOD3 "c.GF##c.GFP $controls" "GF GFP c.GF#c.GFP"
}
postclose `resultsh'
macro drop RESULTH

use "$out/GML约束回归结果_完整精度.dta", clear
format coefficient std_error p_value ci_low ci_high r2_within %12.4f
format N cities %12.0f
sort model term constraint
export delimited using "$out/GML约束回归结果_四位小数.csv", replace datafmt
save "$out/GML约束回归结果_完整精度.dta", replace

/* 时点、样本和极端值诊断：预先固定，不据结果筛选。 */
use `empirical', clear
xtset city_id Year
generate double ln_GML_equality_f1 = ln(LCT_GML_equality_f1)
generate double ln_GML_inequality_f1 = ln(LCT_GML_inequality_f1)
generate byte equality_in_080_125 = inrange(LCT_GML_equality_f1, .80, 1.25) ///
    if !missing(LCT_GML_equality_f1)
quietly summarize LCT_GML_equality_f1, detail
scalar EQ_P1 = r(p1)
scalar EQ_P99 = r(p99)
generate byte equality_in_p1_p99 = inrange(LCT_GML_equality_f1, EQ_P1, EQ_P99) ///
    if !missing(LCT_GML_equality_f1)
generate byte energy_next_abs_lt50 = abs(next_growth_EnergyCons) < .50 ///
    if !missing(next_growth_EnergyCons)
generate byte all_core_next_abs_lt50 = ///
    abs(next_growth_FixedCapital) < .50 & abs(next_growth_Employed) < .50 & ///
    abs(next_growth_EnergyCons) < .50 & abs(next_growth_GDP) < .50 & ///
    abs(next_growth_CO2) < .50 if !missing(next_growth_FixedCapital, ///
    next_growth_Employed, next_growth_EnergyCons, next_growth_GDP, next_growth_CO2)

tempname diagh
postfile `diagh' str40 specification double coefficient std_error p_value ///
    ci_low ci_high N cities r2_within using "$out/GML负系数稳健性诊断_完整精度.dta", replace
global DIAGH "`diagh'"

capture program drop post_diag
program define post_diag
    args specification outcome filter
    quietly xtreg `outcome' GF $controls i.Year if `filter', fe vce(cluster city_id)
    local dfr = e(df_r)
    local b = _b[GF]
    local se = _se[GF]
    local p = 2 * ttail(`dfr', abs(`b'/`se'))
    local crit = invttail(`dfr', .025)
    post $DIAGH ("`specification'") (`b') (`se') (`p') ///
        (`b'-`crit'*`se') (`b'+`crit'*`se') (e(N)) (e(N_g)) (e(r2_w))
end

post_diag "equality_f1_full" LCT_GML_equality_f1 "1"
post_diag "inequality_f1_full" LCT_GML_inequality_f1 "1"
post_diag "equality_f1_strict273" LCT_GML_equality_f1 "strict273_cleaned==1"
post_diag "inequality_f1_strict273" LCT_GML_inequality_f1 "strict273_cleaned==1"
post_diag "equality_main273_f1" LCT_GML_main273_f1 "1"
post_diag "equality_input_output273_f1" LCT_GML_input_output_f1 "1"
post_diag "equality_vrs273_f1" LCT_GML_vrs_f1 "1"
post_diag "equality_mean_energy273_f1" LCT_GML_mean_energy_f1 "1"
post_diag "equality_f1_drop_outside_080_125" LCT_GML_equality_f1 "equality_in_080_125==1"
post_diag "equality_f1_drop_p1_p99" LCT_GML_equality_f1 "equality_in_p1_p99==1"
post_diag "equality_f1_energy_growth_lt50" LCT_GML_equality_f1 "energy_next_abs_lt50==1"
post_diag "equality_f1_all_core_growth_lt50" LCT_GML_equality_f1 "all_core_next_abs_lt50==1"
post_diag "ln_equality_f1_full" ln_GML_equality_f1 "1"
post_diag "ln_inequality_f1_full" ln_GML_inequality_f1 "1"
post_diag "equality_endpoint_contemporaneous" LCT_GML_equality_actual "1"
post_diag "inequality_endpoint_contemporaneous" LCT_GML_inequality_actual "1"

forvalues omitted_year = 2012/2022 {
    post_diag "equality_f1_drop_year_`omitted_year'" LCT_GML_equality_f1 ///
        "Year!=`omitted_year'"
}

postclose `diagh'
macro drop DIAGH
use "$out/GML负系数稳健性诊断_完整精度.dta", clear
format coefficient std_error p_value ci_low ci_high r2_within %12.4f
format N cities %12.0f
export delimited using "$out/GML负系数稳健性诊断_四位小数.csv", replace datafmt
save "$out/GML负系数稳健性诊断_完整精度.dta", replace

display as result "===== CO2约束等式/不等式GML诊断完成 ====="
log close gmlconstraint
exit, clear
