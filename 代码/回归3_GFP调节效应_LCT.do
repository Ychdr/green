/*==============================================================================
  双向固定效应回归（三）：绿色金融政策(GFP)对GF影响LCT的调节效应
  ──────────────────────────────────────────────────────────────────────────────
  被解释变量：LCT = 原LCEE从t年至t+3年的三年复合年化增长率(%)

  模型设定：
    LCT = α + β1·GF + β2·GFP + β3·GF×GFP
          + Controls + CityFE + YearFE + ε

  GF和GFP在LCT非缺失样本内均值中心化；交互项为GF_c×GFP_c。
  固定效应：城市FE + 年份FE
  标准误：城市层面聚类稳健标准误
==============================================================================*/

version 18.0
clear all
set more off
set matsize 10000
set maxvar 10000

* ============================== 路径设置 ==============================
global data_path   "/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx"
global lcee_path   "/Users/feiyang/Desktop/数据低碳转型/城市低碳转型效率NDDF.xlsx"
global output_path "/Users/feiyang/Desktop/实证研究"

capture log close _all
log using "$output_path/回归3_GFP调节效应_LCT.log", replace text

confirm file "$data_path"
confirm file "$lcee_path"
which xtreg
which esttab

* ======================== 使用原LCEE计算LCT ==========================
import excel "$lcee_path", sheet("Sheet1") firstrow clear

isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
quietly count
assert r(N) == 3480

egen long __source_city = group(Provname Cityname)
bysort __source_city (Year): assert _N == 12
xtset __source_city Year

confirm numeric variable EEP
assert EEP > 0 & EEP < .
capture confirm string variable status
if !_rc assert status == "Optimal"

rename EEP LCEE_source
generate double LCT = 100*((F3.LCEE_source/LCEE_source)^(1/3)-1) ///
    if LCEE_source > 0 & F3.LCEE_source > 0
label variable LCT "LCEE三年复合年化增长率(%)"

assert !missing(LCT) if Year <= 2020
assert missing(LCT) if Year > 2020
quietly count if !missing(LCT)
assert r(N) == 2610

keep Provname Cityname Year LCEE_source LCT
tempfile lct_source
save `lct_source', replace

* ============================== 导入实证数据 ==========================
import excel "$data_path", sheet("Sheet1") firstrow clear
isid Provname Cityname Year

* Cleaned中应不存在LCT；如再次出现同名变量则停止，避免静默覆盖。
confirm new variable LCT
capture drop LCEE_source
capture drop city_id
capture drop GF_c
capture drop GFP_c
capture drop GF_x_GFP

merge 1:1 Provname Cityname Year using `lct_source', ///
    keep(master match) generate(__merge_lct)
assert __merge_lct == 3
drop __merge_lct

confirm numeric variable LCEE
generate double __lcee_diff = abs(LCEE-LCEE_source)
quietly summarize __lcee_diff, meanonly
assert r(max) < 1e-12
drop __lcee_diff LCEE_source

egen long city_id = group(Provname Cityname), label
isid city_id Year
xtset city_id Year

* ============================== 变量定义 ==============================
global y        "LCT"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

