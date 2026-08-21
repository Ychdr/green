/*=============================================================================
  探索性检验：除绿色金融外的潜在经济低碳转型因素及组合效应

  因变量：290城SBM-GML口径LCT（仅使用真实2013—2023年变化）
  候选因素：先在实际滞后模型来源样本内标准化，再取一期滞后。
    L1_z_GTI  绿色技术创新滞后一期
    L1_z_GTE  绿色全要素能源效率滞后一期
    L1_z_ADV  产业结构合理化滞后一期
    L1_z_PCR  减污降碳水平滞后一期

  预先限定的三组组合效应：
    L1_z_GTI × L1_z_ADV、L1_z_GTI × L1_z_GTE、
    L1_z_GTE × L1_z_PCR、L1_z_GFP × L1_z_GTI

  解释边界：本文件仅提供双向固定效应下的探索性条件相关结果，
            不作为机制、中介或因果证据；全部结果均报告，不按显著性筛选。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

global project "/Users/feiyang/Desktop/实证研究"
global panel   "$project/SBM_GML_LCT_GF_GFP结果/实证面板_SBM_GML_LCT_GF_GFP.dta"
global out     "$project/SBM_GML_LCT_GF_GFP结果/其他因素与组合效应探索"

capture mkdir "$out"
capture log close _all
log using "$out/探索_SBM_LCT_其他因素与组合效应.log", replace text name(explorelog)

global core_controls "GDP_growth lnFDI Pop_growth fin"
global full_controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

confirm file "$panel"
use "$panel", clear
isid Provname Cityname Year
xtset city_id Year
assert missing(LCT_SBM) if Year == 2012
assert LCT_SBM > 0 if Year >= 2013

foreach v in GTI GTE ADV PCR GF GFP $full_controls {
    confirm numeric variable `v'
    assert !missing(`v')
}

/* 所有原变量均完整，滞后缺失仅来自2012以前无数据或面板年份缺口。
   先标记所有候选模型共同的实际回归样本，再回溯到t-1来源观测计算
   标准化均值和标准差；随后生成z变量并取一期滞后。 */
generate byte __eligible_t = Year >= 2013 & !missing(LCT_SBM, L.GTI, L.GTE, ///
    L.ADV, L.PCR, L.GFP, GF, GFP, GDP_growth, lnFDI, Pop_growth, fin)
generate byte __source_for_lag = (F.__eligible_t == 1)

