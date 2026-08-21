/*=============================================================================
  SBM-GML测度的经济低碳转型（LCT）与GF/GFP实证

  目的：
    1. 将290城SBM-GML测度结果按 Provname Cityname Year 一对一合并至
       “整合完成数据_Cleaned.xlsx”；
    2. 使用真实的2013—2023年SBM-GML指数估计GF主效应与GF×GFP调节效应；
    3. 使用城市固定效应、年份固定效应与城市层面聚类稳健标准误；
    4. 所有回归结果完整报告，不按显著性筛选。

  重要口径：
    - LCT_SBM_GML_actual在2012年缺失；2013年表示2012→2013的动态变化。
    - 2012年人为展示值1不进入任何主回归、边际效应或描述性统计。
    - GF仍为冻结四指标综合指数，GFP仍为窄口径政策关注度指标。
    - 旧数据、旧代码和旧结果均不覆盖。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

global project  "/Users/feiyang/Desktop/实证研究"
global code     "$project/代码"
global cleaned  "$project/整合完成数据_Cleaned.xlsx"
global sbm      "/Users/feiyang/Desktop/数据低碳转型/LCT_SBM_GML结果/LCT_SBM_GML_稳健口径_290.csv"
global sbm273   "/Users/feiyang/Desktop/数据低碳转型/LCT_SBM_GML结果/LCT_SBM_GML_主口径_273.csv"
global gfsource "/Users/feiyang/Desktop/数据绿色金融/绿色金融市场指数.xlsx"
global gfpsrc   "/Users/feiyang/Desktop/数据绿色金融/绿色金融政策词频/GFP_TFIDF_拆分指数结果.csv"
global out      "$project/SBM_GML_LCT_GF_GFP结果"

capture mkdir "$out"
capture log close _all
log using "$out/实证_SBM_GML_LCT_GF_GFP.log", replace text name(mainlog)

global partial_controls "GDP_growth lnFDI Ind3_ratio fin"
global full_controls    "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

/*---------------------- 1. 核验SBM-GML测度文件 ------------------------*/
display as result "===== 1. 核验290城SBM-GML测度结果 ====="
confirm file "$sbm"
import delimited using "$sbm", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble

isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
confirm numeric variable LCT_SBM_GML
confirm numeric variable LCT_SBM_GML_actual

quietly count
scalar SBM_SOURCE_N = r(N)
assert SBM_SOURCE_N == 3480
egen byte __citytag = tag(Provname Cityname)
quietly count if __citytag
scalar SBM_SOURCE_CITIES = r(N)
assert SBM_SOURCE_CITIES == 290
drop __citytag

assert LCT_SBM_GML == 1 if Year == 2012
assert missing(LCT_SBM_GML_actual) if Year == 2012
assert !missing(LCT_SBM_GML_actual) if Year >= 2013
assert LCT_SBM_GML_actual > 0 if Year >= 2013
assert abs(LCT_SBM_GML - LCT_SBM_GML_actual) < 1e-12 if Year >= 2013

keep Provname Cityname Year LCT_SBM_GML LCT_SBM_GML_actual
tempfile sbm290
save `sbm290', replace

display as result "===== 1b. 核验273城严格样本SBM-GML测度结果 ====="
confirm file "$sbm273"
import delimited using "$sbm273", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
confirm numeric variable LCT_SBM_GML
confirm numeric variable LCT_SBM_GML_actual
quietly count
scalar SBM273_SOURCE_N = r(N)
assert SBM273_SOURCE_N == 3276
egen byte __citytag = tag(Provname Cityname)
quietly count if __citytag
scalar SBM273_SOURCE_CITIES = r(N)
assert SBM273_SOURCE_CITIES == 273
drop __citytag
assert LCT_SBM_GML == 1 if Year == 2012
assert missing(LCT_SBM_GML_actual) if Year == 2012
assert !missing(LCT_SBM_GML_actual) if Year >= 2013
assert LCT_SBM_GML_actual > 0 if Year >= 2013
keep Provname Cityname Year LCT_SBM_GML_actual
rename LCT_SBM_GML_actual LCT_SBM_273_actual
tempfile sbm273
save `sbm273', replace

