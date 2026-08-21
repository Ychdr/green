/*=============================================================================
  绿色金融综合指数（GF）影响城市经济低碳转型（LCT）的中介效应检验

  中介变量：绿色技术创新（GTI）、绿色全要素能源效率（GTE）、
            产业结构合理化（ADV）、减污降碳水平（PCR）。
  数据口径：直接读取“整合完成数据_Cleaned.xlsx”。
  模型设定：城市固定效应 + 年份固定效应；城市层面聚类稳健标准误。
  间接效应：1000次城市整群Bootstrap检验a×b。

  注意：同期中介结果属于条件相关的传导渠道证据，不自动构成因果机制。
  本文件不根据显著性筛选样本、变量或模型。
  运行环境：Stata/MP 18。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

global project  "/Users/feiyang/Desktop/实证研究"
global data     "$project/整合完成数据_Cleaned.xlsx"
global out      "$project/LCT_GF_GFP结果"
global medout   "$out/中介效应"

capture mkdir "$out"
capture mkdir "$medout"
capture log close _all
log using "$medout/实证_LCT_中介效应.log", replace text name(medlog)

global full_controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"
global mediators     "GTI GTE ADV PCR"
local bootstrap_reps 1000

display as result "===== 1. 直接导入并核验Cleaned数据 ====="
confirm file "$data"
import excel "$data", sheet("Sheet1") firstrow clear

isid Provname Cityname Year
assert inrange(Year, 2012, 2023)

foreach v in LCT GF GTI GTE ADV PCR $full_controls {
    confirm numeric variable `v'
    assert !missing(`v')
}
assert LCT > 0
assert LCT == 1 if Year == 2012

quietly count
scalar SOURCE_N = r(N)
egen byte __citytag = tag(Provname Cityname)
quietly count if __citytag
scalar SOURCE_CITIES = r(N)
drop __citytag

display as text "Cleaned观测数 = " SOURCE_N
display as text "Cleaned城市数 = " SOURCE_CITIES

egen long city_id = group(Provname Cityname), label
xtset city_id Year

foreach m of global mediators {
    egen byte __miss_`m' = rowmiss(LCT GF `m' $full_controls)
    generate byte sample_`m' = (__miss_`m' == 0)
    drop __miss_`m'
    quietly count if sample_`m'
    assert r(N) == SOURCE_N
}

label variable LCT "城市经济低碳转型指数"
label variable GF  "绿色金融综合指数"
label variable GTI "绿色技术创新"
label variable GTE "绿色全要素能源效率"
label variable ADV "产业结构合理化（数值越大越合理）"
label variable PCR "减污降碳水平"

/*------------------------ 中介Bootstrap程序 -----------------------------*/
capture program drop med_boot_fe
program define med_boot_fe, rclass
    args mediator
    quietly xtset boot_city Year
    quietly xtreg `mediator' GF $full_controls i.Year, fe
    tempname path_a path_b
    scalar `path_a' = _b[GF]
    quietly xtreg LCT GF `mediator' $full_controls i.Year, fe
    scalar `path_b' = _b[`mediator']
    return scalar indirect = scalar(`path_a') * scalar(`path_b')
    return scalar path_a = scalar(`path_a')
    return scalar path_b = scalar(`path_b')
end

display as result "===== 2. GTI、GTE、ADV、PCR中介效应 ====="

tempname medh
postfile `medh' int mediator_order str8 mediator str40 mediator_name ///
    double total_coef total_se total_p total_ci_low total_ci_high ///
    double a_coef a_se a_p a_ci_low a_ci_high ///
    double b_coef b_se b_p b_ci_low b_ci_high ///
    double direct_coef direct_se direct_p direct_ci_low direct_ci_high ///
    double indirect indirect_boot_se indirect_p_empirical indirect_p_normal ///
    double indirect_ci_low indirect_ci_high direct_change ///
    double N cities r2_total r2_path_a r2_path_b bootstrap_requested bootstrap_valid ///
    str4 indirect_significant str12 indirect_direction str28 conclusion ///
    using "$medout/中介效应_LCT_结果.dta", replace

local mediator_order = 0
foreach m of global mediators {
    local ++mediator_order
    local mediator_name ""
    if "`m'" == "GTI" local mediator_name "绿色技术创新"
    if "`m'" == "GTE" local mediator_name "绿色全要素能源效率"
    if "`m'" == "ADV" local mediator_name "产业结构合理化"
    if "`m'" == "PCR" local mediator_name "减污降碳水平"

    display as result "----- 中介变量：`m'（`mediator_name'） -----"
    eststo clear

    * 总效应c：LCT <- GF。
    quietly xtreg LCT GF $full_controls i.Year if sample_`m', fe vce(cluster city_id)
    local total_coef = _b[GF]
    local total_se = _se[GF]
    local total_df = e(df_r)
    local total_p = 2 * ttail(`total_df', abs(`total_coef' / `total_se'))
    local total_crit = invttail(`total_df', 0.025)
    local total_ci_low = `total_coef' - `total_crit' * `total_se'
    local total_ci_high = `total_coef' + `total_crit' * `total_se'
    local N = e(N)
    local cities = e(N_g)
    local r2_total = e(r2_w)
    estadd scalar n_city = e(N_g)
    estadd local city_fe "Yes"
    estadd local year_fe "Yes"
    eststo Total_`m'

    * 路径a：中介变量 <- GF。
    quietly xtreg `m' GF $full_controls i.Year if sample_`m', fe vce(cluster city_id)
    local a_coef = _b[GF]
    local a_se = _se[GF]
    local a_df = e(df_r)
    local a_p = 2 * ttail(`a_df', abs(`a_coef' / `a_se'))
    local a_crit = invttail(`a_df', 0.025)
    local a_ci_low = `a_coef' - `a_crit' * `a_se'
    local a_ci_high = `a_coef' + `a_crit' * `a_se'
    local r2_path_a = e(r2_w)
    estadd scalar n_city = e(N_g)
    estadd local city_fe "Yes"
    estadd local year_fe "Yes"
    eststo PathA_`m'

    * 路径b及直接效应c'：LCT <- GF + 中介变量。
    quietly xtreg LCT GF `m' $full_controls i.Year if sample_`m', fe vce(cluster city_id)
    local b_coef = _b[`m']
    local b_se = _se[`m']
    local direct_coef = _b[GF]
    local direct_se = _se[GF]
    local b_df = e(df_r)
    local b_p = 2 * ttail(`b_df', abs(`b_coef' / `b_se'))
    local direct_p = 2 * ttail(`b_df', abs(`direct_coef' / `direct_se'))
    local b_crit = invttail(`b_df', 0.025)
    local b_ci_low = `b_coef' - `b_crit' * `b_se'
    local b_ci_high = `b_coef' + `b_crit' * `b_se'
    local direct_ci_low = `direct_coef' - `b_crit' * `direct_se'
    local direct_ci_high = `direct_coef' + `b_crit' * `direct_se'
    local r2_path_b = e(r2_w)
    local indirect = `a_coef' * `b_coef'
    local direct_change = `total_coef' - `direct_coef'
    estadd scalar n_city = e(N_g)
    estadd local city_fe "Yes"
    estadd local year_fe "Yes"
    eststo PathB_`m'

    * 城市整群Bootstrap：抽样单位为city_id；重复抽中的城市使用boot_city重新编号。
    local seed = 20260728 + `mediator_order'
    preserve
        keep if sample_`m'
        xtset, clear
        bootstrap r(indirect) r(path_a) r(path_b), reps(`bootstrap_reps') seed(`seed') ///
            cluster(city_id) idcluster(boot_city) nodots ///
            saving("$medout/bootstrap_draws_`m'.dta", replace): med_boot_fe `m'
        matrix __boot_b = e(b)
        matrix __boot_V = e(V)
        local indirect_observed = __boot_b[1,1]
        local indirect_boot_se = sqrt(__boot_V[1,1])
        local indirect_p_normal = 2 * normal(-abs(`indirect_observed' / `indirect_boot_se'))
    restore
    xtset city_id Year

    if abs(`indirect_observed' - `indirect') > 1e-10 {
        display as error "`m'的Bootstrap观测间接效应与a×b不一致。"
        exit 459
    }

    preserve
        use "$medout/bootstrap_draws_`m'.dta", clear
        quietly count if !missing(_bs_1)
        local bootstrap_valid = r(N)
        if `bootstrap_valid' < floor(0.95 * `bootstrap_reps') {
            display as error "`m'有效Bootstrap次数不足95%。"
            exit 498
        }
        keep if !missing(_bs_1)
        quietly centile _bs_1, centile(2.5 97.5)
        local indirect_ci_low = r(c_1)
        local indirect_ci_high = r(c_2)
        quietly count if _bs_1 <= 0
        local n_nonpositive = r(N)
        quietly count if _bs_1 >= 0
        local n_nonnegative = r(N)
        local tail_left = (`n_nonpositive' + 1) / (`bootstrap_valid' + 1)
        local tail_right = (`n_nonnegative' + 1) / (`bootstrap_valid' + 1)
        local indirect_p_empirical = min(1, 2 * min(`tail_left', `tail_right'))
    restore

    local indirect_significant "No"
    if (`indirect_ci_low' > 0 & `indirect_ci_high' > 0) | ///
       (`indirect_ci_low' < 0 & `indirect_ci_high' < 0) local indirect_significant "Yes"

    local indirect_direction "negative"
    if `indirect' > 0 local indirect_direction "positive"

    local conclusion "not_significant"
    if "`indirect_significant'" == "Yes" & `indirect' > 0 local conclusion "positive_indirect_effect"
    if "`indirect_significant'" == "Yes" & `indirect' < 0 local conclusion "negative_indirect_effect"

    post `medh' (`mediator_order') ("`m'") ("`mediator_name'") ///
        (`total_coef') (`total_se') (`total_p') (`total_ci_low') (`total_ci_high') ///
        (`a_coef') (`a_se') (`a_p') (`a_ci_low') (`a_ci_high') ///
        (`b_coef') (`b_se') (`b_p') (`b_ci_low') (`b_ci_high') ///
        (`direct_coef') (`direct_se') (`direct_p') (`direct_ci_low') (`direct_ci_high') ///
        (`indirect') (`indirect_boot_se') (`indirect_p_empirical') (`indirect_p_normal') ///
        (`indirect_ci_low') (`indirect_ci_high') (`direct_change') ///
        (`N') (`cities') (`r2_total') (`r2_path_a') (`r2_path_b') ///
        (`bootstrap_reps') (`bootstrap_valid') ///
        ("`indirect_significant'") ("`indirect_direction'") ("`conclusion'")

    local indirect_text : display %9.4f `indirect'
    local ci_low_text : display %9.4f `indirect_ci_low'
    local ci_high_text : display %9.4f `indirect_ci_high'
    local p_text : display %7.4f `indirect_p_empirical'

    esttab Total_`m' PathA_`m' PathB_`m' using "$medout/回归表_LCT_中介_`m'.rtf", replace ///
        b(4) se(4) star(* 0.10 ** 0.05 *** 0.01) compress nogaps ///
        keep(GF `m' $full_controls) order(GF `m' $full_controls) ///
        stats(N n_city r2_w city_fe year_fe, fmt(0 0 4 0 0) ///
            labels("Observations" "Cities" "Within R2" "City FE" "Year FE")) ///
        mtitles("(1) LCT" "(2) `m'" "(3) LCT") ///
        title("LCT mediation channel: `m'") ///
        addnotes("City-clustered standard errors in parentheses." ///
                 "All three regressions use the same Cleaned sample." ///
                 "Cluster bootstrap (`bootstrap_reps' reps): indirect=`indirect_text', percentile 95% CI [`ci_low_text', `ci_high_text'], empirical p=`p_text'." ///
                 "*** p<0.01, ** p<0.05, * p<0.10")

    display as text "`m': a=" %9.4f `a_coef' " (p=" %7.4f `a_p' ")" ///
        ", b=" %9.4f `b_coef' " (p=" %7.4f `b_p' ")" ///
        ", indirect=" %9.4f `indirect' ///
        ", 95% percentile CI=[" %9.4f `indirect_ci_low' ", " %9.4f `indirect_ci_high' "]" ///
        ", significant=`indirect_significant'"
}

postclose `medh'

use "$medout/中介效应_LCT_结果.dta", clear
sort mediator_order
format total_coef total_se total_ci_low total_ci_high ///
       a_coef a_se a_ci_low a_ci_high b_coef b_se b_ci_low b_ci_high ///
       direct_coef direct_se direct_ci_low direct_ci_high ///
       indirect indirect_boot_se indirect_ci_low indirect_ci_high direct_change %12.4f
format total_p a_p b_p direct_p indirect_p_empirical indirect_p_normal %12.4f
format r2_total r2_path_a r2_path_b %12.4f
format N cities bootstrap_requested bootstrap_valid %12.0f
save "$medout/中介效应_LCT_结果.dta", replace
export delimited using "$medout/中介效应_LCT_结果.csv", replace datafmt

display as result "===== 所有LCT中介效应任务完成 ====="
log close medlog
exit, clear