foreach v in GTI GTE ADV PCR GFP {
    quietly summarize `v' if __source_for_lag == 1
    scalar ZMEAN_`v' = r(mean)
    scalar ZSD_`v' = r(sd)
    assert ZSD_`v' > 0
    generate double z_`v' = (`v' - ZMEAN_`v') / ZSD_`v'
    generate double L1_z_`v' = L.z_`v'
    assert !missing(L1_z_`v') if __eligible_t == 1
}

label variable L1_z_GTI "绿色技术创新（标准化后滞后一期）"
label variable L1_z_GTE "绿色全要素能源效率（标准化后滞后一期）"
label variable L1_z_ADV "产业结构合理化（标准化后滞后一期）"
label variable L1_z_PCR "减污降碳水平（标准化后滞后一期）"
label variable L1_z_GFP "政策关注度（标准化后滞后一期）"
save "$out/探索面板_标准化后滞后.dta", replace

/*---------------------- 结果收集程序 ----------------------------------*/
capture program drop explore_fe
program define explore_fe
    args section model rhs term1 term2 term3 term4 term5 term6 controls_note
    quietly xtreg LCT_SBM `rhs' i.Year if Year >= 2013, ///
        fe vce(cluster city_id)
    local N = e(N)
    local cities = e(N_g)
    local r2w = e(r2_w)
    local dfr = e(df_r)
    foreach term in `term1' `term2' `term3' `term4' `term5' `term6' {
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
        post $EXPLORE_HANDLE (`"`section'"') (`"`model'"') (`"`term'"') ///
            (`b') (`se') (`p') (`lb') (`ub') (`N') (`cities') (`r2w') ///
            (`"`controls_note'"') ("Yes") ("Yes") ("Exploratory_noncausal")
    }
end

tempname eh
postfile `eh' str30 section str44 model str36 term ///
    double coefficient std_error p_value ci_low ci_high N cities r2_within ///
    str28 controls str4 city_fe str4 year_fe str24 interpretation ///
    using "$out/探索结果_全部.dta", replace
global EXPLORE_HANDLE "`eh'"

display as result "===== 1. 四项因素分别进入：共同核心控制 ====="
explore_fe "individual_core" "GTI_core" ///
    "GF GFP L1_z_GTI $core_controls" "L1_z_GTI" "GF" "GFP" "" "" "" "Core_controls"
explore_fe "individual_core" "GTE_core" ///
    "GF GFP L1_z_GTE $core_controls" "L1_z_GTE" "GF" "GFP" "" "" "" "Core_controls"
explore_fe "individual_core" "ADV_core" ///
    "GF GFP L1_z_ADV $core_controls" "L1_z_ADV" "GF" "GFP" "" "" "" "Core_controls"
explore_fe "individual_core" "PCR_core" ///
    "GF GFP L1_z_PCR $core_controls" "L1_z_PCR" "GF" "GFP" "" "" "" "Core_controls"

display as result "===== 2. 四项因素共同进入：共同核心控制 ====="
explore_fe "joint_core" "All_four_core" ///
    "GF GFP L1_z_GTI L1_z_GTE L1_z_ADV L1_z_PCR $core_controls" ///
    "L1_z_GTI" "L1_z_GTE" "L1_z_ADV" "L1_z_PCR" "GF" "GFP" "Core_controls"

display as result "===== 3. 预先限定的四组组合效应：共同核心控制 ====="
explore_fe "combination_core" "GTI_x_ADV_core" ///
    "GF GFP c.L1_z_GTI##c.L1_z_ADV $core_controls" ///
    "L1_z_GTI" "L1_z_ADV" "c.L1_z_GTI#c.L1_z_ADV" "GF" "GFP" "" "Core_controls"
explore_fe "combination_core" "GTI_x_GTE_core" ///
    "GF GFP c.L1_z_GTI##c.L1_z_GTE $core_controls" ///
    "L1_z_GTI" "L1_z_GTE" "c.L1_z_GTI#c.L1_z_GTE" "GF" "GFP" "" "Core_controls"
explore_fe "combination_core" "GTE_x_PCR_core" ///
    "GF GFP c.L1_z_GTE##c.L1_z_PCR $core_controls" ///
    "L1_z_GTE" "L1_z_PCR" "c.L1_z_GTE#c.L1_z_PCR" "GF" "GFP" "" "Core_controls"
explore_fe "combination_core" "GFP_x_GTI_core" ///
    "GF GFP c.L1_z_GFP##c.L1_z_GTI $core_controls" ///
    "L1_z_GFP" "L1_z_GTI" "c.L1_z_GFP#c.L1_z_GTI" "GF" "GFP" "" "Core_controls"

display as result "===== 4. 冻结八项控制敏感性 ====="
explore_fe "joint_full_sensitivity" "All_four_full" ///
    "GF GFP L1_z_GTI L1_z_GTE L1_z_ADV L1_z_PCR $full_controls" ///
    "L1_z_GTI" "L1_z_GTE" "L1_z_ADV" "L1_z_PCR" "GF" "GFP" "Frozen_eight_controls"
explore_fe "combination_full_sensitivity" "GTI_x_ADV_full" ///
    "GF GFP c.L1_z_GTI##c.L1_z_ADV $full_controls" ///
    "L1_z_GTI" "L1_z_ADV" "c.L1_z_GTI#c.L1_z_ADV" "GF" "GFP" "" "Frozen_eight_controls"
explore_fe "combination_full_sensitivity" "GTI_x_GTE_full" ///
    "GF GFP c.L1_z_GTI##c.L1_z_GTE $full_controls" ///
    "L1_z_GTI" "L1_z_GTE" "c.L1_z_GTI#c.L1_z_GTE" "GF" "GFP" "" "Frozen_eight_controls"
explore_fe "combination_full_sensitivity" "GTE_x_PCR_full" ///
    "GF GFP c.L1_z_GTE##c.L1_z_PCR $full_controls" ///
    "L1_z_GTE" "L1_z_PCR" "c.L1_z_GTE#c.L1_z_PCR" "GF" "GFP" "" "Frozen_eight_controls"
explore_fe "combination_full_sensitivity" "GFP_x_GTI_full" ///
    "GF GFP c.L1_z_GFP##c.L1_z_GTI $full_controls" ///
    "L1_z_GFP" "L1_z_GTI" "c.L1_z_GFP#c.L1_z_GTI" "GF" "GFP" "" "Frozen_eight_controls"

postclose `eh'
macro drop EXPLORE_HANDLE

use "$out/探索结果_全部.dta", clear
format coefficient std_error p_value ci_low ci_high r2_within %12.4f
format N cities %12.0f
sort section model term
save "$out/探索结果_全部.dta", replace
export delimited using "$out/探索结果_全部.csv", replace datafmt

/*---------------------- 四位小数论文式表格 ----------------------------*/
use "$out/探索面板_标准化后滞后.dta", clear
xtset city_id Year

eststo clear
quietly xtreg LCT_SBM GF GFP L1_z_GTI $core_controls i.Year ///
    if Year >= 2013, fe vce(cluster city_id)
eststo E_GTI
quietly xtreg LCT_SBM GF GFP L1_z_GTE $core_controls i.Year ///
    if Year >= 2013, fe vce(cluster city_id)
eststo E_GTE
quietly xtreg LCT_SBM GF GFP L1_z_ADV $core_controls i.Year ///
    if Year >= 2013, fe vce(cluster city_id)
eststo E_ADV
quietly xtreg LCT_SBM GF GFP L1_z_PCR $core_controls i.Year ///
    if Year >= 2013, fe vce(cluster city_id)
eststo E_PCR
quietly xtreg LCT_SBM GF GFP L1_z_GTI L1_z_GTE L1_z_ADV L1_z_PCR ///
    $core_controls i.Year if Year >= 2013, fe vce(cluster city_id)
eststo E_ALL

esttab E_GTI E_GTE E_ADV E_PCR E_ALL ///
    using "$out/探索表_单项与共同进入.rtf", replace b(4) se(4) ///
    star(* 0.10 ** 0.05 *** 0.01) compress nogaps ///
    keep(L1_z_GTI L1_z_GTE L1_z_ADV L1_z_PCR GF GFP) ///
    order(L1_z_GTI L1_z_GTE L1_z_ADV L1_z_PCR GF GFP) ///
    stats(N N_g r2_w, fmt(0 0 4) ///
    labels("Observations" "Cities" "Within R2")) ///
    mtitles("GTI" "GTE" "ADV" "PCR" "All four") ///
    addnotes("City FE: Yes; Year FE: Yes; city-clustered standard errors." ///
             "Exploratory conditional correlations; not causal or mechanism evidence.")

eststo clear
quietly xtreg LCT_SBM GF GFP c.L1_z_GTI##c.L1_z_ADV $core_controls ///
    i.Year if Year >= 2013, fe vce(cluster city_id)
eststo C_GTI_ADV
quietly xtreg LCT_SBM GF GFP c.L1_z_GTI##c.L1_z_GTE $core_controls ///
    i.Year if Year >= 2013, fe vce(cluster city_id)
eststo C_GTI_GTE
quietly xtreg LCT_SBM GF GFP c.L1_z_GTE##c.L1_z_PCR $core_controls ///
    i.Year if Year >= 2013, fe vce(cluster city_id)
eststo C_GTE_PCR
quietly xtreg LCT_SBM GF GFP c.L1_z_GFP##c.L1_z_GTI $core_controls ///
    i.Year if Year >= 2013, fe vce(cluster city_id)
eststo C_GFP_GTI

esttab C_GTI_ADV C_GTI_GTE C_GTE_PCR C_GFP_GTI ///
    using "$out/探索表_组合效应.rtf", replace b(4) se(4) ///
    star(* 0.10 ** 0.05 *** 0.01) compress nogaps ///
    keep(L1_z_GTI L1_z_GTE L1_z_ADV L1_z_PCR L1_z_GFP ///
         c.L1_z_GTI#c.L1_z_ADV c.L1_z_GTI#c.L1_z_GTE ///
         c.L1_z_GTE#c.L1_z_PCR c.L1_z_GFP#c.L1_z_GTI GF GFP) ///
    order(L1_z_GTI L1_z_GTE L1_z_ADV L1_z_PCR L1_z_GFP ///
          c.L1_z_GTI#c.L1_z_ADV c.L1_z_GTI#c.L1_z_GTE ///
          c.L1_z_GTE#c.L1_z_PCR c.L1_z_GFP#c.L1_z_GTI GF GFP) ///
    stats(N N_g r2_w, fmt(0 0 4) ///
    labels("Observations" "Cities" "Within R2")) ///
    mtitles("GTI x ADV" "GTI x GTE" "GTE x PCR" "GFP x GTI") ///
    addnotes("City FE: Yes; Year FE: Yes; city-clustered standard errors." ///
             "Exploratory conditional correlations; not causal or mechanism evidence.")

/*---------------------- 组合项边际效应与转正阈值 -----------------------*/
tempname mh th
postfile `mh' str16 model str18 focal str18 moderator double percentile ///
    moderator_value marginal_effect std_error p_value ci_low ci_high ///
    N cities str24 interpretation using "$out/组合边际效应_统一.dta", replace
postfile `th' str16 model str18 focal str18 moderator double ///
    moderator_min p10 p25 p50 p75 p90 moderator_max ///
    main_coefficient interaction_coefficient zero_threshold ///
    byte threshold_in_support threshold_in_p10_p90 ///
    str24 support_flag str24 p10_p90_flag str24 interpretation ///
    using "$out/组合转正阈值与支持范围.dta", replace
global MARGIN_HANDLE "`mh'"
global THRESHOLD_HANDLE "`th'"

capture program drop combo_margins
program define combo_margins
    args model rhs focal moderator interaction_term graph_title
    quietly xtreg LCT_SBM `rhs' i.Year if Year >= 2013, ///
        fe vce(cluster city_id)
    local n = e(N)
    local cities = e(N_g)
    local bmain = _b[`focal']
    local bint = _b[`interaction_term']
    quietly summarize `moderator' if e(sample), detail
    local mmin = r(min)
    local m10 = r(p10)
    local m25 = r(p25)
    local m50 = r(p50)
    local m75 = r(p75)
    local m90 = r(p90)
    local mmax = r(max)
    local threshold = cond(abs(`bint') > 1e-12, -`bmain' / `bint', .)
    local in_support = cond(missing(`threshold'), ., ///
        inrange(`threshold', `mmin', `mmax'))
    local in_p1090 = cond(missing(`threshold'), ., ///
        inrange(`threshold', `m10', `m90'))
    local support_flag = cond(missing(`threshold'), "undefined", ///
        cond(`in_support' == 1, "within_support", "outside_support"))
    local p1090_flag = cond(missing(`threshold'), "undefined", ///
        cond(`in_p1090' == 1, "within_P10_P90", "outside_P10_P90"))

    margins, dydx(`focal') ///
        at(`moderator'=(`m10' `m25' `m50' `m75' `m90')) ///
        saving("$out/边际效应_`model'.dta", replace)
    matrix __mtable = r(table)
    local moderator_values "`m10' `m25' `m50' `m75' `m90'"
    local j = 0
    foreach pct in 10 25 50 75 90 {
        local ++j
        local mv : word `j' of `moderator_values'
        post $MARGIN_HANDLE ("`model'") ("`focal'") ("`moderator'") ///
            (`pct') (`mv') (__mtable[1,`j']) (__mtable[2,`j']) ///
            (__mtable[4,`j']) (__mtable[5,`j']) (__mtable[6,`j']) ///
            (`n') (`cities') ("Exploratory_noncausal")
    }
    matrix drop __mtable
    post $THRESHOLD_HANDLE ("`model'") ("`focal'") ("`moderator'") ///
        (`mmin') (`m10') (`m25') (`m50') (`m75') (`m90') (`mmax') ///
        (`bmain') (`bint') (`threshold') (`in_support') (`in_p1090') ///
        ("`support_flag'") ("`p1090_flag'") ("Exploratory_noncausal")

    marginsplot, recast(line) recastci(rarea) ///
        yline(0, lpattern(dash) lcolor(gs8)) ///
        xlabel(, format(%9.2f) angle(45) labsize(vsmall)) ///
        ylabel(, format(%9.4f)) ///
        title("`graph_title'") xtitle("`moderator'") ///
        ytitle("Marginal effect of `focal'") legend(off) ///
        name(g_`model', replace)
    graph export "$out/边际效应图_`model'.png", replace width(2400)
end

combo_margins "GTI_ADV" ///
    "GF GFP c.L1_z_GTI##c.L1_z_ADV $core_controls" ///
    "L1_z_GTI" "L1_z_ADV" "c.L1_z_GTI#c.L1_z_ADV" ///
    "Marginal effect: GTI across ADV"
combo_margins "GTI_GTE" ///
    "GF GFP c.L1_z_GTI##c.L1_z_GTE $core_controls" ///
    "L1_z_GTI" "L1_z_GTE" "c.L1_z_GTI#c.L1_z_GTE" ///
    "Marginal effect: GTI across GTE"
combo_margins "GTE_PCR" ///
    "GF GFP c.L1_z_GTE##c.L1_z_PCR $core_controls" ///
    "L1_z_GTE" "L1_z_PCR" "c.L1_z_GTE#c.L1_z_PCR" ///
    "Marginal effect: GTE across PCR"
combo_margins "GFP_GTI" ///
    "GF GFP c.L1_z_GFP##c.L1_z_GTI $core_controls" ///
    "L1_z_GFP" "L1_z_GTI" "c.L1_z_GFP#c.L1_z_GTI" ///
    "Marginal effect: lagged GFP across GTI"

postclose `mh'
postclose `th'
macro drop MARGIN_HANDLE THRESHOLD_HANDLE

use "$out/组合边际效应_统一.dta", clear
format percentile %9.0f
format moderator_value marginal_effect std_error p_value ci_low ci_high %12.4f
format N cities %12.0f
sort model percentile
save "$out/组合边际效应_统一.dta", replace
export delimited using "$out/组合边际效应_统一.csv", replace datafmt

use "$out/组合转正阈值与支持范围.dta", clear
format moderator_min p10 p25 p50 p75 p90 moderator_max ///
    main_coefficient interaction_coefficient zero_threshold %12.4f
sort model
save "$out/组合转正阈值与支持范围.dta", replace
export delimited using "$out/组合转正阈值与支持范围.csv", replace datafmt

display as result "===== 探索性其他因素与组合效应检验完成 ====="
log close explorelog
exit, clear
