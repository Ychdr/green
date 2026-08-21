/*=============================================================================
  三年年化碳生产率增长与GF/GFP：独立、可复现Stata程序

  被解释变量：
      LCT_CP3 = 100/3 * {ln[(RGDP/CO2)_(t+3)] - ln[(RGDP/CO2)_t]}

  时间口径：
    - 原始数据严格限定为2012—2023年；
    - 指标记录在基期t，用GF_t、GFP_t解释t至t+3的经济低碳转型；
    - 因为需要t+3，理论上的有效基期为2012—2020年，不填补2021—2023年。

  回归口径：
    M1：城市FE + 年份FE；
    M2：M1 + 原论文四项阶段控制变量；
    M3：M1 + 原论文八项控制变量（正文主结果，保持原论文可比性）；
    M3S：M3剔除GDP_growth（补充敏感性，避免结果依赖该控制项）。

  所有标准误均在城市层面聚类。GF为Cleaned中的冻结四指标版本（含
  GreenInvest）；本程序不调整GF构造，不按符号或显著性筛选样本/规格。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

global project   "/Users/feiyang/Desktop/实证研究"
global cleaned   "$project/整合完成数据_Cleaned.xlsx"
global cp_source "$project/LCT多口径重构与回归结果/多口径LCT_完整282城面板.csv"
global out       "$project/三年年化碳生产率增长_独立实证结果"

global controls_m2     "GDP_growth lnFDI Ind3_ratio fin"
global controls_full8  "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"
global controls_nogdp7 "lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

capture mkdir "$out"
capture log close _all
log using "$out/实证_三年年化碳生产率增长_GF_GFP.log", replace text name(cp3)

display as result "===== 0. 输入文件与运行环境 ====="
confirm file "$cleaned"
confirm file "$cp_source"
which xtreg
which esttab

/*-------------------- 1. 在完整源面板构造LCT_CP3 --------------------*/
display as result "===== 1. 在2012—2023完整源面板构造三年年化碳生产率增长 ====="
import delimited using "$cp_source", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble bindquote(strict) maxquotedrows(unlimited)

keep Provname Cityname Year GDP_real_main CO2 CP_main
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
quietly count
assert r(N) == 3384

egen long __source_city = group(Provname Cityname)
xtset __source_city Year
by __source_city: assert _N == 12

foreach v in GDP_real_main CO2 CP_main {
    confirm numeric variable `v'
    assert `v' > 0 if !missing(`v')
}

* 核验源文件中的碳生产率恒等于实际GDP/CO2。
generate double __cp_relerr = abs(CP_main - GDP_real_main/CO2) / ///
    max(abs(CP_main), 1e-15) if !missing(CP_main, GDP_real_main, CO2)
quietly summarize __cp_relerr, meanonly
scalar CP_IDENTITY_MAX_RELERR = r(max)
assert CP_IDENTITY_MAX_RELERR < 1e-12
drop __cp_relerr

rename GDP_real_main RGDP
rename CP_main CP

* 必须先在完整12年源面板上计算，再按基期键合并Cleaned。
generate double LCT_CP3 = (100/3) * (ln(F3.CP)-ln(CP)) ///
    if CP > 0 & F3.CP > 0
label variable LCT_CP3 "三年年化碳生产率增长(%)"

assert missing(LCT_CP3) if Year > 2020
assert Year <= 2020 if !missing(LCT_CP3)
quietly count if !missing(LCT_CP3)
scalar CP3_SOURCE_VALID_N = r(N)
quietly egen byte __source_tag = tag(__source_city) if !missing(LCT_CP3)
quietly count if __source_tag
scalar CP3_SOURCE_VALID_CITIES = r(N)
drop __source_tag __source_city

