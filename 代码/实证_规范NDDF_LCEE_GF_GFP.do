/*=============================================================================
  规范NDDF低碳经济效率（LCEE）与GF/GFP：全样本独立实证

  预计输入：
    /Users/feiyang/Desktop/数据低碳转型/LCEE_NDDF规范重测/结果/
    LCEE_NDDF规范重测_城市年.csv

  必需字段：Provname Cityname Year LCEE_UEI_cap1 LCEE_UEI_yfree

  固定设计：
    1. 使用Cleaned中冻结四指标GF、GFP及原论文八项控制；
    2. 对cap1和yfree分别报告静态LCEE同期主效应与调节效应；
    3. 三年CAGR必须先在规范NDDF的完整290城、2012—2023源面板中计算，
       再按基期城市—年份合并Cleaned；
    4. 对动态LCEE分别报告主效应、调节效应和GFP=0/P75/P90/P95边际效应；
    5. 共同样本对照使用cap1、yfree及两者CAGR均非缺失的同一城市—年份样本；
    6. 城市固定效应、年份固定效应、城市聚类稳健标准误；表格四位小数；
    7. 不按符号或显著性筛选规格、样本或结果。

  暂停条件：预计CSV不存在、键重复、非290城×12年、年份超出2012—2023、
  两项效率非正或缺失时，程序立即报错停止；不以旧LCEE静默替代。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

global project    "/Users/feiyang/Desktop/实证研究"
global cleaned    "$project/整合完成数据_Cleaned.xlsx"
global nddf_csv   "/Users/feiyang/Desktop/数据低碳转型/LCEE_NDDF规范重测/结果/LCEE_NDDF规范重测_城市年.csv"
global out        "$project/规范NDDF_LCEE_GF_GFP_独立实证结果"
global controls8  "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

capture mkdir "$out"
capture log close _all
log using "$out/实证_规范NDDF_LCEE_GF_GFP.log", replace text name(nddfreg)

display as result "===== 0. 输入文件验收 ====="
confirm file "$cleaned"
confirm file "$nddf_csv"
which xtreg
which esttab

/*-------------------- 1. 规范NDDF完整源面板 ------------------------*/
display as result "===== 1. 导入规范NDDF并在完整源面板构造三年CAGR ====="
import delimited using "$nddf_csv", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble bindquote(strict) maxquotedrows(unlimited)

foreach v in Provname Cityname Year LCEE_UEI_cap1 LCEE_UEI_yfree {
    confirm variable `v'
}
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

foreach v in LCEE_UEI_cap1 LCEE_UEI_yfree {
    confirm numeric variable `v'
    assert `v' > 0 & `v' < .
}

generate double LCT_UEI_cap1_CAGR3 = ///
    100*((F3.LCEE_UEI_cap1/LCEE_UEI_cap1)^(1/3)-1) ///
    if LCEE_UEI_cap1 > 0 & F3.LCEE_UEI_cap1 > 0
generate double LCT_UEI_yfree_CAGR3 = ///
    100*((F3.LCEE_UEI_yfree/LCEE_UEI_yfree)^(1/3)-1) ///
    if LCEE_UEI_yfree > 0 & F3.LCEE_UEI_yfree > 0

* 对数形式仅用于恒等核验，不作为第二套主结果。
generate double __cap1_logcheck = (100/3)* ///
    (ln(F3.LCEE_UEI_cap1)-ln(LCEE_UEI_cap1)) ///
    if LCEE_UEI_cap1 > 0 & F3.LCEE_UEI_cap1 > 0
generate double __yfree_logcheck = (100/3)* ///
    (ln(F3.LCEE_UEI_yfree)-ln(LCEE_UEI_yfree)) ///
    if LCEE_UEI_yfree > 0 & F3.LCEE_UEI_yfree > 0

assert missing(LCT_UEI_cap1_CAGR3) if Year > 2020
assert missing(LCT_UEI_yfree_CAGR3) if Year > 2020
assert abs(__cap1_logcheck-100*ln(1+LCT_UEI_cap1_CAGR3/100)) < 1e-9 ///
    if !missing(__cap1_logcheck, LCT_UEI_cap1_CAGR3)
assert abs(__yfree_logcheck-100*ln(1+LCT_UEI_yfree_CAGR3/100)) < 1e-9 ///
    if !missing(__yfree_logcheck, LCT_UEI_yfree_CAGR3)