/*---------------------- 2. 冻结GF、GFP来源核验 ------------------------*/
display as result "===== 2. 准备冻结GF/GFP来源文件 ====="
confirm file "$gfsource"
import excel "$gfsource", sheet("综合指数") firstrow clear
rename 绿色金融指数 GF_source
isid Provname Cityname Year
keep Provname Cityname Year GF_source
tempfile gf_frozen
save `gf_frozen', replace

confirm file "$gfpsrc"
import delimited using "$gfpsrc", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble
isid Provname Cityname Year
keep Provname Cityname Year GFP_finance
tempfile gfp_frozen
save `gfp_frozen', replace

/*---------------------- 3. 导入Cleaned并逐项合并 ----------------------*/
display as result "===== 3. 导入Cleaned并进行一对一合并 ====="
confirm file "$cleaned"
import excel "$cleaned", sheet("Sheet1") firstrow clear
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)

quietly count
scalar CLEANED_N = r(N)
assert CLEANED_N == 3325
egen byte __citytag = tag(Provname Cityname)
quietly count if __citytag
scalar CLEANED_CITIES = r(N)
assert CLEANED_CITIES == 282
drop __citytag

foreach v in LCT LCEE GF GFP $full_controls {
    confirm numeric variable `v'
    assert !missing(`v')
}
assert LCT > 0
assert LCT == 1 if Year == 2012
assert inrange(GFP, 0, 1)

merge 1:1 Provname Cityname Year using `gf_frozen', keepusing(GF_source)
quietly count if _merge == 1
scalar GF_MASTER_UNMATCHED = r(N)
assert GF_MASTER_UNMATCHED == 0
keep if _merge == 3
drop _merge
generate double GF_absdiff = abs(GF - GF_source)
quietly summarize GF_absdiff, meanonly
scalar GF_MAX_ABSDIFF = r(max)
assert GF_MAX_ABSDIFF < 1e-12
drop GF_source GF_absdiff

merge 1:1 Provname Cityname Year using `gfp_frozen', keepusing(GFP_finance)
quietly count if _merge == 1
scalar GFP_MASTER_UNMATCHED = r(N)
assert GFP_MASTER_UNMATCHED == 0
keep if _merge == 3
drop _merge
generate double GFP_absdiff = abs(GFP - GFP_finance)
quietly summarize GFP_absdiff, meanonly
scalar GFP_MAX_ABSDIFF = r(max)
assert GFP_MAX_ABSDIFF < 1e-12
drop GFP_finance GFP_absdiff

merge 1:1 Provname Cityname Year using `sbm290', ///
    keepusing(LCT_SBM_GML LCT_SBM_GML_actual)
quietly count if _merge == 1
scalar SBM_MASTER_UNMATCHED = r(N)
quietly count if _merge == 2
scalar SBM_USING_ONLY = r(N)
display as text "Cleaned中未匹配SBM-GML的观测数 = " SBM_MASTER_UNMATCHED
display as text "290城测度中不在Cleaned的观测数 = " SBM_USING_ONLY
assert SBM_MASTER_UNMATCHED == 0
keep if _merge == 3
drop _merge

generate double LCT_SBM = LCT_SBM_GML_actual

merge 1:1 Provname Cityname Year using `sbm273', ///
    keep(master match) keepusing(LCT_SBM_273_actual)
quietly count if _merge == 1
scalar SBM273_MASTER_ONLY = r(N)
quietly count if _merge == 3
scalar SBM273_MATCHED = r(N)
drop _merge
generate double LCT_SBM_273 = LCT_SBM_273_actual

label variable LCT_SBM "SBM-GML经济低碳转型指数"
label variable LCT_SBM_273 "SBM-GML经济低碳转型指数（273城严格样本）"
label variable GF      "绿色金融综合指数"
label variable GFP     "绿色金融政策关注度"

