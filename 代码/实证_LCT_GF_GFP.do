/*=============================================================================
  绿色金融综合指数（GF）对城市经济低碳转型（LCT）的主效应、
  GFP调节效应及敏感性检验

  数据口径：直接读取“整合完成数据_Cleaned.xlsx”，不再外部合并任何
            LCT、GF、GFP或控制变量文件。
  LCT口径：290城填补样本测度后合并至Cleaned；2012年按用户设定取1。
  实际回归面板：以Cleaned现有城市—年份为准（当前3325条、282城）。
  基准模型：城市固定效应 + 年份固定效应；城市层面聚类稳健标准误。

  本文件不包含中介效应；中介检验见“实证_LCT_中介效应.do”。
  本文件不根据显著性筛选样本、变量或模型。
  运行环境：Stata/MP 18。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

global project  "/Users/feiyang/Desktop/实证研究"
global code     "$project/代码"
global data     "$project/整合完成数据_Cleaned.xlsx"
global out      "$project/LCT_GF_GFP结果"

capture mkdir "$out"
capture log close _all
log using "$out/实证_LCT_GF_GFP_主回归.log", replace text name(mainlog)

global partial_controls "GDP_growth lnFDI Ind3_ratio fin"
global full_controls    "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

display as result "===== 1. 直接导入并核验Cleaned数据 ====="
confirm file "$data"
import excel "$data", sheet("Sheet1") firstrow clear

isid Provname Cityname Year
assert inrange(Year, 2012, 2023)

foreach v in LCT LCEE GF GFP $full_controls {
    confirm numeric variable `v'
    assert !missing(`v')
}
assert LCT > 0
assert inrange(GFP, 0, 1)

quietly count
scalar SOURCE_N = r(N)
egen byte __citytag = tag(Provname Cityname)
quietly count if __citytag
scalar SOURCE_CITIES = r(N)
drop __citytag

quietly count if Year == 2012
scalar N_2012 = r(N)
quietly count if Year == 2012 & LCT == 1
scalar N_2012_LCT_ONE = r(N)
assert LCT == 1 if Year == 2012

quietly count if GFP == 0
scalar N_GFP_ZERO = r(N)
scalar GFP_ZERO_SHARE = N_GFP_ZERO / SOURCE_N

display as text "Cleaned观测数 = " SOURCE_N
display as text "Cleaned城市数 = " SOURCE_CITIES
display as text "2012年观测数 = " N_2012
display as text "2012年LCT等于1的观测数 = " N_2012_LCT_ONE
display as text "GFP零值比例 = " %9.4f GFP_ZERO_SHARE
display as text "说明：290城是LCT测度来源样本；Cleaned共同面板当前为282城。"

egen long city_id = group(Provname Cityname), label
xtset city_id Year

generate byte GFP_positive = (GFP > 0)
generate double L1_GF = L.GF
generate double L1_GFP = L.GFP
generate double L1_GFxGFP = L1_GF * L1_GFP
generate byte non_municipality = !inlist(Provname, "北京", "天津", "上海", "重庆")

egen byte __miss_full = rowmiss(LCT GF GFP $full_controls)
generate byte sample_full = (__miss_full == 0)
drop __miss_full
quietly count if sample_full
assert r(N) == SOURCE_N

label variable LCT "城市经济低碳转型指数"
label variable GF  "绿色金融综合指数"
label variable GFP "绿色金融政策关注度"

order Provname Cityname Year city_id LCT LCEE GF GFP
sort city_id Year
save "$out/实证面板_LCT_GF_GFP.dta", replace
export delimited using "$out/实证面板_LCT_GF_GFP.csv", replace

preserve
    clear
    set obs 6
    generate str40 check = ""
    generate double value = .
    replace check = "Cleaned_rows" in 1
    replace value = SOURCE_N in 1
    replace check = "Cleaned_cities" in 2
    replace value = SOURCE_CITIES in 2
    replace check = "LCT_2012_rows" in 3
    replace value = N_2012 in 3
    replace check = "LCT_2012_equal_one" in 4
    replace value = N_2012_LCT_ONE in 4
    replace check = "GFP_zero_rows" in 5
    replace value = N_GFP_ZERO in 5
    replace check = "GFP_zero_share" in 6
    replace value = GFP_ZERO_SHARE in 6
    format value %12.4f
    export delimited using "$out/数据与样本核验.csv", replace datafmt
restore

/*-------------------------- 回归结果收集程序 ----------------------------*/
capture program drop run_fe
program define run_fe
    args section outcome rhs model term1 term2 term3 sample filter
    if `"`filter'"' == "" local filter "1"
    quietly xtreg `outcome' `rhs' i.Year if `filter', fe vce(cluster city_id)
    local N = e(N)
    local cities = e(N_g)
    local r2w = e(r2_w)
    local dfr = e(df_r)
    foreach term in `term1' `term2' `term3' {
        capture local b = _b[`term']
        if _rc {
            display as error "模型 `model' 缺少待提取项 `term'"
            exit 459
        }
        local se = _se[`term']
        local p = 2 * ttail(`dfr', abs(`b' / `se'))
        local crit = invttail(`dfr', 0.025)
        local lb = `b' - `crit' * `se'
        local ub = `b' + `crit' * `se'
        post $POST_HANDLE (`"`section'"') (`"`outcome'"') (`"`model'"') (`"`term'"') ///
            (`b') (`se') (`p') (`lb') (`ub') (`N') (`cities') (`r2w') ///
            ("Yes") ("Yes") (`"`sample'"')
    }
end

tempname posth
postfile `posth' str24 section str24 outcome str36 model str36 term ///
    double coefficient std_error p_value ci_low ci_high N cities r2_within ///
    str4 city_fe str4 year_fe str24 sample ///
    using "$out/回归结果_全部.dta", replace
global POST_HANDLE "`posth'"

display as result "===== 2. GF主效应：无控制、部分控制、全控制 ====="
run_fe "main_effect" "LCT" "GF" "M1_no_controls" "GF" "" "" "Cleaned" "1"
run_fe "main_effect" "LCT" "GF $partial_controls" "M2_partial" "GF" "" "" "Cleaned" "1"
run_fe "main_effect" "LCT" "GF $full_controls" "M3_full_headline" "GF" "" "" "Cleaned" "1"

display as result "===== 3. GFP调节效应 ====="
run_fe "moderation" "LCT" "c.GF##c.GFP" "MOD1_no_controls" ///
    "GF" "GFP" "c.GF#c.GFP" "Cleaned" "1"
run_fe "moderation" "LCT" "c.GF##c.GFP $partial_controls" "MOD2_partial" ///
    "GF" "GFP" "c.GF#c.GFP" "Cleaned" "1"
run_fe "moderation" "LCT" "c.GF##c.GFP $full_controls" "MOD3_full_headline" ///
    "GF" "GFP" "c.GF#c.GFP" "Cleaned" "1"
run_fe "gfp_direct" "LCT" "GFP $full_controls" "GFP_direct_full" ///
    "GFP" "" "" "Cleaned" "1"

display as result "===== 4. 时滞与剔除直辖市敏感性 ====="
run_fe "lagged" "LCT" "L1_GF L1_GFP L1_GFxGFP $full_controls" "Lag1_full" ///
    "L1_GF" "L1_GFP" "L1_GFxGFP" "Cleaned" "1"
run_fe "exclude_municipalities" "LCT" "GF $full_controls" "NoMunicipality_GF" ///
    "GF" "" "" "Cleaned_no_municipality" "non_municipality == 1"
run_fe "exclude_municipalities" "LCT" "c.GF##c.GFP $full_controls" "NoMunicipality_MOD" ///
    "GF" "GFP" "c.GF#c.GFP" "Cleaned_no_municipality" "non_municipality == 1"

postclose `posth'
macro drop POST_HANDLE

use "$out/回归结果_全部.dta", clear
format coefficient std_error p_value ci_low ci_high r2_within %12.4f
format N cities %12.0f
sort section outcome model term
save "$out/回归结果_全部.dta", replace
export delimited using "$out/回归结果_全部.csv", replace datafmt

display as result "===== 5. 主回归RTF与调节边际效应 ====="
use "$out/实证面板_LCT_GF_GFP.dta", clear
xtset city_id Year

eststo clear
quietly xtreg LCT GF i.Year, fe vce(cluster city_id)
eststo GF_M1
quietly xtreg LCT GF $partial_controls i.Year, fe vce(cluster city_id)
eststo GF_M2
quietly xtreg LCT GF $full_controls i.Year, fe vce(cluster city_id)
eststo GF_M3
quietly xtreg LCT c.GF##c.GFP i.Year, fe vce(cluster city_id)
eststo MOD_M1
quietly xtreg LCT c.GF##c.GFP $partial_controls i.Year, fe vce(cluster city_id)
eststo MOD_M2
quietly xtreg LCT c.GF##c.GFP $full_controls i.Year, fe vce(cluster city_id)
eststo MOD_M3
esttab GF_M1 GF_M2 GF_M3 MOD_M1 MOD_M2 MOD_M3 using "$out/回归表_主结果.rtf", replace ///
    b(4) se(4) star(* 0.10 ** 0.05 *** 0.01) compress nogaps ///
    stats(N N_g r2_w, fmt(0 0 4) labels("Observations" "Cities" "Within R2")) ///
    mtitles("GF-M1" "GF-M2" "GF-M3" "MOD-M1" "MOD-M2" "MOD-M3")

quietly xtreg LCT c.GF##c.GFP $full_controls i.Year, fe vce(cluster city_id)
quietly summarize GFP if e(sample), detail
local gfp_p75 = r(p75)
local gfp_p90 = r(p90)
local gfp_p95 = r(p95)
margins, dydx(GF) at(GFP=(0 `gfp_p75' `gfp_p90' `gfp_p95')) ///
    saving("$out/边际效应.dta", replace)
marginsplot, recast(line) recastci(rarea) yline(0, lpattern(dash) lcolor(gs8)) ///
    title("Marginal effect of GF across observed GFP support") ///
    xtitle("GFP") ytitle("dLCT/dGF") legend(off) name(marginplot, replace)
graph export "$out/边际效应_GF_GFP.png", replace width(2400)
preserve
    use "$out/边际效应.dta", clear
    rename _at2 GFP_value
    rename _margin marginal_effect
    rename _se_margin std_error
    rename _statistic z_value
    rename _pvalue p_value
    rename _ci_lb ci_low
    rename _ci_ub ci_high
    keep GFP_value marginal_effect std_error z_value p_value ci_low ci_high
    format GFP_value marginal_effect std_error z_value p_value ci_low ci_high %12.4f
    export delimited using "$out/边际效应.csv", replace datafmt
restore

display as result "===== 6. 描述性统计 ====="
use "$out/实证面板_LCT_GF_GFP.dta", clear
tempname dh
postfile `dh' str28 variable double N mean sd min max zero_share using "$out/描述性统计.dta", replace
foreach v in LCT LCEE GF GFP $full_controls {
    quietly summarize `v'
    local n = r(N)
    local mean = r(mean)
    local sd = r(sd)
    local min = r(min)
    local max = r(max)
    quietly count if `v' == 0 & !missing(`v')
    local z = cond(`n' > 0, r(N) / `n', .)
    post `dh' ("`v'") (`n') (`mean') (`sd') (`min') (`max') (`z')
}
postclose `dh'
use "$out/描述性统计.dta", clear
format N %12.0f
format mean sd min max zero_share %12.4f
export delimited using "$out/描述性统计.csv", replace datafmt

display as result "===== 所有LCT主回归与调节效应任务完成 ====="
log close mainlog
exit, clear