keep Provname Cityname Year RGDP CO2 CP LCT_CP3
tempfile cp3_source
save `cp3_source', replace

/*-------------------- 2. 合并Cleaned并冻结分析面板 ------------------*/
display as result "===== 2. 合并Cleaned并核验城市—年份键 ====="
import excel "$cleaned", sheet("Sheet1") firstrow clear
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
quietly count
assert r(N) == 3325

egen byte __citytag0 = tag(Provname Cityname)
quietly count if __citytag0
assert r(N) == 282
drop __citytag0

foreach v in GF GFP $controls_full8 {
    confirm numeric variable `v'
    assert !missing(`v')
}

merge 1:1 Provname Cityname Year using `cp3_source'
assert _merge != 1
drop if _merge == 2
assert _merge == 3
drop _merge

egen long city_id = group(Provname Cityname), label
isid city_id Year
xtset city_id Year

generate double GFxGFP = GF * GFP
label variable GFxGFP "GF×GFP"

quietly count if !missing(LCT_CP3)
scalar CP3_ANALYSIS_AVAILABLE_N = r(N)
quietly egen byte __cp3tag = tag(city_id) if !missing(LCT_CP3)
quietly count if __cp3tag
scalar CP3_ANALYSIS_AVAILABLE_CITIES = r(N)
drop __cp3tag

quietly summarize LCT_CP3, detail
scalar CP3_MEAN = r(mean)
scalar CP3_SD   = r(sd)
scalar CP3_MIN  = r(min)
scalar CP3_P50  = r(p50)
scalar CP3_MAX  = r(max)
quietly count if LCT_CP3 > 0 & !missing(LCT_CP3)
scalar CP3_POSITIVE_SHARE = r(N) / CP3_ANALYSIS_AVAILABLE_N

order Provname Cityname Year city_id LCT_CP3 CP RGDP CO2 GF GFP GFxGFP
sort city_id Year
compress
save "$out/三年年化碳生产率增长_分析面板.dta", replace
export delimited using "$out/三年年化碳生产率增长_分析面板.csv", replace

/*-------------------- 3. M1/M2/M3与M3S回归 --------------------------*/
display as result "===== 3. 城市FE、年份FE和城市聚类标准误回归 ====="
tempname resh margh
postfile `resh' str4 stage str30 specification str12 model str12 effect ///
    str3 city_fe str3 year_fe double b se t p ci_low ci_high N cities ///
    r2_within year_min year_max using ///
    "$out/三年年化碳生产率增长_全部模型_完整精度.dta", replace
global RESH "`resh'"

postfile `margh' str4 stage str30 specification str8 support double GFP_value ///
    marginal_b se p ci_low ci_high N cities r2_within using ///
    "$out/三年年化碳生产率增长_边际效应_完整精度.dta", replace
global MARGH "`margh'"

capture program drop cp3_fit
program define cp3_fit
    args stage specification controls estmain estmod domarg

    quietly xtreg LCT_CP3 GF `controls' i.Year, fe vce(cluster city_id)
    if `"`estmain'"' != "" {
        eststo `estmain'
        estadd local city_fe "Yes"
        estadd local year_fe "Yes"
    }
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

    quietly xtreg LCT_CP3 GF GFP GFxGFP `controls' i.Year, ///
        fe vce(cluster city_id)
    if `"`estmod'"' != "" {
        eststo `estmod'
        estadd local city_fe "Yes"
        estadd local year_fe "Yes"
    }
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

    if "`domarg'" == "yes" {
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
    }
end

eststo clear
cp3_fit "M1"  "M1_no_controls"          ""                  "M1_main"  "M1_mod"  "no"
cp3_fit "M2"  "M2_partial4"             "$controls_m2"      "M2_main"  "M2_mod"  "no"
cp3_fit "M3"  "M3_full8_main"           "$controls_full8"   "M3_main"  "M3_mod"  "yes"
cp3_fit "M3S" "M3_noGDP7_sensitivity"  "$controls_nogdp7"  "M3S_main" "M3S_mod" "yes"

postclose `resh'
postclose `margh'
macro drop RESH MARGH

/*-------------------- 4. 四位小数表与边际效应图 ---------------------*/
esttab M1_main M2_main M3_main M3S_main using ///
    "$out/三年年化碳生产率增长_GF主效应.rtf", replace ///
    keep(GF) b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N N_g r2_w city_fe year_fe, fmt(%9.0f %9.0f %9.4f %s %s) ///
        labels("观测值" "城市数" "R-squared(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("M1" "M2" "M3八项控制" "M3S不含GDP增长") ///
    title("GF与三年年化碳生产率增长：主效应") ///
    addnotes("被解释变量为100/3乘以三年碳生产率对数变化" ///
             "M3八项控制为正文主结果；M3S为不含GDP_growth的敏感性" ///
             "括号内为城市层面聚类稳健标准误") compress nogaps

esttab M1_mod M2_mod M3_mod M3S_mod using ///
    "$out/三年年化碳生产率增长_GF_GFP调节效应.rtf", replace ///
    keep(GF GFP GFxGFP) b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N N_g r2_w city_fe year_fe, fmt(%9.0f %9.0f %9.4f %s %s) ///
        labels("观测值" "城市数" "R-squared(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("M1" "M2" "M3八项控制" "M3S不含GDP增长") ///
    title("GF、GFP与三年年化碳生产率增长：调节效应") ///
    addnotes("交互模型同时纳入GF、GFP和GF乘GFP" ///
             "M3八项控制为正文主结果；M3S为不含GDP_growth的敏感性" ///
             "括号内为城市层面聚类稳健标准误") compress nogaps

use "$out/三年年化碳生产率增长_全部模型_完整精度.dta", clear
sort stage model effect
save "$out/三年年化碳生产率增长_全部模型_完整精度.dta", replace
preserve
foreach v in b se t p ci_low ci_high r2_within {
    tostring `v', generate(__`v') format(%12.4f) force
    drop `v'
    rename __`v' `v'
}
export delimited using "$out/三年年化碳生产率增长_全部模型_四位小数.csv", replace
restore

use "$out/三年年化碳生产率增长_边际效应_完整精度.dta", clear
sort stage support
save "$out/三年年化碳生产率增长_边际效应_完整精度.dta", replace
preserve
foreach v in GFP_value marginal_b se p ci_low ci_high r2_within {
    tostring `v', generate(__`v') format(%12.4f) force
    drop `v'
    rename __`v' `v'
}
export delimited using "$out/三年年化碳生产率增长_边际效应_四位小数.csv", replace
restore

* 主文M3调节模型在实际支持范围0—P95内的GF边际效应曲线。
* 重新载入分析面板并重估，避免结果表数据集与e(sample)错位。
use "$out/三年年化碳生产率增长_分析面板.dta", clear
xtset city_id Year
quietly xtreg LCT_CP3 GF GFP GFxGFP $controls_full8 i.Year, ///
    fe vce(cluster city_id)
quietly summarize GFP if e(sample), detail
local p95 = r(p95)
assert `p95' < .
tempname curveh
postfile `curveh' double GFP_value marginal_b ci_low ci_high using ///
    "$out/三年年化碳生产率增长_M3边际曲线.dta", replace
forvalues j = 0/100 {
    local z = `p95'*`j'/100
    quietly lincom GF + `z'*GFxGFP
    post `curveh' (`z') (r(estimate)) (r(lb)) (r(ub))
}
postclose `curveh'
preserve
use "$out/三年年化碳生产率增长_M3边际曲线.dta", clear
export delimited using "$out/三年年化碳生产率增长_M3边际曲线.csv", replace
twoway ///
    (rarea ci_low ci_high GFP_value, color(navy%35) lcolor(navy%45)) ///
    (line marginal_b GFP_value, lcolor(navy) lwidth(medthick)), ///
    yline(0, lcolor(gs8) lpattern(dash)) ///
    xtitle("GFP（0至M3估计样本P95）") ///
    ytitle("GF对三年年化碳生产率增长的边际效应") ///
    title("GF边际效应及95%置信区间") ///
    legend(off) graphregion(color(white))
graph export "$out/三年年化碳生产率增长_M3边际效应.png", replace width(2200)
graph export "$out/三年年化碳生产率增长_M3边际效应.pdf", replace
restore

/*-------------------- 5. 指标审计与验收标记 -------------------------*/
clear
set obs 1
generate str32 indicator = "LCT_CP3"
generate str72 formula = "100/3*[ln((RGDP/CO2)_(t+3))-ln((RGDP/CO2)_t)]"
generate str20 source_period = "2012-2023"
generate str20 base_period = "2012-2020"
generate double source_valid_N = CP3_SOURCE_VALID_N
generate double source_valid_cities = CP3_SOURCE_VALID_CITIES
generate double merged_valid_N = CP3_ANALYSIS_AVAILABLE_N
generate double merged_valid_cities = CP3_ANALYSIS_AVAILABLE_CITIES
generate double mean = CP3_MEAN
generate double sd = CP3_SD
generate double min = CP3_MIN
generate double p50 = CP3_P50
generate double max = CP3_MAX
generate double positive_share = CP3_POSITIVE_SHARE
generate double cp_identity_max_relerr = CP_IDENTITY_MAX_RELERR
save "$out/三年年化碳生产率增长_指标审计.dta", replace
preserve
foreach v in mean sd min p50 max positive_share cp_identity_max_relerr {
    tostring `v', generate(__`v') format(%12.4f) force
    drop `v'
    rename __`v' `v'
}
export delimited using "$out/三年年化碳生产率增长_指标审计_四位小数.csv", replace
restore

display as result _n "===== 运行验收摘要 ====="
display as result "源面板有效LCT_CP3观测 = " %12.0f CP3_SOURCE_VALID_N
display as result "合并后有效LCT_CP3观测 = " %12.0f CP3_ANALYSIS_AVAILABLE_N
display as result "合并后覆盖城市 = " %12.0f CP3_ANALYSIS_AVAILABLE_CITIES
display as result "碳生产率恒等式最大相对误差 = " %12.4e CP_IDENTITY_MAX_RELERR
display as result "输出目录：$out"
display as result "CP3_STATA_RUN_COMPLETED"

log close cp3