quietly count if Year >= 2013
scalar REAL_N = r(N)
assert REAL_N == 3055
assert !missing(LCT_SBM) if Year >= 2013
assert missing(LCT_SBM) if Year == 2012
assert LCT_SBM > 0 if Year >= 2013
assert missing(LCT_SBM_273) if Year == 2012
assert LCT_SBM_273 > 0 if Year >= 2013 & !missing(LCT_SBM_273)
egen byte __realcitytag = tag(Provname Cityname) if Year >= 2013
quietly count if __realcitytag
scalar REAL_CITIES = r(N)
assert REAL_CITIES == 282
drop __realcitytag

display as text "SBM测度源：" SBM_SOURCE_N "条、" SBM_SOURCE_CITIES "城"
display as text "273城严格测度源：" SBM273_SOURCE_N "条、" SBM273_SOURCE_CITIES "城"
display as text "Cleaned共同面板：" CLEANED_N "条、" CLEANED_CITIES "城"
display as text "主回归真实变化样本：" REAL_N "条、" REAL_CITIES "城"
display as text "GF最大绝对差异 = " %12.4e GF_MAX_ABSDIFF
display as text "GFP最大绝对差异 = " %12.4e GFP_MAX_ABSDIFF
display as text "说明：2012年展示值1已明确排除，主回归仅用2013—2023年。"

egen long city_id = group(Provname Cityname), label
xtset city_id Year
quietly xtreg LCT_SBM GF $full_controls i.Year if Year >= 2013, ///
    fe vce(cluster city_id)
generate byte sample_common_full = e(sample)
quietly count if sample_common_full
scalar COMMON_FULL_N = r(N)
egen byte __commoncitytag = tag(Provname Cityname) if sample_common_full
quietly count if __commoncitytag
scalar COMMON_FULL_CITIES = r(N)
drop __commoncitytag
quietly xtreg LCT_SBM_273 GF $full_controls i.Year if Year >= 2013, ///
    fe vce(cluster city_id)
generate byte sample_sbm273_full = e(sample)
quietly count if sample_sbm273_full
scalar STRICT_FULL_N = r(N)
egen byte __strictcitytag = tag(Provname Cityname) if sample_sbm273_full
quietly count if __strictcitytag
scalar STRICT_FULL_CITIES = r(N)
drop __strictcitytag
sort city_id Year
order Provname Cityname Year city_id LCT_SBM LCT_SBM_GML ///
    LCT_SBM_GML_actual LCT_SBM_273 LCT_SBM_273_actual LCT LCEE GF GFP
save "$out/实证面板_SBM_GML_LCT_GF_GFP.dta", replace
export delimited using "$out/实证面板_SBM_GML_LCT_GF_GFP.csv", replace

preserve
    clear
    set obs 19
    generate str48 check = ""
    generate double value = .
    replace check = "SBM_source_rows" in 1
    replace value = SBM_SOURCE_N in 1
    replace check = "SBM_source_cities" in 2
    replace value = SBM_SOURCE_CITIES in 2
    replace check = "Cleaned_rows" in 3
    replace value = CLEANED_N in 3
    replace check = "Cleaned_cities" in 4
    replace value = CLEANED_CITIES in 4
    replace check = "SBM_master_unmatched" in 5
    replace value = SBM_MASTER_UNMATCHED in 5
    replace check = "SBM_using_only" in 6
    replace value = SBM_USING_ONLY in 6
    replace check = "Real_2013_2023_rows" in 7
    replace value = REAL_N in 7
    replace check = "Real_2013_2023_cities" in 8
    replace value = REAL_CITIES in 8
    replace check = "GF_max_absdiff" in 9
    replace value = GF_MAX_ABSDIFF in 9
    replace check = "GFP_max_absdiff" in 10
    replace value = GFP_MAX_ABSDIFF in 10
    replace check = "Headline_excludes_2012" in 11
    replace value = 1 in 11
    replace check = "Common_full_sample_rows" in 12
    replace value = COMMON_FULL_N in 12
    replace check = "Common_full_sample_cities" in 13
    replace value = COMMON_FULL_CITIES in 13
    replace check = "SBM273_source_rows" in 14
    replace value = SBM273_SOURCE_N in 14
    replace check = "SBM273_source_cities" in 15
    replace value = SBM273_SOURCE_CITIES in 15
    replace check = "SBM273_master_only_rows" in 16
    replace value = SBM273_MASTER_ONLY in 16
    replace check = "SBM273_matched_rows" in 17
    replace value = SBM273_MATCHED in 17
    replace check = "SBM273_full_sample_rows" in 18
    replace value = STRICT_FULL_N in 18
    replace check = "SBM273_full_sample_cities" in 19
    replace value = STRICT_FULL_CITIES in 19
    format value %16.4f
    export delimited using "$out/数据与样本核验.csv", replace datafmt
