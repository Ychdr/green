/*=============================================================================
  非GML动态经济低碳转型（LCT）与GF/GFP实证

  冻结原则：
    1. 指标和窗口在查看本轮回归结果前预先固定，不按符号或显著性筛选；
    2. 所有动态结果记录在基期t，用GF_t/GFP_t解释t到t+h的变化；
    3. 不把2012年人工设为1，也不把静态LCEE直接改名为转型；
    4. LCEE按1/3/5年构造绝对年均变化、年化百分比增长和年化对数增长；
    5. Tapio与绝对脱钩使用三年窗口，避免年度排放噪声主导分类；
    6. 回归由Stata执行：城市FE、基期年份FE、城市聚类标准误、完整八项控制。

  输入：
    - 整合完成数据_Cleaned.xlsx：LCEE、GF、GFP及控制变量；
    - 多口径LCT_测算面板.csv：仅提取经核验的实际GDP、CO2和碳生产率。

  注意：本文件只做全样本；绿色金融重点城市另由独立do文件处理。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

global project  "/Users/feiyang/Desktop/实证研究"
global cleaned  "$project/整合完成数据_Cleaned.xlsx"
global cp_source "$project/LCT多口径重构与回归结果/多口径LCT_完整282城面板.csv"
global gf_source "$project/LCT_GML_GF质量与重点城市验证/GF构念诊断_多口径面板.csv"
global nddf_source "/Users/feiyang/Desktop/数据低碳转型/城市低碳转型效率NDDF.xlsx"
global out      "$project/非GML动态LCT实证结果"
global controls_full8 "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"
global controls_nogdp "lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

capture mkdir "$out"
capture log close _all
log using "$out/实证_非GML动态LCT_GF_GFP.log", replace text name(nongml)

display as result "===== 0. 输入文件与Stata环境 ====="
confirm file "$cleaned"
confirm file "$cp_source"
confirm file "$gf_source"
confirm file "$nddf_source"
which xtreg
which esttab

/*-------------------- 1. 在完整源面板上先构造动态指标 -----------------*/
display as result "===== 1. 在完整282城源面板构造碳生产率动态 ====="
import delimited using "$cp_source", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble bindquote(strict) maxquotedrows(unlimited)
keep Provname Cityname Year GDP_real_main CO2 CP_main
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
quietly count
assert r(N) == 3384
egen long __cp_city = group(Provname Cityname)
xtset __cp_city Year
by __cp_city: assert _N == 12

foreach v in GDP_real_main CO2 CP_main {
    confirm numeric variable `v'
    assert `v' > 0 if !missing(`v')
}

generate double __cp_relerr = abs(CP_main - GDP_real_main / CO2) / ///
    max(abs(CP_main), 1e-15) if !missing(CP_main, GDP_real_main, CO2)
quietly summarize __cp_relerr, meanonly
scalar CP_IDENTITY_MAX_RELERR = r(max)
assert CP_IDENTITY_MAX_RELERR < 1e-12
drop __cp_relerr

rename GDP_real_main RGDP
rename CP_main CP

generate double LCT_CP1_log = 100 * (ln(F1.CP) - ln(CP)) ///
    if CP > 0 & F1.CP > 0
generate double LCT_CP3_annlog = (100/3) * (ln(F3.CP) - ln(CP)) ///
    if CP > 0 & F3.CP > 0
generate double LCT_CP1_rg = 100 * (F1.CP / CP - 1) ///
    if CP > 0 & F1.CP > 0
generate double LCT_CP3_cagr = 100 * ((F3.CP / CP)^(1/3) - 1) ///
    if CP > 0 & F3.CP > 0
generate byte LCT_CP1_positive = (LCT_CP1_log > 0) if !missing(LCT_CP1_log)
generate double LCT_CP3_log_nonoverlap = LCT_CP3_annlog ///
    if inlist(Year, 2012, 2015, 2018)
generate double LCT_CO2_1 = -100 * (ln(F1.CO2) - ln(CO2)) ///
    if CO2 > 0 & F1.CO2 > 0
generate double LCT_CO2_3 = -(100/3) * (ln(F3.CO2) - ln(CO2)) ///
    if CO2 > 0 & F3.CO2 > 0
generate double __gRGDP3 = F3.RGDP / RGDP - 1 if RGDP > 0 & F3.RGDP > 0
generate double __gCO23 = F3.CO2 / CO2 - 1 if CO2 > 0 & F3.CO2 > 0
generate byte LCT_Tapio3_good = (__gRGDP3 > 0 & __gCO23 < 0.8 * __gRGDP3) ///
    if !missing(__gRGDP3, __gCO23)
generate byte LCT_AD3 = (__gRGDP3 > 0 & __gCO23 <= 0) ///
    if !missing(__gRGDP3, __gCO23)
