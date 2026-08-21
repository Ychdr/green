/*=============================================================================
  冻结 GF 的四指标全局熵值法 epsilon 与径向 GML 负系数诊断

  原则：
    1. 固定 GreenCredit、GreenBond、GreenInvest、Agrins；
    2. 事前同时报告 epsilon=0.0001/0.001/0.01，不按 p 值选版本；
    3. 城市与年份固定效应，城市聚类标准误；
    4. 仅诊断数据敏感性，不将指标分项回归解释为因果机制。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255

global project "/Users/feiyang/Desktop/实证研究"
global out "$project/LCT_GML_GF质量与重点城市验证"
global panel "$project/LCT多口径重构与回归结果/实证面板_多口径LCT_GF_GFP.csv"
global gfpanel "$out/GF四指标_epsilon敏感性面板.csv"
global constructs "$out/GF构念诊断_多口径面板.csv"
global components "$out/GF四指标_清洗与归一化面板.csv"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

capture mkdir "$out"
capture log close _all
log using "$out/诊断_GF平移因子与径向GML.log", replace text name(gfaudit)

confirm file "$panel"
confirm file "$gfpanel"
confirm file "$constructs"
confirm file "$components"

/*----------------------------- 1. 合并 -----------------------------*/
import delimited using "$panel", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble
isid Provname Cityname Year
confirm numeric variable LCT_GML_f1 GF GFP $controls
* 该CSV中 city_id 是可读的“省 市”字符串；显式重建数值面板ID。
capture drop city_id
egen long city_id = group(Provname Cityname), label
tempfile master
save `master', replace

import delimited using "$gfpanel", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble
isid Provname Cityname Year
tempfile gfversions
save `gfversions', replace

import delimited using "$constructs", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble
isid Provname Cityname Year
keep Provname Cityname Year GF_noBond_eps0 GF_noBond_eps0001 ///
    GF_noBond_eps001 GF_noBond_eps01 ///
    GF_noInvest_eps0 GF_noInvest_eps0001 GF_noInvest_eps001 ///
    GF_noInvest_eps01
tempfile constructversions
save `constructversions', replace

import delimited using "$components", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble
isid Provname Cityname Year
keep Provname Cityname Year norm_GreenCredit norm_GreenBond ///
    norm_GreenInvest norm_Agrins
tempfile indicatorversions
save `indicatorversions', replace

use `master', clear
merge 1:1 Provname Cityname Year using `gfversions'
assert _merge != 1
drop if _merge == 2
drop _merge
merge 1:1 Provname Cityname Year using `constructversions'
assert _merge != 1
drop if _merge == 2
drop _merge
merge 1:1 Provname Cityname Year using `indicatorversions'
assert _merge != 1
drop if _merge == 2
drop _merge

assert abs(GF - GF_frozen) <= 1e-12
assert abs(GF - GF_eps001) <= 1e-12
xtset city_id Year