restore

/*---------------------- 4. 回归结果收集程序 ---------------------------*/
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
        post $POST_HANDLE (`"`section'"') (`"`outcome'"') (`"`model'"') ///
            (`"`term'"') (`b') (`se') (`p') (`lb') (`ub') (`N') ///
            (`cities') (`r2w') ("Yes") ("Yes") (`"`sample'"')
    }
end

tempname posth
postfile `posth' str28 section str24 outcome str40 model str36 term ///
    double coefficient std_error p_value ci_low ci_high N cities r2_within ///
    str4 city_fe str4 year_fe str32 sample ///
    using "$out/回归结果_全部.dta", replace
global POST_HANDLE "`posth'"

display as result "===== 4. GF对SBM-GML LCT的主效应 ====="
run_fe "SBM_main_effect" "LCT_SBM" "GF" "M1_no_controls" ///
    "GF" "" "" "Real_2013_2023" "Year >= 2013"
run_fe "SBM_main_effect" "LCT_SBM" "GF $partial_controls" "M2_partial" ///
    "GF" "" "" "Real_2013_2023" "Year >= 2013"
run_fe "SBM_main_effect" "LCT_SBM" "GF $full_controls" "M3_full_headline" ///
    "GF" "" "" "Real_2013_2023" "Year >= 2013"

display as result "===== 5. GFP调节效应 ====="
run_fe "SBM_moderation" "LCT_SBM" "c.GF##c.GFP" "MOD1_no_controls" ///
    "GF" "GFP" "c.GF#c.GFP" "Real_2013_2023" "Year >= 2013"
run_fe "SBM_moderation" "LCT_SBM" ///
    "c.GF##c.GFP $partial_controls" "MOD2_partial" ///
    "GF" "GFP" "c.GF#c.GFP" "Real_2013_2023" "Year >= 2013"
run_fe "SBM_moderation" "LCT_SBM" ///
    "c.GF##c.GFP $full_controls" "MOD3_full_headline" ///
    "GF" "GFP" "c.GF#c.GFP" "Real_2013_2023" "Year >= 2013"

display as result "===== 6. 与原GML口径进行同样本对照 ====="
run_fe "GML_comparison" "LCT" "GF $full_controls" "GML_M3_full" ///
    "GF" "" "" "Same_e_sample" "sample_common_full == 1"
run_fe "GML_comparison" "LCT" ///
    "c.GF##c.GFP $full_controls" "GML_MOD3_full" ///
    "GF" "GFP" "c.GF#c.GFP" "Same_e_sample" ///
    "sample_common_full == 1"

display as result "===== 6b. 273城严格样本敏感性 ====="
run_fe "SBM_273_sensitivity" "LCT_SBM_273" ///
    "GF $full_controls" "SBM273_GF_full" ///
    "GF" "" "" "SBM273_e_sample" "sample_sbm273_full == 1"
run_fe "SBM_273_sensitivity" "LCT_SBM_273" ///
    "c.GF##c.GFP $full_controls" "SBM273_MOD_full" ///
    "GF" "GFP" "c.GF#c.GFP" "SBM273_e_sample" ///
    "sample_sbm273_full == 1"