drop __cp_city
tempfile cpdata
save `cpdata', replace

display as result "===== 1B. 在完整290城NDDF源表构造LCEE与碳纳入敏感性 ====="
import excel "$nddf_source", sheet("Sheet1") firstrow clear
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
quietly count
assert r(N) == 3480
egen long __nddf_city = group(Provname Cityname)
xtset __nddf_city Year
by __nddf_city: assert _N == 12
assert status == "Optimal"

rename EEP LCEE_source
generate double __eep_formula = (1-(beta_K+beta_L+beta_E)/3)/(1+beta_Y)
generate double __eep_diff = abs(LCEE_source-__eep_formula)
quietly summarize __eep_diff, meanonly
scalar LCEE_FORMULA_MAXDIFF = r(max)
assert LCEE_FORMULA_MAXDIFF < 1e-6
quietly count if LCEE_source == 1 & beta_C > 0
scalar LCEE_ONE_WITH_POS_BETAC_N = r(N)
quietly summarize beta_C if LCEE_source == 1, meanonly
scalar LCEE_ONE_BETAC_MAX = r(max)
quietly count if beta_Y == 1
scalar BETAY_UPPER_BOUND_N = r(N)

* 审计驱动敏感性：1减去NDDF原优化目标，显式纳入beta_C；不是标准比率效率。
generate double LCEE_CI = 1 - ((beta_K+beta_L+beta_E)/9 + beta_Y/3 + beta_C/3)
assert inrange(LCEE_CI, 0, 1)
quietly count if LCEE_CI == 0
scalar LCEE_CI_ZERO_N_SOURCE = r(N)
quietly summarize LCEE_CI, meanonly
scalar LCEE_CI_MIN_SOURCE = r(min)
scalar LCEE_CI_MAX_SOURCE = r(max)

foreach h in 1 3 5 {
    generate double LCT_LCEE_d`h' = (F`h'.LCEE_source-LCEE_source)/`h' ///
        if !missing(LCEE_source, F`h'.LCEE_source)
    generate double LCT_LCEE_cagr`h' = 100*((F`h'.LCEE_source/LCEE_source)^(1/`h')-1) ///
        if LCEE_source > 0 & F`h'.LCEE_source > 0
    generate double LCT_LCEE_log`h' = (100/`h')*(ln(F`h'.LCEE_source)-ln(LCEE_source)) ///
        if LCEE_source > 0 & F`h'.LCEE_source > 0
    generate double LCT_CI_d`h' = (F`h'.LCEE_CI-LCEE_CI)/`h' ///
        if !missing(LCEE_CI, F`h'.LCEE_CI)
    generate double LCT_CI_log`h' = (100/`h')*(ln(F`h'.LCEE_CI)-ln(LCEE_CI)) ///
        if LCEE_CI > 0 & F`h'.LCEE_CI > 0
}
generate double LCT_LCEE_log3_nonoverlap = LCT_LCEE_log3 ///
    if inlist(Year, 2012, 2015, 2018)
drop __nddf_city __eep_formula __eep_diff
tempfile nddfdata
save `nddfdata', replace

* 剔除财政投入GF只作为预先指定敏感性；冻结四指标GF仍是主结果。
import delimited using "$gf_source", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble bindquote(strict) maxquotedrows(unlimited)
keep Provname Cityname Year GF_frozen GF_noInvest_eps001
isid Provname Cityname Year
rename GF_noInvest_eps001 GF_noInvest
tempfile gfdiag
save `gfdiag', replace

/*-------------------- 2. 导入Cleaned并严格合并 ------------------------*/
display as result "===== 2. 导入Cleaned并核验键值 ====="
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

merge 1:1 Provname Cityname Year using `cpdata'
assert _merge != 1
drop if _merge == 2
assert _merge == 3
drop _merge
merge 1:1 Provname Cityname Year using `nddfdata'
assert _merge != 1
drop if _merge == 2
assert _merge == 3
drop _merge
generate double __lcee_diff = abs(LCEE-LCEE_source)
quietly summarize __lcee_diff, meanonly
scalar LCEE_SOURCE_MAXDIFF = r(max)
assert LCEE_SOURCE_MAXDIFF == 0
drop __lcee_diff
merge 1:1 Provname Cityname Year using `gfdiag'
assert _merge != 1
drop if _merge == 2
assert _merge == 3
drop _merge
generate double __gf_diff = abs(GF - GF_frozen)
quietly summarize __gf_diff, meanonly
scalar GF_FROZEN_MAXDIFF = r(max)
assert GF_FROZEN_MAXDIFF <= 1e-12
drop __gf_diff GF_frozen

egen long city_id = group(Provname Cityname), label
isid city_id Year
xtset city_id Year

* 零值/负值不静默平移；只在数学定义允许的观测上计算比率和对数。
quietly count if LCEE == 0 & !missing(LCEE)
scalar LCEE_ZERO_N = r(N)
quietly count if LCEE < 0 & !missing(LCEE)
scalar LCEE_NEGATIVE_N = r(N)
quietly count if CP == 0 & !missing(CP)
scalar CP_ZERO_N = r(N)
quietly count if CP < 0 & !missing(CP)
scalar CP_NEGATIVE_N = r(N)
quietly count if LCEE_CI == 0 & !missing(LCEE_CI)
scalar LCEE_CI_ZERO_N = r(N)
quietly count if LCEE_CI < 0 & !missing(LCEE_CI)
scalar LCEE_CI_NEGATIVE_N = r(N)
assert LCEE_NEGATIVE_N == 0
assert CP_NEGATIVE_N == 0
assert LCEE_CI_NEGATIVE_N == 0

/*-------------------- 3. 构造预先固定的非GML动态LCT -------------------*/
display as result "===== 3. 构造非GML动态LCT（均按基期t记录） ====="

* LCEE/CI及CP/CO2均已在各自完整源面板先计算，再按基期键合并。
* 这避免仅因Cleaned终点行缺失而损失有效的forward变化，且不跨年份缺口。
foreach h in 1 3 5 {
    assert abs(LCT_LCEE_log`h' - 100*ln(1 + LCT_LCEE_cagr`h'/100)) < 1e-9 ///
        if !missing(LCT_LCEE_log`h', LCT_LCEE_cagr`h')
}

* 基期—终点时间恒等和未来窗口边界。
assert missing(LCT_LCEE_d1) if Year == 2023
assert missing(LCT_LCEE_d3) if Year > 2020
assert missing(LCT_LCEE_d5) if Year > 2018
assert missing(LCT_CP1_log) if Year == 2023
assert missing(LCT_CP3_annlog) if Year > 2020
assert missing(LCT_Tapio3_good) if Year > 2020
assert abs(LCT_CP1_log - 100*ln(1 + LCT_CP1_rg/100)) < 1e-9 ///
    if !missing(LCT_CP1_log, LCT_CP1_rg)
assert abs(LCT_CP3_annlog - 100*ln(1 + LCT_CP3_cagr/100)) < 1e-9 ///
    if !missing(LCT_CP3_annlog, LCT_CP3_cagr)

label variable LCT_LCEE_d1       "LCEE未来1年绝对年均变化"
label variable LCT_LCEE_d3       "LCEE未来3年绝对年均变化"
label variable LCT_LCEE_d5       "LCEE未来5年绝对年均变化"
label variable LCT_LCEE_cagr1    "LCEE未来1年年化增长率(%)"
label variable LCT_LCEE_cagr3    "LCEE未来3年年化增长率(%)"
label variable LCT_LCEE_cagr5    "LCEE未来5年年化增长率(%)"
label variable LCT_LCEE_log1     "LCEE未来1年年化对数增长率(%)"
label variable LCT_LCEE_log3     "LCEE未来3年年化对数增长率(%)"
label variable LCT_LCEE_log5     "LCEE未来5年年化对数增长率(%)"
label variable LCT_LCEE_log3_nonoverlap "LCEE三年年化对数增长率(非重叠)"
label variable LCT_CI_d1         "碳纳入NDDF分数未来1年绝对变化"
label variable LCT_CI_d3         "碳纳入NDDF分数未来3年绝对年均变化"
label variable LCT_CI_d5         "碳纳入NDDF分数未来5年绝对年均变化"
label variable LCT_CI_log1       "碳纳入NDDF分数未来1年对数增长率(%)"
label variable LCT_CI_log3       "碳纳入NDDF分数未来3年年化对数增长率(%)"
label variable LCT_CI_log5       "碳纳入NDDF分数未来5年年化对数增长率(%)"
label variable LCT_CP1_log       "碳生产率未来1年对数增长率(%)"
label variable LCT_CP3_annlog    "碳生产率未来3年年化对数增长率(%)"
label variable LCT_CP1_rg        "碳生产率未来1年相对增长率(%)"
label variable LCT_CP3_cagr      "碳生产率未来3年复合年增长率(%)"
label variable LCT_CP3_log_nonoverlap "碳生产率三年年化对数增长率(非重叠)"
label variable LCT_CO2_1          "未来1年绝对减排速度(%)"
label variable LCT_CO2_3          "未来3年年化绝对减排速度(%)"
label variable LCT_CP1_positive  "碳生产率未来1年是否改善"
label variable LCT_Tapio3_good   "未来3年Tapio有利脱钩"
label variable LCT_AD3           "未来3年绝对脱钩"

global lcee_outcomes "LCT_LCEE_log1 LCT_LCEE_log3 LCT_LCEE_log5 LCT_LCEE_d1 LCT_LCEE_d3 LCT_LCEE_d5 LCT_LCEE_cagr1 LCT_LCEE_cagr3 LCT_LCEE_cagr5 LCT_LCEE_log3_nonoverlap"
global ci_outcomes "LCT_CI_log1 LCT_CI_log3 LCT_CI_log5 LCT_CI_d1 LCT_CI_d3 LCT_CI_d5"
global cp_outcomes "LCT_CP1_log LCT_CP3_annlog LCT_CP1_rg LCT_CP3_cagr LCT_CP1_positive LCT_CP3_log_nonoverlap"
global co2_outcomes "LCT_CO2_1 LCT_CO2_3"
global decouple_outcomes "LCT_Tapio3_good LCT_AD3"
global outcomes "$lcee_outcomes $ci_outcomes $cp_outcomes $co2_outcomes $decouple_outcomes"
global primary_outcomes "LCT_LCEE_log1 LCT_LCEE_log3 LCT_LCEE_log5 LCT_CP1_log LCT_CP3_annlog LCT_CO2_1 LCT_CO2_3"

/*-------------------- 4. 覆盖、异常与变量说明 -------------------------*/
display as result "===== 4. 覆盖和异常审计 ====="
tempname qah
postfile `qah' str28 outcome double N cities year_min year_max mean sd min ///
    p1 p50 p99 max zero_n positive_share using "$out/非GML动态LCT_指标审计.dta", replace

foreach y of global outcomes {
    quietly summarize `y', detail
    local N = r(N)
    local mean = r(mean)
    local sd = r(sd)
    local min = r(min)
    local p1 = r(p1)
    local p50 = r(p50)
    local p99 = r(p99)
    local max = r(max)
    quietly egen byte __tag = tag(city_id) if !missing(`y')
    quietly count if __tag
    local cities = r(N)
    drop __tag
    quietly summarize Year if !missing(`y'), meanonly
    local ymin = r(min)
    local ymax = r(max)
    quietly count if `y' == 0 & !missing(`y')
    local zero = r(N)
    quietly count if `y' > 0 & !missing(`y')
    local pos = r(N) / `N'
    post `qah' ("`y'") (`N') (`cities') (`ymin') (`ymax') (`mean') (`sd') ///
        (`min') (`p1') (`p50') (`p99') (`max') (`zero') (`pos')
}
postclose `qah'

preserve
clear
input str28 outcome str18 family str90 formula str16 timing str20 role str16 primary_family
"LCT_LCEE_log1"    "LCEE状态变化" "100*[lnLCEE(t+1)-lnLCEE(t)]"              "基期t到t+1" "主口径"       "lcee_log"
"LCT_LCEE_log3"    "LCEE状态变化" "100/3*[lnLCEE(t+3)-lnLCEE(t)]"            "基期t到t+3" "主口径"       "lcee_log"
"LCT_LCEE_log5"    "LCEE状态变化" "100/5*[lnLCEE(t+5)-lnLCEE(t)]"            "基期t到t+5" "主口径"       "lcee_log"
"LCT_LCEE_d1"      "LCEE状态变化" "[LCEE(t+1)-LCEE(t)]/1"                    "基期t到t+1" "绝对变化敏感性" ""
"LCT_LCEE_d3"      "LCEE状态变化" "[LCEE(t+3)-LCEE(t)]/3"                    "基期t到t+3" "绝对变化敏感性" ""
"LCT_LCEE_d5"      "LCEE状态变化" "[LCEE(t+5)-LCEE(t)]/5"                    "基期t到t+5" "绝对变化敏感性" ""
"LCT_LCEE_cagr1"   "LCEE状态变化" "100*{[LCEE(t+1)/LCEE(t)]-1}"              "基期t到t+1" "百分比敏感性" ""
"LCT_LCEE_cagr3"   "LCEE状态变化" "100*{[LCEE(t+3)/LCEE(t)]^(1/3)-1}"        "基期t到t+3" "百分比敏感性" ""
"LCT_LCEE_cagr5"   "LCEE状态变化" "100*{[LCEE(t+5)/LCEE(t)]^(1/5)-1}"        "基期t到t+5" "百分比敏感性" ""
"LCT_LCEE_log3_nonoverlap" "LCEE状态变化" "LCT_LCEE_log3，仅2012/2015/2018基期" "非重叠t到t+3" "窗口敏感性" ""
"LCT_CI_log1"      "碳纳入NDDF变化" "100*[lnLCEE_CI(t+1)-lnLCEE_CI(t)]"        "基期t到t+1" "审计敏感性" "ci_log"
"LCT_CI_log3"      "碳纳入NDDF变化" "100/3*[lnLCEE_CI(t+3)-lnLCEE_CI(t)]"      "基期t到t+3" "审计敏感性" "ci_log"
"LCT_CI_log5"      "碳纳入NDDF变化" "100/5*[lnLCEE_CI(t+5)-lnLCEE_CI(t)]"      "基期t到t+5" "审计敏感性" "ci_log"
"LCT_CI_d1"        "碳纳入NDDF变化" "[LCEE_CI(t+1)-LCEE_CI(t)]/1"              "基期t到t+1" "绝对变化敏感性" ""
"LCT_CI_d3"        "碳纳入NDDF变化" "[LCEE_CI(t+3)-LCEE_CI(t)]/3"              "基期t到t+3" "绝对变化敏感性" ""
"LCT_CI_d5"        "碳纳入NDDF变化" "[LCEE_CI(t+5)-LCEE_CI(t)]/5"              "基期t到t+5" "绝对变化敏感性" ""
"LCT_CP1_log"      "碳生产率变化" "100*[lnCP(t+1)-lnCP(t)], CP=RGDP/CO2"     "基期t到t+1" "主口径"       "cp_log"
"LCT_CP3_annlog"   "碳生产率变化" "100/3*[lnCP(t+3)-lnCP(t)]"                "基期t到t+3" "主口径"       "cp_log"
"LCT_CP1_rg"       "碳生产率变化" "100*[CP(t+1)/CP(t)-1]"                    "基期t到t+1" "百分比敏感性" ""
"LCT_CP3_cagr"     "碳生产率变化" "100*{[CP(t+3)/CP(t)]^(1/3)-1}"            "基期t到t+3" "百分比敏感性" ""
"LCT_CP1_positive" "改善二分法"   "1[CP(t+1)>CP(t)]"                         "基期t到t+1" "阈值敏感性"   ""
"LCT_CP3_log_nonoverlap" "碳生产率变化" "LCT_CP3_annlog，仅2012/2015/2018基期" "非重叠t到t+3" "窗口敏感性" ""
"LCT_CO2_1"        "绝对减排"     "-100*[lnCO2(t+1)-lnCO2(t)]"               "基期t到t+1" "主口径"       "co2_reduction"
"LCT_CO2_3"        "绝对减排"     "-100/3*[lnCO2(t+3)-lnCO2(t)]"             "基期t到t+3" "主口径"       "co2_reduction"
"LCT_Tapio3_good"  "脱钩二分法"   "1[gRGDP>0且gCO2<0.8*gRGDP]"              "基期t到t+3" "诊断"         "decoupling"
"LCT_AD3"          "脱钩二分法"   "1[gRGDP>0且gCO2<=0]"                     "基期t到t+3" "诊断"         "decoupling"
end
save "$out/非GML动态LCT_变量说明.dta", replace
export delimited using "$out/非GML动态LCT_变量说明.csv", replace
restore

* 记录近零三年GDP增速，提示Tapio分类边界敏感性，不进行任意剔除。
quietly count if abs(__gRGDP3) < 0.01 & !missing(__gRGDP3, __gCO23)
scalar TAPIO_GDP_GROWTH_ABS_LT1PCT_N = r(N)
quietly count if !missing(__gRGDP3, __gCO23)
scalar TAPIO_VALID_N = r(N)

generate double GFxGFP = GF * GFP
generate double GFnoInv_GFP = GF_noInvest * GFP
order Provname Cityname Year city_id $outcomes LCEE CP RGDP CO2 GF GFP GFxGFP ///
    GF_noInvest GFnoInv_GFP
sort city_id Year
compress
save "$out/非GML动态LCT_测算与实证面板.dta", replace
export delimited using "$out/非GML动态LCT_测算与实证面板.csv", replace

/*-------------------- 5. 全样本分层回归 -------------------------------*/
display as result "===== 5. M1/M2/M3全样本：主效应与调节效应 ====="
global partial4 "GDP_growth lnFDI Ind3_ratio fin"

tempname resh margh
postfile `resh' str28 outcome str14 family str16 primary_family str14 role ///
    str16 gf_version str8 stage str28 specification str12 model str16 effect double b se t p ///
    ci_low ci_high N cities r2_within year_min year_max using ///
    "$out/非GML动态LCT_全部模型_完整精度.dta", replace
global RESH "`resh'"
postfile `margh' str16 gf_version str28 outcome str16 primary_family str8 support double ///
    GFP_value marginal_b se p ci_low ci_high N cities using ///
    "$out/非GML动态LCT_调节边际效应_完整精度.dta", replace
global MARGH "`margh'"

capture program drop fit_pair
program define fit_pair
    args y family pf role stage spec controls estmain estmod domarg

    quietly xtreg `y' GF `controls' i.Year, fe vce(cluster city_id)
    if `"`estmain'"' != "" {
        eststo `estmain'
        estadd local city_fe "Yes"
        estadd local year_fe "Yes"
    }
    local b = _b[GF]
    local se = _se[GF]
    local t = `b' / `se'
    local p = 2 * ttail(e(df_r), abs(`t'))
    local cv = invttail(e(df_r), 0.025)
    quietly summarize Year if e(sample), meanonly
    post $RESH ("`y'") ("`family'") ("`pf'") ("`role'") ("GF_frozen4") ("`stage'") ///
        ("`spec'") ("main") ("GF") (`b') (`se') (`t') (`p') ///
        (`b' - `cv'*`se') (`b' + `cv'*`se') (e(N)) (e(N_g)) (e(r2_w)) ///
        (r(min)) (r(max))

    quietly xtreg `y' GF GFP GFxGFP `controls' i.Year, fe vce(cluster city_id)
    if `"`estmod'"' != "" {
        eststo `estmod'
        estadd local city_fe "Yes"
        estadd local year_fe "Yes"
    }
    local modN = e(N)
    local modcities = e(N_g)
    foreach x in GF GFP GFxGFP {
        local b = _b[`x']
        local se = _se[`x']
        local t = `b' / `se'
        local p = 2 * ttail(e(df_r), abs(`t'))
        local cv = invttail(e(df_r), 0.025)
        quietly summarize Year if e(sample), meanonly
        post $RESH ("`y'") ("`family'") ("`pf'") ("`role'") ("GF_frozen4") ("`stage'") ///
            ("`spec'") ("moderation") ("`x'") (`b') (`se') (`t') (`p') ///
            (`b' - `cv'*`se') (`b' + `cv'*`se') (e(N)) (e(N_g)) (e(r2_w)) ///
            (r(min)) (r(max))
    }

    if "`domarg'" == "yes" {
        quietly summarize GFP if e(sample), detail
        local z0 = 0
        local z75 = r(p75)
        local z90 = r(p90)
        local z95 = r(p95)
        foreach s in z0 z75 z90 z95 {
            local z = ``s''
            quietly lincom GF + `z' * GFxGFP
            post $MARGH ("GF_frozen4") ("`y'") ("`pf'") ("`s'") (`z') ///
                (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) ///
                (`modN') (`modcities')
        }
    }
end

capture program drop fit_altgf
program define fit_altgf
    args y family pf controls spec

    quietly xtreg `y' GF_noInvest `controls' i.Year, fe vce(cluster city_id)
    local b = _b[GF_noInvest]
    local se = _se[GF_noInvest]
    local t = `b' / `se'
    local p = 2 * ttail(e(df_r), abs(`t'))
    local cv = invttail(e(df_r), 0.025)
    quietly summarize Year if e(sample), meanonly
    post $RESH ("`y'") ("`family'") ("`pf'") ("primary") ///
        ("GF_noInvest_e001") ("M3") ("`spec'") ("main") ("GF_noInvest") ///
        (`b') (`se') (`t') (`p') (`b' - `cv'*`se') (`b' + `cv'*`se') ///
        (e(N)) (e(N_g)) (e(r2_w)) (r(min)) (r(max))

    quietly xtreg `y' GF_noInvest GFP GFnoInv_GFP `controls' i.Year, ///
        fe vce(cluster city_id)
    local modN = e(N)
    local modcities = e(N_g)
    foreach x in GF_noInvest GFP GFnoInv_GFP {
        local b = _b[`x']
        local se = _se[`x']
        local t = `b' / `se'
        local p = 2 * ttail(e(df_r), abs(`t'))
        local cv = invttail(e(df_r), 0.025)
        quietly summarize Year if e(sample), meanonly
        post $RESH ("`y'") ("`family'") ("`pf'") ("primary") ///
            ("GF_noInvest_e001") ("M3") ("`spec'") ("moderation") ("`x'") ///
            (`b') (`se') (`t') (`p') (`b' - `cv'*`se') (`b' + `cv'*`se') ///
            (e(N)) (e(N_g)) (e(r2_w)) (r(min)) (r(max))
    }

    quietly summarize GFP if e(sample), detail
    local z0 = 0
    local z75 = r(p75)
    local z90 = r(p90)
    local z95 = r(p95)
    foreach s in z0 z75 z90 z95 {
        local z = ``s''
        quietly lincom GF_noInvest + `z' * GFnoInv_GFP
        post $MARGH ("GF_noInvest_e001") ("`y'") ("`pf'") ("`s'") (`z') ///
            (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) ///
            (`modN') (`modcities')
    }
end

eststo clear
local primary_index = 0
local primary_main ""
local primary_mod ""

foreach y of global outcomes {
    local family ""
    if strpos(" $lcee_outcomes ", " `y' ") local family "lcee"
    if strpos(" $ci_outcomes ", " `y' ") local family "ci"
    if strpos(" $cp_outcomes ", " `y' ") local family "cp"
    if strpos(" $co2_outcomes ", " `y' ") local family "co2"
    if strpos(" $decouple_outcomes ", " `y' ") local family "decoupling"

    local pf ""
    local role "sensitivity"
    if inlist("`y'", "LCT_LCEE_log1", "LCT_LCEE_log3", "LCT_LCEE_log5") {
        local pf "lcee_log"
        local role "primary"
    }
    if inlist("`y'", "LCT_CP1_log", "LCT_CP3_annlog") {
        local pf "cp_log"
        local role "primary"
    }
    if inlist("`y'", "LCT_CO2_1", "LCT_CO2_3") {
        local pf "co2_reduction"
        local role "primary"
    }
    if inlist("`y'", "LCT_CI_log1", "LCT_CI_log3", "LCT_CI_log5") {
        local pf "ci_log"
        local role "audit"
    }
    if inlist("`y'", "LCT_Tapio3_good", "LCT_AD3") {
        local pf "decoupling"
        local role "diagnostic"
    }

    * Primary完整跑M1/M2；敏感性只跑M3，避免无关规格膨胀。
    if "`role'" == "primary" {
        fit_pair "`y'" "`family'" "`pf'" "`role'" "M1" "M1_none" "" "" "" "no"
        fit_pair "`y'" "`family'" "`pf'" "`role'" "M2" "M2_partial4" "$partial4" "" "" "no"
    }

    * M3适宜控制：CP和脱钩不机械控制其GDP构成项；其他指标使用完整八项。
    local m3controls "$controls_full8"
    local m3spec "M3_preferred_full8"
    if inlist("`family'", "cp", "decoupling") {
        local m3controls "$controls_nogdp"
        local m3spec "M3_preferred_noGDP7"
    }

    local estmain ""
    local estmod ""
    local domarg "no"
    if "`role'" == "primary" {
        local ++primary_index
        local estmain "PMAIN`primary_index'"
        local estmod "PMOD`primary_index'"
        local primary_main "`primary_main' `estmain'"
        local primary_mod "`primary_mod' `estmod'"
        local domarg "yes"
    }
    if "`role'" == "audit" local domarg "yes"
    fit_pair "`y'" "`family'" "`pf'" "`role'" "M3" "`m3spec'" "`m3controls'" ///
        "`estmain'" "`estmod'" "`domarg'"

    * CP和脱钩另报原八项控制可比规格；不替代适宜控制主规格。
    if inlist("`family'", "cp", "decoupling") {
        fit_pair "`y'" "`family'" "`pf'" "`role'" "M3" "M3_full8_comparable" ///
            "$controls_full8" "" "" "no"
    }
}

* 仅对七个连续primary追加剔除财政投入GF敏感性，epsilon固定为0.001。
foreach y of global primary_outcomes {
    local family "lcee"
    local pf "lcee_log"
    local ctl "$controls_full8"
    local spec "M3_noInvest_preferred_full8"
    if inlist("`y'", "LCT_CP1_log", "LCT_CP3_annlog") {
        local family "cp"
        local pf "cp_log"
        local ctl "$controls_nogdp"
        local spec "M3_noInvest_preferred_noGDP7"
    }
    if inlist("`y'", "LCT_CO2_1", "LCT_CO2_3") {
        local family "co2"
        local pf "co2_reduction"
    }
    fit_altgf "`y'" "`family'" "`pf'" "`ctl'" "`spec'"
}
postclose `resh'
postclose `margh'
macro drop RESH MARGH

* LCEE-log1/3/5在各自实际支持0-P95上的GF边际效应曲线（不按显著性筛选）。
tempname ploth
postfile `ploth' str16 outcome double GFP_value marginal_b ci_low ci_high ///
    using "$out/LCEE_log1_3_5_GF边际效应曲线.dta", replace
local horizons "1 3 5"
forvalues k = 1/3 {
    local h : word `k' of `horizons'
    estimates restore PMOD`k'
    quietly summarize GFP if e(sample), detail
    local top = r(p95)
    forvalues j = 0/100 {
        local z = `top' * `j' / 100
        quietly lincom GF + `z' * GFxGFP
        post `ploth' ("LCEE_log`h'") (`z') (r(estimate)) (r(lb)) (r(ub))
    }
}
postclose `ploth'
preserve
use "$out/LCEE_log1_3_5_GF边际效应曲线.dta", clear
export delimited using "$out/LCEE_log1_3_5_GF边际效应曲线.csv", replace
forvalues k = 1/3 {
    local h : word `k' of `horizons'
    twoway ///
        (rarea ci_low ci_high GFP_value if outcome == "LCEE_log`h'", ///
            color(navy%18) lcolor(none)) ///
        (line marginal_b GFP_value if outcome == "LCEE_log`h'", ///
            lcolor(navy) lwidth(medthick)), ///
        yline(0, lcolor(gs8) lpattern(dash)) ///
        xtitle("GFP（0至样本P95）") ///
        ytitle("GF边际效应") ///
        title("LCEE未来`h'年年化对数增长") ///
        legend(off) graphregion(color(white)) name(g`k', replace)
}
graph combine g1 g2 g3, cols(1) xcommon graphregion(color(white)) ///
    title("GF对LCEE动态变化的边际效应（95%置信区间）") name(g_lcee, replace)
graph export "$out/LCEE_log1_3_5_GF边际效应.png", replace width(2400)
graph export "$out/LCEE_log1_3_5_GF边际效应.pdf", replace
restore

* 精简RTF只列七个连续primary的M3适宜控制；完整模型全部保留在DTA/CSV。
esttab `primary_main' using "$out/非GML动态LCT_primary_M3主效应.rtf", replace ///
    keep(GF) b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, fmt(%9.0f %9.4f %s %s) ///
        labels("观测值" "R-squared(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("LCEE-log1" "LCEE-log3" "LCEE-log5" "CP-log1" "CP-log3" "CO2-red1" "CO2-red3") ///
    title("非GML动态LCT：primary GF主效应（M3适宜控制）") ///
    addnotes("GF为冻结四指标版本（含GreenInvest）" ///
             "CP规格不控制GDP_growth；其他规格使用原八项控制" ///
             "括号内为城市聚类稳健标准误") compress nogaps

esttab `primary_mod' using "$out/非GML动态LCT_primary_M3调节效应.rtf", replace ///
    keep(GF GFP GFxGFP) b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, fmt(%9.0f %9.4f %s %s) ///
        labels("观测值" "R-squared(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("LCEE-log1" "LCEE-log3" "LCEE-log5" "CP-log1" "CP-log3" "CO2-red1" "CO2-red3") ///
    title("非GML动态LCT：primary GF与GFP调节效应（M3适宜控制）") ///
    addnotes("交互项为GF乘GFP，并同时纳入GF和GFP主项" ///
             "CP规格不控制GDP_growth；其他规格使用原八项控制" ///
             "括号内为城市聚类稳健标准误") compress nogaps

/*-------------------- 6. Primary家族BH与四位小数输出 ------------------*/
use "$out/非GML动态LCT_全部模型_完整精度.dta", clear
generate byte core_test = inlist(role, "primary", "audit") & stage == "M3" & ///
    (strpos(specification, "M3_preferred") == 1 | ///
     strpos(specification, "M3_noInvest_preferred") == 1) & ///
    ((model == "main" & inlist(effect, "GF", "GF_noInvest")) | ///
     (model == "moderation" & inlist(effect, "GFxGFP", "GFnoInv_GFP")))

preserve
keep if core_test
sort gf_version primary_family model effect p
by gf_version primary_family model effect: generate int bh_rank = _n
by gf_version primary_family model effect: generate int bh_m = _N
generate double q_raw = min(1, p * bh_m / bh_rank)
gsort gf_version primary_family model effect -bh_rank
by gf_version primary_family model effect: generate double q_bh = q_raw
by gf_version primary_family model effect: replace q_bh = min(q_bh, q_bh[_n-1]) if _n > 1
keep outcome gf_version stage specification model effect q_bh bh_rank bh_m
tempfile qvals
save `qvals', replace
restore
merge 1:1 outcome gf_version stage specification model effect using `qvals', nogen
sort outcome gf_version stage specification model effect
save "$out/非GML动态LCT_全部模型_完整精度.dta", replace

preserve
foreach v in b se t p ci_low ci_high r2_within q_bh {
    tostring `v', generate(__`v') format(%12.4f) force
    drop `v'
    rename __`v' `v'
}
export delimited using "$out/非GML动态LCT_全部模型_四位小数.csv", replace
restore

use "$out/非GML动态LCT_调节边际效应_完整精度.dta", clear
sort outcome support
save "$out/非GML动态LCT_调节边际效应_完整精度.dta", replace
preserve
foreach v in GFP_value marginal_b se p ci_low ci_high {
    tostring `v', generate(__`v') format(%12.4f) force
    drop `v'
    rename __`v' `v'
}
export delimited using "$out/非GML动态LCT_调节边际效应_四位小数.csv", replace
restore

use "$out/非GML动态LCT_指标审计.dta", clear
sort outcome
save "$out/非GML动态LCT_指标审计.dta", replace
preserve
foreach v in mean sd min p1 p50 p99 max positive_share {
    tostring `v', generate(__`v') format(%12.4f) force
    drop `v'
    rename __`v' `v'
}
export delimited using "$out/非GML动态LCT_指标审计_四位小数.csv", replace
restore

display as result _n "===== 7. 验收摘要 ====="
display as result "LCEE零值数 = " %12.0f LCEE_ZERO_N
display as result "LCEE负值数 = " %12.0f LCEE_NEGATIVE_N
display as result "CP零值数 = " %12.0f CP_ZERO_N
display as result "CP负值数 = " %12.0f CP_NEGATIVE_N
display as result "CP恒等式最大相对误差 = " %12.4e CP_IDENTITY_MAX_RELERR
display as result "Cleaned LCEE与NDDF源表最大绝对差 = " %12.4e LCEE_SOURCE_MAXDIFF
display as result "NDDF源表LCEE公式最大舍入差 = " %12.4e LCEE_FORMULA_MAXDIFF
display as result "LCEE=1且beta_C>0观测 = " %12.0f LCEE_ONE_WITH_POS_BETAC_N
display as result "LCEE=1样本beta_C最大值 = " %12.6f LCEE_ONE_BETAC_MAX
display as result "beta_Y命中上限1观测 = " %12.0f BETAY_UPPER_BOUND_N
display as result "LCEE_CI源表范围 = [" %9.6f LCEE_CI_MIN_SOURCE ", " %9.6f LCEE_CI_MAX_SOURCE "]"
display as result "冻结GF最大差 = " %12.4e GF_FROZEN_MAXDIFF
display as result "Tapio有效观测 = " %12.0f TAPIO_VALID_N
display as result "其中三年GDP绝对增速<1%的观测 = " %12.0f TAPIO_GDP_GROWTH_ABS_LT1PCT_N
display as result "输出目录：$out"

log close nongml