/*---------------------- 2. epsilon 事前敏感性 --------------------*/
tempname ph
postfile `ph' str32 diagnostic str24 exposure str16 term ///
    double coefficient se pvalue ci_low ci_high exposure_sd effect_per_sd ///
    N N_city within_r2 using "$out/GF与径向GML诊断_完整精度.dta", replace

foreach x in GF_frozen GF_eps0 GF_eps0001 GF_eps001 GF_eps01 ///
    GF_noBond_eps0 GF_noBond_eps0001 GF_noBond_eps001 ///
    GF_noBond_eps01 GF_noInvest_eps0 GF_noInvest_eps0001 ///
    GF_noInvest_eps001 GF_noInvest_eps01 {
    quietly summarize `x' if !missing(LCT_GML_f1, `x', GFP, ///
        GDP_growth, lnFDI, Solid_rate, lnWater, Ind3_ratio, ///
        Pop_growth, Waste_rate, fin)
    local xsd = r(sd)

    quietly xtreg LCT_GML_f1 `x' $controls i.Year, ///
        fe vce(cluster city_id)
    quietly test `x' = 0
    local p = r(p)
    local b = _b[`x']
    local s = _se[`x']
    quietly levelsof city_id if e(sample), local(citylist)
    local nc : word count `citylist'
    post `ph' ("epsilon_main") ("`x'") ("main") ///
        (`b') (`s') (`p') (`b' - invnormal(.975)*`s') ///
        (`b' + invnormal(.975)*`s') (`xsd') (`b'*`xsd') ///
        (e(N)) (`nc') (e(r2_w))

    quietly xtreg LCT_GML_f1 c.`x'##c.GFP $controls i.Year, ///
        fe vce(cluster city_id)
    quietly test c.`x'#c.GFP = 0
    local p = r(p)
    local b = _b[c.`x'#c.GFP]
    local s = _se[c.`x'#c.GFP]
    quietly levelsof city_id if e(sample), local(citylist)
    local nc : word count `citylist'
    post `ph' ("epsilon_moderation") ("`x'") ("interaction") ///
        (`b') (`s') (`p') (`b' - invnormal(.975)*`s') ///
        (`b' + invnormal(.975)*`s') (`xsd') (.) ///
        (e(N)) (`nc') (e(r2_w))
}

/*-------------------- 3. 各分项单独与联合诊断 ------------------*/
foreach x in norm_GreenCredit norm_GreenBond norm_GreenInvest norm_Agrins {
    quietly summarize `x' if !missing(LCT_GML_f1, `x', ///
        GDP_growth, lnFDI, Solid_rate, lnWater, Ind3_ratio, ///
        Pop_growth, Waste_rate, fin)
    local xsd = r(sd)
    quietly xtreg LCT_GML_f1 `x' $controls i.Year, ///
        fe vce(cluster city_id)
    quietly test `x' = 0
    local p = r(p)
    local b = _b[`x']
    local s = _se[`x']
    quietly levelsof city_id if e(sample), local(citylist)
    local nc : word count `citylist'
    post `ph' ("component_separate") ("`x'") ("main") ///
        (`b') (`s') (`p') (`b' - invnormal(.975)*`s') ///
        (`b' + invnormal(.975)*`s') (`xsd') (`b'*`xsd') ///
        (e(N)) (`nc') (e(r2_w))
}

global four_components "norm_GreenCredit norm_GreenBond norm_GreenInvest norm_Agrins"
quietly xtreg LCT_GML_f1 $four_components $controls i.Year, ///
    fe vce(cluster city_id)
foreach x of global four_components {
    quietly summarize `x' if e(sample)
    local xsd = r(sd)
    quietly test `x' = 0
    local p = r(p)
    local b = _b[`x']
    local s = _se[`x']
    quietly levelsof city_id if e(sample), local(citylist)
    local nc : word count `citylist'
    post `ph' ("components_joint") ("`x'") ("main") ///
        (`b') (`s') (`p') (`b' - invnormal(.975)*`s') ///
        (`b' + invnormal(.975)*`s') (`xsd') (`b'*`xsd') ///
        (e(N)) (`nc') (e(r2_w))
}

/*---------------------- 4. 极端值事前诊断 -----------------------*/
quietly summarize GF_frozen if !missing(LCT_GML_f1, GF_frozen, ///
    GDP_growth, lnFDI, Solid_rate, lnWater, Ind3_ratio, ///
    Pop_growth, Waste_rate, fin), detail
local p1 = r(p1)
local p99 = r(p99)
generate double GF_winsor1 = min(max(GF_frozen, `p1'), `p99')

quietly summarize GF_winsor1 if !missing(LCT_GML_f1, GF_winsor1, ///
    GDP_growth, lnFDI, Solid_rate, lnWater, Ind3_ratio, ///
    Pop_growth, Waste_rate, fin)
local xsd = r(sd)
quietly xtreg LCT_GML_f1 GF_winsor1 $controls i.Year, ///
    fe vce(cluster city_id)
quietly test GF_winsor1 = 0
local p = r(p)
local b = _b[GF_winsor1]
local s = _se[GF_winsor1]
quietly levelsof city_id if e(sample), local(citylist)
local nc : word count `citylist'
post `ph' ("outlier_winsor_1_99") ("GF_winsor1") ("main") ///
    (`b') (`s') (`p') (`b' - invnormal(.975)*`s') ///
    (`b' + invnormal(.975)*`s') (`xsd') (`b'*`xsd') ///
    (e(N)) (`nc') (e(r2_w))

quietly summarize GF_frozen if !missing(LCT_GML_f1, GF_frozen, ///
    GDP_growth, lnFDI, Solid_rate, lnWater, Ind3_ratio, ///
    Pop_growth, Waste_rate, fin)
local xsd = r(sd)
quietly xtreg LCT_GML_f1 GF_frozen $controls i.Year ///
    if GF_frozen <= `p99', fe vce(cluster city_id)
quietly test GF_frozen = 0
local p = r(p)
local b = _b[GF_frozen]
local s = _se[GF_frozen]
quietly levelsof city_id if e(sample), local(citylist)
local nc : word count `citylist'
post `ph' ("outlier_drop_top1pct") ("GF_frozen") ("main") ///
    (`b') (`s') (`p') (`b' - invnormal(.975)*`s') ///
    (`b' + invnormal(.975)*`s') (`xsd') (`b'*`xsd') ///
    (e(N)) (`nc') (e(r2_w))

postclose `ph'

use "$out/GF与径向GML诊断_完整精度.dta", clear
format coefficient se pvalue ci_low ci_high exposure_sd effect_per_sd ///
    within_r2 %12.4f
format N N_city %12.0f
export delimited using "$out/GF与径向GML诊断_四位小数.csv", ///
    replace datafmt

display as result "===== GF epsilon 与径向 GML 诊断完成 ====="
log close gfaudit