postclose `posth'
macro drop POST_HANDLE

use "$out/回归结果_全部.dta", clear
format coefficient std_error p_value ci_low ci_high r2_within %12.4f
format N cities %12.0f
sort section outcome model term
save "$out/回归结果_全部.dta", replace
export delimited using "$out/回归结果_全部.csv", replace datafmt

/*---------------------- 5. 论文表格：均保留四位小数 -------------------*/
display as result "===== 7. 输出四位小数主结果表 ====="
use "$out/实证面板_SBM_GML_LCT_GF_GFP.dta", clear
xtset city_id Year

eststo clear
quietly xtreg LCT_SBM GF i.Year if Year >= 2013, fe vce(cluster city_id)
estadd local CityFE "Yes"
estadd local YearFE "Yes"
eststo SBM_GF_M1
quietly xtreg LCT_SBM GF $partial_controls i.Year if Year >= 2013, ///
    fe vce(cluster city_id)
estadd local CityFE "Yes"
estadd local YearFE "Yes"
eststo SBM_GF_M2
quietly xtreg LCT_SBM GF $full_controls i.Year if Year >= 2013, ///
    fe vce(cluster city_id)
estadd local CityFE "Yes"
estadd local YearFE "Yes"
eststo SBM_GF_M3

quietly xtreg LCT_SBM c.GF##c.GFP i.Year if Year >= 2013, ///
    fe vce(cluster city_id)
estadd local CityFE "Yes"
estadd local YearFE "Yes"
eststo SBM_MOD_M1
quietly xtreg LCT_SBM c.GF##c.GFP $partial_controls i.Year ///
    if Year >= 2013, fe vce(cluster city_id)
estadd local CityFE "Yes"
estadd local YearFE "Yes"
eststo SBM_MOD_M2
quietly xtreg LCT_SBM c.GF##c.GFP $full_controls i.Year ///
    if Year >= 2013, fe vce(cluster city_id)
estadd local CityFE "Yes"
estadd local YearFE "Yes"
eststo SBM_MOD_M3

esttab SBM_GF_M1 SBM_GF_M2 SBM_GF_M3 SBM_MOD_M1 SBM_MOD_M2 SBM_MOD_M3 ///
    using "$out/回归表_SBM_GML主结果.rtf", replace b(4) se(4) ///
    star(* 0.10 ** 0.05 *** 0.01) compress nogaps ///
    keep(GF GFP c.GF#c.GFP) order(GF GFP c.GF#c.GFP) ///
    stats(N N_g r2_w CityFE YearFE, fmt(0 0 4 0 0) ///
    labels("Observations" "Cities" "Within R2" "City FE" "Year FE")) ///
    mtitles("GF-M1" "GF-M2" "GF-M3" "MOD-M1" "MOD-M2" "MOD-M3")

esttab SBM_GF_M1 SBM_GF_M2 SBM_GF_M3 SBM_MOD_M1 SBM_MOD_M2 SBM_MOD_M3, ///
    b(4) se(4) star(* 0.10 ** 0.05 *** 0.01) compress nogaps ///
    keep(GF GFP c.GF#c.GFP) order(GF GFP c.GF#c.GFP) ///
    stats(N N_g r2_w CityFE YearFE, fmt(0 0 4 0 0) ///
    labels("Observations" "Cities" "Within R2" "City FE" "Year FE")) ///
    mtitles("GF-M1" "GF-M2" "GF-M3" "MOD-M1" "MOD-M2" "MOD-M3")

quietly xtreg LCT_SBM_273 GF $full_controls i.Year ///
    if sample_sbm273_full == 1, fe vce(cluster city_id)
estadd local CityFE "Yes"
estadd local YearFE "Yes"
eststo SBM273_GF
quietly xtreg LCT_SBM_273 c.GF##c.GFP $full_controls i.Year ///
    if sample_sbm273_full == 1, fe vce(cluster city_id)
estadd local CityFE "Yes"
estadd local YearFE "Yes"
eststo SBM273_MOD
esttab SBM273_GF SBM273_MOD using "$out/回归表_SBM_GML_273严格样本.rtf", ///
    replace b(4) se(4) star(* 0.10 ** 0.05 *** 0.01) compress nogaps ///
    keep(GF GFP c.GF#c.GFP) order(GF GFP c.GF#c.GFP) ///
    stats(N N_g r2_w CityFE YearFE, fmt(0 0 4 0 0) ///
    labels("Observations" "Cities" "Within R2" "City FE" "Year FE")) ///
    mtitles("273-GF" "273-MOD")

/*---------------------- 6. 调节效应边际效应 ---------------------------*/
display as result "===== 8. 完整模型边际效应 ====="
quietly xtreg LCT_SBM c.GF##c.GFP $full_controls i.Year ///
    if Year >= 2013, fe vce(cluster city_id)
quietly summarize GFP if e(sample), detail
local gfp_p75 = r(p75)
local gfp_p90 = r(p90)
local gfp_p95 = r(p95)
margins, dydx(GF) at(GFP=(0 `gfp_p75' `gfp_p90' `gfp_p95')) ///
    saving("$out/边际效应_SBM_GML.dta", replace)
marginsplot, recast(line) recastci(rarea) ///
    yline(0, lpattern(dash) lcolor(gs8)) ///
    title("Marginal effect of GF on SBM-GML LCT") ///
    xtitle("GFP") ytitle("dLCT/dGF") legend(off) ///
    name(sbm_marginplot, replace)
graph export "$out/边际效应_SBM_GML.png", replace width(2400)

preserve
    use "$out/边际效应_SBM_GML.dta", clear
    rename _at2 GFP_value
    rename _margin marginal_effect
    rename _se_margin std_error
    rename _statistic z_value
    rename _pvalue p_value
    rename _ci_lb ci_low
    rename _ci_ub ci_high
    keep GFP_value marginal_effect std_error z_value p_value ci_low ci_high
    format GFP_value marginal_effect std_error z_value p_value ///
        ci_low ci_high %12.4f
    export delimited using "$out/边际效应_SBM_GML.csv", replace datafmt
restore

/*---------------------- 7. 描述与指标一致性 ---------------------------*/
display as result "===== 9. 描述性统计及与原GML的一致性 ====="
quietly correlate LCT_SBM LCT if Year >= 2013
matrix __corr = r(C)
scalar PEARSON_SBM_GML = __corr[1,2]
matrix drop __corr
generate byte direction_agree = ((LCT_SBM > 1) == (LCT > 1)) ///
    if Year >= 2013
quietly summarize direction_agree if Year >= 2013, meanonly
scalar DIRECTION_AGREEMENT = r(mean)

tempname dh
postfile `dh' str28 variable double N mean sd min max zero_share ///
    using "$out/描述性统计.dta", replace
