/*=============================================================================
  补充检验：LCEE 动态变化指标、GF 主效应与 GFP 调节效应

  目的：
  (1) 直接使用“整合完成数据_Cleaned.xlsx”中的 LCEE 构造年度动态指标；
  (2) 使用与 LCT 主回归完全一致的 GF、GFP、控制变量、固定效应和聚类口径；
  (3) 同时报告原始值、尾部稳健性和 2012 年基期路径指标，不按显著性筛选。

  核心年度指标：
      D_LCEE       = LCEE_t - LCEE_{t-1}
      Growth_LCEE  = 100 * (LCEE_t / LCEE_{t-1} - 1)
      D_lnLCEE     = ln(LCEE_t) - ln(LCEE_{t-1})
      LCEE_ratio   = LCEE_t / LCEE_{t-1}（与 Growth_LCEE 为线性等价口径）

  累计路径指标（补充而非年度速度）：
      LCEE_base2012 = LCEE_t / LCEE_{i,2012}
      LCEE_gap2012  = LCEE_t - LCEE_{i,2012}

  回归：城市固定效应 + 年份固定效应；城市层面聚类稳健标准误。
  运行环境：Stata/MP 18。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

global project "/Users/feiyang/Desktop/实证研究"
global code    "$project/代码"
global source  "$project/整合完成数据_Cleaned.xlsx"
global out     "$project/LCT_GF_GFP结果/LCEE动态补充检验_Cleaned样本"

capture mkdir "$project/LCT_GF_GFP结果"
capture mkdir "$out"
capture log close _all
log using "$out/补充检验_LCEE动态变化与增长率.log", replace text name(lceelog)

global partial_controls "GDP_growth lnFDI Ind3_ratio fin"
global full_controls    "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

display as result "===== 1. 直接读取并核验 Cleaned 实证面板 ====="
confirm file "$source"
import excel "$source", sheet("Sheet1") firstrow clear
isid Provname Cityname Year
egen long city_id = group(Provname Cityname), label
isid city_id Year
assert inrange(Year, 2012, 2023)
count
scalar N_rows_source = r(N)
assert r(N) == 3325
egen byte __citytag = tag(city_id)
count if __citytag
scalar N_cities_source = r(N)
assert r(N) == 282
drop __citytag
assert LCEE > 0 & !missing(LCEE)
egen byte __analysis_miss = rowmiss(LCEE GF GFP $full_controls)
count if __analysis_miss > 0
scalar N_rows_analysis_missing = r(N)
assert N_rows_analysis_missing == 0
drop __analysis_miss
xtset city_id Year

* Cleaned样本为非平衡面板：保留原始城市—年份结构，不静默补齐缺失年份。
bysort city_id (Year): generate byte __internal_gap = (_n > 1 & Year != Year[_n-1] + 1)
label variable __internal_gap "城市序列内部年份断档标记"
count if __internal_gap
scalar N_internal_gaps = r(N)
assert N_internal_gaps == 28

display as result "===== 2. 构造年度动态指标与 2012 年基期路径指标 ====="
generate double D_LCEE      = D.LCEE
generate double Growth_LCEE = 100 * (LCEE / L.LCEE - 1) if L.LCEE > 0
generate double D_lnLCEE    = ln(LCEE) - ln(L.LCEE) if L.LCEE > 0
generate double LCEE_ratio  = LCEE / L.LCEE if L.LCEE > 0

label variable D_LCEE      "LCEE年度差分"
label variable Growth_LCEE "LCEE年度增长率(%)"
label variable D_lnLCEE    "LCEE对数差分"
label variable LCEE_ratio  "LCEE年度链式指数"

bysort city_id: egen double LCEE_2012 = max(cond(Year == 2012, LCEE, .))
assert LCEE_2012 > 0 if !missing(LCEE_2012)
generate double LCEE_base2012 = LCEE / LCEE_2012
generate double LCEE_gap2012  = LCEE - LCEE_2012
label variable LCEE_base2012 "LCEE相对2012年累计指数"
label variable LCEE_gap2012  "LCEE相对2012年累计变化量"

count if !missing(D_LCEE)
scalar N_annual_dynamic = r(N)
assert N_annual_dynamic == 3015
count if !missing(Growth_LCEE)
assert r(N) == 3015
count if !missing(D_lnLCEE)
assert r(N) == 3015
assert abs(LCEE_ratio - (1 + Growth_LCEE / 100)) < 1e-12 if !missing(LCEE_ratio)
assert abs(D_lnLCEE - ln(LCEE_ratio)) < 1e-12 if !missing(D_lnLCEE)
assert abs(LCEE_base2012 - 1) < 1e-12 if Year == 2012
assert abs(LCEE_gap2012) < 1e-12 if Year == 2012

egen byte __basecitytag = tag(city_id) if !missing(LCEE_2012)
count if __basecitytag
scalar N_cities_base2012 = r(N)
assert N_cities_base2012 == 270
drop __basecitytag
count if !missing(LCEE_2012)
scalar N_rows_base2012 = r(N)
assert N_rows_base2012 == 3209

* 尾部稳健性：只对三个年度动态结果变量按其全样本 1%/99% 分位缩尾。
foreach y in D_LCEE Growth_LCEE D_lnLCEE {
    quietly summarize `y', detail
    local p1  = r(p1)
    local p99 = r(p99)
    generate double `y'_w = `y'
    replace `y'_w = `p1'  if `y' < `p1'  & !missing(`y')
    replace `y'_w = `p99' if `y' > `p99' & !missing(`y')
    label variable `y'_w "`y' 1%-99%缩尾"
}

sort city_id Year
compress
save "$out/实证面板_LCEE动态指标.dta", replace
export delimited using "$out/实证面板_LCEE动态指标.csv", replace

preserve
    clear
    set obs 7
    generate str44 check = ""
    generate double value = .
    replace check = "source_rows" in 1
    replace value = N_rows_source in 1
    replace check = "source_cities" in 2
    replace value = N_cities_source in 2
    replace check = "internal_year_gaps" in 3
    replace value = N_internal_gaps in 3
    replace check = "annual_dynamic_observations" in 4
    replace value = N_annual_dynamic in 4
    replace check = "cities_with_2012_baseline" in 5
    replace value = N_cities_base2012 in 5
    replace check = "rows_with_2012_baseline" in 6
    replace value = N_rows_base2012 in 6
    replace check = "rows_missing_analysis_variables" in 7
    replace value = N_rows_analysis_missing in 7
    export delimited using "$out/样本与变量核验.csv", replace
restore

/*------------------------- 回归结果收集程序 ----------------------------*/
capture program drop run_lcee_fe
program define run_lcee_fe
    args section outcome rhs model term1 term2 term3 sample filter
    if `"`filter'"' == "" local filter "1"
    quietly xtreg `outcome' `rhs' i.Year if `filter', fe vce(cluster city_id)
    local N      = e(N)
    local cities = e(N_g)
    local r2w    = e(r2_w)
    local dfr    = e(df_r)
    foreach term in `term1' `term2' `term3' {
        capture local b = _b[`term']
        if _rc {
            display as error "模型 `model' 缺少待提取项 `term'"
            exit 459
        }
        local se   = _se[`term']
        local p    = 2 * ttail(`dfr', abs(`b' / `se'))
        local crit = invttail(`dfr', 0.025)
        local lb   = `b' - `crit' * `se'
        local ub   = `b' + `crit' * `se'
        post $POST_HANDLE (`"`section'"') (`"`outcome'"') (`"`model'"') (`"`term'"') ///
            (`b') (`se') (`p') (`lb') (`ub') (`N') (`cities') (`r2w') ///
            ("Yes") ("Yes") (`"`sample'"')
    }
end

tempname posth
postfile `posth' str28 section str28 outcome str36 model str36 term ///
    double coefficient std_error p_value ci_low ci_high N cities r2_within ///
    str4 city_fe str4 year_fe str28 sample ///
    using "$out/回归结果_LCEE动态检验.dta", replace
global POST_HANDLE "`posth'"

display as result "===== 3. 三个年度动态指标：GF 主效应 ====="
foreach y in D_LCEE Growth_LCEE D_lnLCEE {
    egen byte __miss_main_`y' = rowmiss(`y' GF $full_controls)
    generate byte common_main_`y' = (__miss_main_`y' == 0)
    drop __miss_main_`y'
    run_lcee_fe "annual_main" "`y'" "GF" "M1_no_controls" "GF" "" "" "model_specific" "1"
    run_lcee_fe "annual_main" "`y'" "GF $partial_controls" "M2_partial" "GF" "" "" "model_specific" "1"
    run_lcee_fe "annual_main" "`y'" "GF $full_controls" "M3_full_headline" "GF" "" "" "model_specific" "1"
    run_lcee_fe "annual_main_common" "`y'" "GF" "M1_common" "GF" "" "" "common_full_controls" "common_main_`y'==1"
    run_lcee_fe "annual_main_common" "`y'" "GF $partial_controls" "M2_common" "GF" "" "" "common_full_controls" "common_main_`y'==1"
    run_lcee_fe "annual_main_common" "`y'" "GF $full_controls" "M3_common" "GF" "" "" "common_full_controls" "common_main_`y'==1"
}

display as result "===== 4. 三个年度动态指标：GFP 调节效应 ====="
foreach y in D_LCEE Growth_LCEE D_lnLCEE {
    egen byte __miss_mod_`y' = rowmiss(`y' GF GFP $full_controls)
    generate byte common_mod_`y' = (__miss_mod_`y' == 0)
    drop __miss_mod_`y'
    run_lcee_fe "annual_moderation" "`y'" "c.GF##c.GFP" "MOD1_no_controls" ///
        "GF" "GFP" "c.GF#c.GFP" "model_specific" "1"
    run_lcee_fe "annual_moderation" "`y'" "c.GF##c.GFP $partial_controls" "MOD2_partial" ///
        "GF" "GFP" "c.GF#c.GFP" "model_specific" "1"
    run_lcee_fe "annual_moderation" "`y'" "c.GF##c.GFP $full_controls" "MOD3_full_headline" ///
        "GF" "GFP" "c.GF#c.GFP" "model_specific" "1"
    run_lcee_fe "annual_moderation_common" "`y'" "c.GF##c.GFP" "MOD1_common" ///
        "GF" "GFP" "c.GF#c.GFP" "common_full_controls" "common_mod_`y'==1"
    run_lcee_fe "annual_moderation_common" "`y'" "c.GF##c.GFP $partial_controls" "MOD2_common" ///
        "GF" "GFP" "c.GF#c.GFP" "common_full_controls" "common_mod_`y'==1"
    run_lcee_fe "annual_moderation_common" "`y'" "c.GF##c.GFP $full_controls" "MOD3_common" ///
        "GF" "GFP" "c.GF#c.GFP" "common_full_controls" "common_mod_`y'==1"
}

display as result "===== 5. 2012 年基期累计路径指标（补充） ====="
foreach y in LCEE_base2012 LCEE_gap2012 {
    run_lcee_fe "base2012_main" "`y'" "GF $full_controls" "M3_full_headline" ///
        "GF" "" "" "model_specific" "1"
    run_lcee_fe "base2012_moderation" "`y'" "c.GF##c.GFP $full_controls" "MOD3_full_headline" ///
        "GF" "GFP" "c.GF#c.GFP" "model_specific" "1"
}

display as result "===== 6. 年度动态指标 1%-99% 缩尾稳健性 ====="
foreach y in D_LCEE Growth_LCEE D_lnLCEE {
    local yw "`y'_w"
    run_lcee_fe "winsor_main" "`yw'" "GF $full_controls" "M3_full_headline" ///
        "GF" "" "" "model_specific" "1"
    run_lcee_fe "winsor_moderation" "`yw'" "c.GF##c.GFP $full_controls" "MOD3_full_headline" ///
        "GF" "GFP" "c.GF#c.GFP" "model_specific" "1"
}

/* 完整调节模型中 GF 在 GFP 实际支持区间内的边际效应。 */
tempname margh
postfile `margh' str28 outcome str8 point double GFP_value marginal_effect std_error ///
    p_value ci_low ci_high N cities using "$out/边际效应_LCEE动态.dta", replace

foreach y in D_LCEE Growth_LCEE D_lnLCEE {
    local graphtitle "`y'"
    if "`y'" == "D_LCEE"      local graphtitle "LCEE年度差分"
    if "`y'" == "Growth_LCEE" local graphtitle "LCEE年度增长率"
    if "`y'" == "D_lnLCEE"    local graphtitle "LCEE对数差分"
    quietly xtreg `y' c.GF##c.GFP $full_controls i.Year, fe vce(cluster city_id)
    local N      = e(N)
    local cities = e(N_g)
    local dfr    = e(df_r)
    quietly summarize GFP if e(sample), detail
    local g0  = 0
    local g75 = r(p75)
    local g90 = r(p90)
    local g95 = r(p95)
    foreach q in 0 75 90 95 {
        local g = `g`q''
        quietly lincom GF + `g' * c.GF#c.GFP
        local b  = r(estimate)
        local se = r(se)
        local p  = r(p)
        local lb = r(lb)
        local ub = r(ub)
        post `margh' ("`y'") ("P`q'") (`g') (`b') (`se') (`p') (`lb') (`ub') (`N') (`cities')
    }
}
postclose `margh'

* 以 21 个等距支持点绘制 0—P95 区间内的边际效应；图由 Stata 直接生成。
foreach y in D_LCEE Growth_LCEE D_lnLCEE {
    local graphtitle "`y'"
    if "`y'" == "D_LCEE"      local graphtitle "LCEE年度差分"
    if "`y'" == "Growth_LCEE" local graphtitle "LCEE年度增长率"
    if "`y'" == "D_lnLCEE"    local graphtitle "LCEE对数差分"
    quietly xtreg `y' c.GF##c.GFP $full_controls i.Year, fe vce(cluster city_id)
    quietly summarize GFP if e(sample), detail
    local g95  = r(p95)
    local step = `g95' / 20
    quietly margins, dydx(GF) at(GFP=(0(`step')`g95'))
    marginsplot, recast(line) recastci(rarea) ///
        yline(0, lpattern(dash) lcolor(gs8)) ///
        plotopts(lcolor(navy) lwidth(medthick)) ///
        ciopts(color(eltblue) lcolor(eltblue)) ///
        xlabel(0(0.1)0.4 `g95', format(%4.2f) labsize(small)) ///
        title("GF 的边际效应：`graphtitle'") ///
        xtitle("绿色金融政策关注度 GFP（0—P95）") ///
        ytitle("GF 的边际效应及95%置信区间") ///
        legend(off) name(mg_`y', replace)
    graph export "$out/边际效应图_`y'.png", replace width(2400)
    graph save "$out/边际效应图_`y'.gph", replace
}

postclose `posth'
macro drop POST_HANDLE

use "$out/回归结果_LCEE动态检验.dta", clear
format coefficient std_error ci_low ci_high %12.6f
format p_value r2_within %9.6f
sort section outcome model term
save "$out/回归结果_LCEE动态检验.dta", replace
export delimited using "$out/回归结果_LCEE动态检验.csv", replace

use "$out/边际效应_LCEE动态.dta", clear
format GFP_value marginal_effect std_error ci_low ci_high %12.6f
format p_value %9.6f
sort outcome GFP_value
save "$out/边际效应_LCEE动态.dta", replace
export delimited using "$out/边际效应_LCEE动态.csv", replace

/*------------------------------ RTF 表格 -------------------------------*/
use "$out/实证面板_LCEE动态指标.dta", clear
xtset city_id Year

eststo clear
foreach y in D_LCEE Growth_LCEE D_lnLCEE {
    quietly xtreg `y' GF i.Year, fe vce(cluster city_id)
    eststo `y'_M1
    quietly xtreg `y' GF $partial_controls i.Year, fe vce(cluster city_id)
    eststo `y'_M2
    quietly xtreg `y' GF $full_controls i.Year, fe vce(cluster city_id)
    eststo `y'_M3
}
esttab D_LCEE_M1 D_LCEE_M2 D_LCEE_M3 ///
       Growth_LCEE_M1 Growth_LCEE_M2 Growth_LCEE_M3 ///
       D_lnLCEE_M1 D_lnLCEE_M2 D_lnLCEE_M3 ///
    using "$out/回归表_LCEE动态主效应.rtf", replace ///
    keep(GF) order(GF) b(6) se(6) star(* 0.10 ** 0.05 *** 0.01) compress nogaps ///
    stats(N N_g r2_w, fmt(0 0 4) labels("Observations" "Cities" "Within R2")) ///
    mtitles("差分-M1" "差分-M2" "差分-M3" "增长-M1" "增长-M2" "增长-M3" ///
            "对数差分-M1" "对数差分-M2" "对数差分-M3") ///
    title("GF 对 LCEE 年度动态变化的影响") ///
    addnotes("城市固定效应与年份固定效应均已控制；括号内为城市聚类稳健标准误。" ///
             "M1无控制，M2为部分控制，M3为冻结八项控制。")

eststo clear
foreach y in D_LCEE Growth_LCEE D_lnLCEE {
    quietly xtreg `y' c.GF##c.GFP i.Year, fe vce(cluster city_id)
    eststo `y'_MOD1
    quietly xtreg `y' c.GF##c.GFP $partial_controls i.Year, fe vce(cluster city_id)
    eststo `y'_MOD2
    quietly xtreg `y' c.GF##c.GFP $full_controls i.Year, fe vce(cluster city_id)
    eststo `y'_MOD3
}
esttab D_LCEE_MOD1 D_LCEE_MOD2 D_LCEE_MOD3 ///
       Growth_LCEE_MOD1 Growth_LCEE_MOD2 Growth_LCEE_MOD3 ///
       D_lnLCEE_MOD1 D_lnLCEE_MOD2 D_lnLCEE_MOD3 ///
    using "$out/回归表_LCEE动态调节效应.rtf", replace ///
    keep(GF GFP c.GF#c.GFP) order(GF GFP c.GF#c.GFP) ///
    b(6) se(6) star(* 0.10 ** 0.05 *** 0.01) compress nogaps ///
    stats(N N_g r2_w, fmt(0 0 4) labels("Observations" "Cities" "Within R2")) ///
    mtitles("差分-M1" "差分-M2" "差分-M3" "增长-M1" "增长-M2" "增长-M3" ///
            "对数差分-M1" "对数差分-M2" "对数差分-M3") ///
    title("GFP 对 GF 与 LCEE 年度动态变化关系的调节效应") ///
    addnotes("原始尺度交互项，且同时纳入 GF 与 GFP 主项。" ///
             "城市固定效应与年份固定效应均已控制；括号内为城市聚类稳健标准误。")

eststo clear
foreach y in LCEE_base2012 LCEE_gap2012 {
    quietly xtreg `y' GF $full_controls i.Year, fe vce(cluster city_id)
    eststo `y'_GF
    quietly xtreg `y' c.GF##c.GFP $full_controls i.Year, fe vce(cluster city_id)
    eststo `y'_MOD
}
esttab LCEE_base2012_GF LCEE_base2012_MOD LCEE_gap2012_GF LCEE_gap2012_MOD ///
    using "$out/回归表_LCEE基期路径补充.rtf", replace ///
    keep(GF GFP c.GF#c.GFP) order(GF GFP c.GF#c.GFP) ///
    b(6) se(6) star(* 0.10 ** 0.05 *** 0.01) compress nogaps ///
    stats(N N_g r2_w, fmt(0 0 4) labels("Observations" "Cities" "Within R2")) ///
    mtitles("累计指数-GF" "累计指数-MOD" "累计差额-GF" "累计差额-MOD") ///
    title("相对2012年 LCEE 路径指标（补充结果）")

/*------------------------- 描述统计与质量核验 --------------------------*/
tempname desch
postfile `desch' str28 variable double N mean sd min p1 p50 p99 max using "$out/描述性统计_LCEE动态.dta", replace
foreach v in LCEE D_LCEE Growth_LCEE D_lnLCEE LCEE_ratio LCEE_base2012 LCEE_gap2012 GF GFP {
    quietly summarize `v', detail
    post `desch' ("`v'") (r(N)) (r(mean)) (r(sd)) (r(min)) (r(p1)) (r(p50)) (r(p99)) (r(max))
}
postclose `desch'
use "$out/描述性统计_LCEE动态.dta", clear
export delimited using "$out/描述性统计_LCEE动态.csv", replace

display as result "===== LCEE 动态补充检验全部完成 ====="
display as result "正式结果目录：$out"
log close lceelog
exit, clear