quietly count if !missing(LCT_UEI_cap1_CAGR3)
scalar CAP1_CAGR_SOURCE_N = r(N)
assert CAP1_CAGR_SOURCE_N == 2610
quietly count if !missing(LCT_UEI_yfree_CAGR3)
scalar YFREE_CAGR_SOURCE_N = r(N)
assert YFREE_CAGR_SOURCE_N == 2610

drop __source_city __cap1_logcheck __yfree_logcheck
keep Provname Cityname Year LCEE_UEI_cap1 LCEE_UEI_yfree ///
    LCT_UEI_cap1_CAGR3 LCT_UEI_yfree_CAGR3
tempfile nddfdata
save `nddfdata', replace

/*-------------------- 2. 合并Cleaned并冻结面板 ----------------------*/
display as result "===== 2. 合并Cleaned冻结GF/GFP与原八项控制 ====="
import excel "$cleaned", sheet("Sheet1") firstrow clear
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
quietly count
assert r(N) == 3325

egen byte __citytag0 = tag(Provname Cityname)
quietly count if __citytag0
assert r(N) == 282
drop __citytag0

foreach v in GF GFP $controls8 {
    confirm numeric variable `v'
    assert !missing(`v')
}

merge 1:1 Provname Cityname Year using `nddfdata'
assert _merge != 1
drop if _merge == 2
assert _merge == 3
drop _merge

egen long city_id = group(Provname Cityname), label
isid city_id Year
xtset city_id Year
generate double GFxGFP = GF*GFP

label variable LCEE_UEI_cap1 "规范NDDF效率：cap1"
label variable LCEE_UEI_yfree "规范NDDF效率：yfree"
label variable LCT_UEI_cap1_CAGR3 "规范NDDF cap1三年复合年化增长率(%)"
label variable LCT_UEI_yfree_CAGR3 "规范NDDF yfree三年复合年化增长率(%)"
label variable GFxGFP "GF×GFP"

egen byte __common_missing = rowmiss(LCEE_UEI_cap1 LCEE_UEI_yfree ///
    LCT_UEI_cap1_CAGR3 LCT_UEI_yfree_CAGR3 GF GFP $controls8)
generate byte sample_common = (__common_missing==0)
drop __common_missing
label variable sample_common "cap1/yfree静态与三年CAGR共同样本"

order Provname Cityname Year city_id LCEE_UEI_cap1 LCEE_UEI_yfree ///
    LCT_UEI_cap1_CAGR3 LCT_UEI_yfree_CAGR3 sample_common GF GFP GFxGFP
sort city_id Year
compress
save "$out/规范NDDF_LCEE_GF_GFP_分析面板.dta", replace
export delimited using "$out/规范NDDF_LCEE_GF_GFP_分析面板.csv", replace

/*-------------------- 3. 回归程序 -----------------------------------*/
display as result "===== 3. 静态/动态、各自样本/共同样本回归 ====="
tempname resh margh qah
postfile `resh' str28 outcome str8 outcome_type str8 variant str8 sample_type ///
    str4 stage str16 specification str12 model str12 effect ///
    str3 city_fe str3 year_fe double b se t p ///
    ci_low ci_high N cities r2_within year_min year_max using ///
    "$out/规范NDDF_LCEE_GF_GFP_全部模型_完整精度.dta", replace
global RESH "`resh'"

postfile `margh' str28 outcome str8 outcome_type str8 variant str8 sample_type ///
    str4 stage str16 specification str8 support double GFP_value ///
    marginal_b se p ci_low ci_high N cities ///
    r2_within using "$out/规范NDDF_LCEE_GF_GFP_边际效应_完整精度.dta", replace
global MARGH "`margh'"

postfile `qah' str28 outcome str8 outcome_type str8 variant str8 sample_type ///
    double N cities year_min year_max mean sd min p1 p50 p99 max positive_share ///
    using "$out/规范NDDF_LCEE_指标审计.dta", replace
global QAH "`qah'"

capture program drop nddf_fit
program define nddf_fit
    args y otype variant sampletype sampleif domarg estmain estmod

    quietly xtreg `y' GF $controls8 i.Year if `sampleif', ///
        fe vce(cluster city_id)
    if `"`estmain'"' != "" {
        eststo `estmain'
        estadd local city_fe "Yes"
        estadd local year_fe "Yes"
    }
    local b  = _b[GF]
    local se = _se[GF]
    local t  = `b'/`se'
    local p  = 2*ttail(e(df_r), abs(`t'))
    local cv = invttail(e(df_r), .025)
    quietly summarize Year if e(sample), meanonly
    post $RESH ("`y'") ("`otype'") ("`variant'") ("`sampletype'") ///
        ("M3") ("M3_full8") ("main") ("GF") ("Yes") ("Yes") ///
        (`b') (`se') (`t') (`p') ///
        (`b'-`cv'*`se') (`b'+`cv'*`se') (e(N)) (e(N_g)) (e(r2_w)) ///
        (r(min)) (r(max))

    quietly xtreg `y' GF GFP GFxGFP $controls8 i.Year if `sampleif', ///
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
        local cv = invttail(e(df_r), .025)
        quietly summarize Year if e(sample), meanonly
        post $RESH ("`y'") ("`otype'") ("`variant'") ("`sampletype'") ///
            ("M3") ("M3_full8") ("moderation") ("`x'") ///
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
            quietly lincom GF+`z'*GFxGFP
            post $MARGH ("`y'") ("`otype'") ("`variant'") ("`sampletype'") ///
                ("M3") ("M3_full8") ("`s'") (`z') ///
                (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) ///
                (`modN') (`modcities') (`modr2')
        }
    }
end

capture program drop nddf_audit
program define nddf_audit
    args y otype variant sampletype sampleif
    quietly summarize `y' if `sampleif', detail
    local N = r(N)
    local mean = r(mean)
    local sd = r(sd)
    local min = r(min)
    local p1 = r(p1)
    local p50 = r(p50)
    local p99 = r(p99)
    local max = r(max)
    quietly egen byte __tag = tag(city_id) if `sampleif' & !missing(`y')
    quietly count if __tag
    local cities = r(N)
    drop __tag
    quietly summarize Year if `sampleif' & !missing(`y'), meanonly
    local ymin = r(min)
    local ymax = r(max)
    quietly count if `y'>0 & `sampleif' & !missing(`y')
    local pos = r(N)/`N'
    post $QAH ("`y'") ("`otype'") ("`variant'") ("`sampletype'") ///
        (`N') (`cities') (`ymin') (`ymax') (`mean') (`sd') (`min') ///
        (`p1') (`p50') (`p99') (`max') (`pos')
end

eststo clear
local outcomes "LCEE_UEI_cap1 LCEE_UEI_yfree LCT_UEI_cap1_CAGR3 LCT_UEI_yfree_CAGR3"
foreach y of local outcomes {
    local otype "static"
    local variant "cap1"
    local domarg "yes"
    if strpos("`y'", "yfree") local variant "yfree"
    if strpos("`y'", "CAGR3") {
        local otype "cagr3"
    }

    nddf_fit "`y'" "`otype'" "`variant'" "own" "!missing(`y')" ///
        "`domarg'" "" ""
    nddf_audit "`y'" "`otype'" "`variant'" "own" "!missing(`y')"

    nddf_fit "`y'" "`otype'" "`variant'" "common" "sample_common==1" ///
        "`domarg'" "" ""
    nddf_audit "`y'" "`otype'" "`variant'" "common" "sample_common==1"
}

* 保存四个各自样本模型用于正文四位小数RTF。
quietly xtreg LCEE_UEI_cap1 GF $controls8 i.Year, fe vce(cluster city_id)
eststo S_cap1_main
estadd local city_fe "Yes"
estadd local year_fe "Yes"
quietly xtreg LCEE_UEI_cap1 GF GFP GFxGFP $controls8 i.Year, fe vce(cluster city_id)
eststo S_cap1_mod
estadd local city_fe "Yes"
estadd local year_fe "Yes"
quietly xtreg LCEE_UEI_yfree GF $controls8 i.Year, fe vce(cluster city_id)
eststo S_yfree_main
estadd local city_fe "Yes"
estadd local year_fe "Yes"
quietly xtreg LCEE_UEI_yfree GF GFP GFxGFP $controls8 i.Year, fe vce(cluster city_id)
eststo S_yfree_mod
estadd local city_fe "Yes"
estadd local year_fe "Yes"
quietly xtreg LCT_UEI_cap1_CAGR3 GF $controls8 i.Year, fe vce(cluster city_id)
eststo D_cap1_main
estadd local city_fe "Yes"
estadd local year_fe "Yes"
quietly xtreg LCT_UEI_cap1_CAGR3 GF GFP GFxGFP $controls8 i.Year, fe vce(cluster city_id)
eststo D_cap1_mod
estadd local city_fe "Yes"
estadd local year_fe "Yes"
quietly xtreg LCT_UEI_yfree_CAGR3 GF $controls8 i.Year, fe vce(cluster city_id)
eststo D_yfree_main
estadd local city_fe "Yes"
estadd local year_fe "Yes"
quietly xtreg LCT_UEI_yfree_CAGR3 GF GFP GFxGFP $controls8 i.Year, fe vce(cluster city_id)
eststo D_yfree_mod
estadd local city_fe "Yes"
estadd local year_fe "Yes"

postclose `resh'
postclose `margh'
postclose `qah'
macro drop RESH MARGH QAH

/*-------------------- 4. 输出四位小数结果 ---------------------------*/
esttab S_cap1_main S_yfree_main D_cap1_main D_yfree_main using ///
    "$out/规范NDDF_LCEE_GF主效应.rtf", replace ///
    keep(GF) b(%9.4f) se(%9.4f) star(* .10 ** .05 *** .01) ///
    stats(N N_g r2_w city_fe year_fe, fmt(%9.0f %9.0f %9.4f %s %s) ///
        labels("观测值" "城市数" "R-squared(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("cap1静态" "yfree静态" "cap1三年CAGR" "yfree三年CAGR") ///
    title("规范NDDF LCEE：GF主效应（八项控制）") ///
    addnotes("括号内为城市层面聚类稳健标准误") compress nogaps

esttab S_cap1_mod S_yfree_mod D_cap1_mod D_yfree_mod using ///
    "$out/规范NDDF_LCEE_GF_GFP调节效应.rtf", replace ///
    keep(GF GFP GFxGFP) b(%9.4f) se(%9.4f) star(* .10 ** .05 *** .01) ///
    stats(N N_g r2_w city_fe year_fe, fmt(%9.0f %9.0f %9.4f %s %s) ///
        labels("观测值" "城市数" "R-squared(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("cap1静态" "yfree静态" "cap1三年CAGR" "yfree三年CAGR") ///
    title("规范NDDF LCEE：GF与GFP调节效应（八项控制）") ///
    addnotes("交互模型同时纳入GF、GFP与GF乘GFP" ///
             "括号内为城市层面聚类稳健标准误") compress nogaps

use "$out/规范NDDF_LCEE_GF_GFP_全部模型_完整精度.dta", clear
sort outcome sample_type model effect
save "$out/规范NDDF_LCEE_GF_GFP_全部模型_完整精度.dta", replace
preserve
foreach v in b se t p ci_low ci_high r2_within {
    tostring `v', generate(__`v') format(%12.4f) force
    drop `v'
    rename __`v' `v'
}
export delimited using "$out/规范NDDF_LCEE_GF_GFP_全部模型_四位小数.csv", replace
restore

use "$out/规范NDDF_LCEE_GF_GFP_边际效应_完整精度.dta", clear
sort outcome sample_type support
save "$out/规范NDDF_LCEE_GF_GFP_边际效应_完整精度.dta", replace
preserve
foreach v in GFP_value marginal_b se p ci_low ci_high r2_within {
    tostring `v', generate(__`v') format(%12.4f) force
    drop `v'
    rename __`v' `v'
}
export delimited using "$out/规范NDDF_LCEE_GF_GFP_边际效应_四位小数.csv", replace
restore

use "$out/规范NDDF_LCEE_指标审计.dta", clear
sort outcome sample_type
save "$out/规范NDDF_LCEE_指标审计.dta", replace
preserve
foreach v in mean sd min p1 p50 p99 max positive_share {
    tostring `v', generate(__`v') format(%12.4f) force
    drop `v'
    rename __`v' `v'
}
export delimited using "$out/规范NDDF_LCEE_指标审计_四位小数.csv", replace
restore

display as result _n "===== 运行验收摘要 ====="
display as result "cap1三年CAGR源表有效观测 = " %12.0f CAP1_CAGR_SOURCE_N
display as result "yfree三年CAGR源表有效观测 = " %12.0f YFREE_CAGR_SOURCE_N
display as result "输出目录：$out"
display as result "NORM_NDDF_LCEE_STATA_RUN_COMPLETED"
log close nddfreg