foreach v in LCT_SBM LCT_SBM_273 LCT GF GFP $full_controls {
    quietly summarize `v' if Year >= 2013
    local n = r(N)
    local mean = r(mean)
    local sd = r(sd)
    local min = r(min)
    local max = r(max)
    quietly count if `v' == 0 & Year >= 2013 & !missing(`v')
    local z = cond(`n' > 0, r(N) / `n', .)
    post `dh' ("`v'") (`n') (`mean') (`sd') (`min') (`max') (`z')
}
postclose `dh'
use "$out/描述性统计.dta", clear
format N %12.0f
format mean sd min max zero_share %12.4f
export delimited using "$out/描述性统计.csv", replace datafmt

preserve
    clear
    set obs 2
    generate str40 indicator = ""
    generate double value = .
    replace indicator = "Pearson_SBM_GML_vs_GML" in 1
    replace value = PEARSON_SBM_GML in 1
    replace indicator = "Direction_agreement_gt1" in 2
    replace value = DIRECTION_AGREEMENT in 2
    format value %12.4f
    export delimited using "$out/SBM_GML与原GML一致性.csv", replace datafmt
restore

display as result "===== SBM-GML LCT主回归与调节效应已完成 ====="
display as text "主结论样本：2013—2023年真实SBM-GML变化，不含2012人为基准1。"
log close mainlog
exit, clear