foreach v in $y GF GFP $controls {
    confirm numeric variable `v'
}

* ============================== 均值中心化 ============================
* 只使用LCT、GF和GFP均非缺失的分析样本计算中心值。
quietly summarize GF if !missing($y, GF, GFP), meanonly
scalar mean_GF = r(mean)
quietly summarize GFP if !missing($y, GF, GFP), meanonly
scalar mean_GFP = r(mean)

display as text "GF  均值 = " %9.4f mean_GF
display as text "GFP 均值 = " %9.4f mean_GFP

generate double GF_c  = GF  - mean_GF
generate double GFP_c = GFP - mean_GFP
generate double GF_x_GFP = GF_c * GFP_c

label variable GF_c "GF（均值中心化）"
label variable GFP_c "GFP（均值中心化）"
label variable GF_x_GFP "GF_c×GFP_c"

* ============================== 回归分析 ==============================
eststo clear

* ── 模型1：仅主效应，无控制变量 ──
eststo M1: xtreg $y GF_c GFP_c i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd local interaction "No"

* ── 模型2：主效应 + 交互项，无控制变量 ──
eststo M2: xtreg $y GF_c GFP_c GF_x_GFP i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd local interaction "Yes"

* ── 模型3：仅主效应，全控制变量 ──
eststo M3: xtreg $y GF_c GFP_c $controls i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd local interaction "No"

* ── 模型4：主效应 + 交互项，全控制变量（核心模型）──
eststo M4: xtreg $y GF_c GFP_c GF_x_GFP $controls i.Year, ///
    fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd local interaction "Yes"

display as text _n(2) "================================================"
display as text "核心结果：模型4（全控制 + 交互项）"
display as text "================================================"
display as result "GF_c   系数 = " %9.4f _b[GF_c] ///
    "  p = " %6.4f 2*ttail(e(df_r), abs(_b[GF_c]/_se[GF_c]))
display as result "GFP_c  系数 = " %9.4f _b[GFP_c] ///
    "  p = " %6.4f 2*ttail(e(df_r), abs(_b[GFP_c]/_se[GFP_c]))
display as result "交互项 系数 = " %9.4f _b[GF_x_GFP] ///
    "  p = " %6.4f 2*ttail(e(df_r), abs(_b[GF_x_GFP]/_se[GF_x_GFP]))
display as result "R²_within = " %6.4f e(r2_w)

* ============================== 简单斜率分析 ==========================
* 采用模型4估计样本，并由lincom准确计算协方差和标准误。
quietly summarize GFP_c if e(sample)
local sd_gfp  = r(sd)
local gfp_high = `sd_gfp'
local gfp_low  = -`sd_gfp'

display as text _n(2) "================================================"
display as text "简单斜率分析"
display as text "================================================"
display as text _n "GFP = 均值+1SD 时，GF对LCT的边际效应："
lincom GF_c + GF_x_GFP * `gfp_high'

display as text _n "GFP = 均值-1SD 时，GF对LCT的边际效应："
lincom GF_c + GF_x_GFP * `gfp_low'

display as text _n "GFP = 均值 时，GF对LCT的边际效应："
lincom GF_c

* ============================== 输出回归表格 ==========================
esttab M1 M2 M3 M4 using "$output_path/回归3_GFP调节效应_LCT.rtf", ///
    replace ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w interaction city_fe year_fe, ///
        fmt(%9.0f %9.4f %s %s %s) ///
        labels("观测值" "R²(within)" "交互项" "城市固定效应" "年份固定效应")) ///
    mtitles("(1)" "(2)" "(3)" "(4)") ///
    title("绿色金融政策(GFP)对GF影响经济低碳转型(LCT)的调节效应") ///
    addnotes("LCT=100×[(LCEE(t+3)/LCEE(t))^(1/3)-1]" ///
             "GF和GFP在LCT分析样本内均值中心化" ///
             "交互项=GF_c×GFP_c" ///
             "括号内为城市层面聚类稳健标准误" ///
             "*** p<0.01, ** p<0.05, * p<0.1") ///
    compress nogaps

esttab M1 M2 M3 M4 using "$output_path/回归3_GFP调节效应_LCT.csv", ///
    replace b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w interaction city_fe year_fe, fmt(%9.0f %9.4f %s %s %s) ///
    labels("N" "R2_within" "Interaction" "City_FE" "Year_FE")) ///
    mtitles("M1" "M2" "M3" "M4") compress nogaps plain

display as result _n "回归3完成 → $output_path/回归3_GFP调节效应_LCT.rtf"
display as result "LCT_FORMULA = 100*((LCEE(t+3)/LCEE(t))^(1/3)-1)"
display as result "LCT_GFP_MODERATION_COMPLETED"

log close
