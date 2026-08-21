/*==============================================================================
  稳健性检验：剔除四个直辖市后的LCT回归分析
  ──────────────────────────────────────────────────────────────────────────────
  剔除城市：北京市、上海市、天津市、重庆市

  被解释变量：LCT = 原LCEE从t年至t+3年的三年复合年化增长率(%)

  包含三个部分：
  (1) GF主效应（剔除直辖市）
  (2) GFP主效应（剔除直辖市）
  (3) GFP调节效应（剔除直辖市）

  控制变量：GDP_growth lnFDI Solid_rate lnWater Ind3_ratio
            Pop_growth Waste_rate fin
  固定效应：城市FE + 年份FE
  标准误：城市层面聚类稳健标准误

  注意：先在原LCEE完整面板（290城、2012—2023年）中计算LCT，
        再按基期城市—年份合并实证数据；Cleaned中不预留同名LCT。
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
log using "$output_path/稳健性_剔除直辖市_LCT.log", replace text

confirm file "$data_path"
confirm file "$lcee_path"
which xtreg
which esttab

* ======================== 使用原LCEE计算LCT ==========================
* 原LCEE在源表中名为EEP；必须在完整面板中取得t+3终点。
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

* 核验Cleaned中的LCEE与原NDDF源表EEP逐值一致。
confirm numeric variable LCEE
generate double __lcee_diff = abs(LCEE-LCEE_source)
quietly summarize __lcee_diff, meanonly
assert r(max) < 1e-12
drop __lcee_diff LCEE_source

* ============================== 剔除直辖市 ============================
quietly count if inlist(Cityname, "北京市", "上海市", "天津市", "重庆市")
assert r(N) == 48
drop if inlist(Cityname, "北京市", "上海市", "天津市", "重庆市")

quietly count if inlist(Cityname, "北京市", "上海市", "天津市", "重庆市")
assert r(N) == 0
display as result _n "剔除直辖市后数据观测值数量 = " _N

egen long city_id = group(Provname Cityname), label
isid city_id Year
xtset city_id Year

* ============================== 变量定义 ==============================
global y        "LCT"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

foreach v in $y GF GFP $controls {
    confirm numeric variable `v'
}

* ==============================================================================
*  第一部分：GF主效应（剔除直辖市）
* ==============================================================================

display as result _n(2) "========================================"
display as result "第一部分：GF主效应（剔除直辖市）"
display as result "========================================"

global x_core "GF"
eststo clear

eststo GF_M1: xtreg $y $x_core i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

eststo GF_M2: xtreg $y $x_core GDP_growth lnFDI Ind3_ratio fin i.Year, ///
    fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

eststo GF_M3: xtreg $y $x_core $controls i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

display as text _n "模型3（全控制）：GF 系数 = " %9.4f _b[$x_core] ///
    "  p值 = " %6.4f 2*ttail(e(df_r), abs(_b[$x_core]/_se[$x_core])) ///
    "  R²_within = " %6.4f e(r2_w)

esttab GF_M1 GF_M2 GF_M3 using ///
    "$output_path/稳健性_剔除直辖市_LCT_GF主效应.rtf", ///
    replace b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, ///
        fmt(%9.0f %9.4f %s %s) ///
        labels("观测值" "R²(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("(1)" "(2)" "(3)") ///
    title("稳健性检验：剔除直辖市后GF对经济低碳转型(LCT)的影响") ///
    addnotes("LCT=100×[(LCEE(t+3)/LCEE(t))^(1/3)-1]" ///
             "剔除城市：北京、上海、天津、重庆" ///
             "括号内为城市层面聚类稳健标准误" ///
             "*** p<0.01, ** p<0.05, * p<0.1") ///
    compress nogaps

esttab GF_M1 GF_M2 GF_M3 using ///
    "$output_path/稳健性_剔除直辖市_LCT_GF主效应.csv", ///
    replace b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, fmt(%9.0f %9.4f %s %s) ///
    labels("N" "R2_within" "City_FE" "Year_FE")) ///
    mtitles("M1" "M2" "M3") compress nogaps plain

* ==============================================================================
*  第二部分：GFP主效应（剔除直辖市）
* ==============================================================================

display as result _n(2) "========================================"
display as result "第二部分：GFP主效应（剔除直辖市）"
display as result "========================================"

global x_core "GFP"
eststo clear

eststo GFP_M1: xtreg $y $x_core i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

eststo GFP_M2: xtreg $y $x_core GDP_growth lnFDI Ind3_ratio fin i.Year, ///
    fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

eststo GFP_M3: xtreg $y $x_core $controls i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

display as text _n "模型3（全控制）：GFP 系数 = " %9.4f _b[$x_core] ///
    "  p值 = " %6.4f 2*ttail(e(df_r), abs(_b[$x_core]/_se[$x_core])) ///
    "  R²_within = " %6.4f e(r2_w)

esttab GFP_M1 GFP_M2 GFP_M3 using ///
    "$output_path/稳健性_剔除直辖市_LCT_GFP主效应.rtf", ///
    replace b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, ///
        fmt(%9.0f %9.4f %s %s) ///
        labels("观测值" "R²(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("(1)" "(2)" "(3)") ///
    title("稳健性检验：剔除直辖市后GFP对经济低碳转型(LCT)的影响") ///
    addnotes("LCT=100×[(LCEE(t+3)/LCEE(t))^(1/3)-1]" ///
             "剔除城市：北京、上海、天津、重庆" ///
             "括号内为城市层面聚类稳健标准误" ///
             "*** p<0.01, ** p<0.05, * p<0.1") ///
    compress nogaps

esttab GFP_M1 GFP_M2 GFP_M3 using ///
    "$output_path/稳健性_剔除直辖市_LCT_GFP主效应.csv", ///
    replace b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, fmt(%9.0f %9.4f %s %s) ///
    labels("N" "R2_within" "City_FE" "Year_FE")) ///
    mtitles("M1" "M2" "M3") compress nogaps plain

* ==============================================================================
*  第三部分：GFP调节效应（剔除直辖市）
* ==============================================================================

display as result _n(2) "========================================"
display as result "第三部分：GFP调节效应（剔除直辖市）"
display as result "========================================"

* 中心值只由当前稳健性样本中LCT、GF、GFP均非缺失的观测计算。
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

eststo clear

eststo INT_M1: xtreg $y GF_c GFP_c i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd local interaction "No"

eststo INT_M2: xtreg $y GF_c GFP_c GF_x_GFP i.Year, ///
    fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd local interaction "Yes"

eststo INT_M3: xtreg $y GF_c GFP_c $controls i.Year, ///
    fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd local interaction "No"

eststo INT_M4: xtreg $y GF_c GFP_c GF_x_GFP $controls i.Year, ///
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

* 简单斜率完全由lincom基于模型4的方差—协方差矩阵计算。
quietly summarize GFP_c if e(sample)
local sd_gfp   = r(sd)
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

esttab INT_M1 INT_M2 INT_M3 INT_M4 using ///
    "$output_path/稳健性_剔除直辖市_LCT_GFP调节效应.rtf", ///
    replace b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w interaction city_fe year_fe, ///
        fmt(%9.0f %9.4f %s %s %s) ///
        labels("观测值" "R²(within)" "交互项" "城市固定效应" "年份固定效应")) ///
    mtitles("(1)" "(2)" "(3)" "(4)") ///
    title("稳健性检验：剔除直辖市后GFP对GF与LCT关系的调节效应") ///
    addnotes("LCT=100×[(LCEE(t+3)/LCEE(t))^(1/3)-1]" ///
             "剔除城市：北京、上海、天津、重庆" ///
             "GF和GFP在LCT分析样本内均值中心化" ///
             "交互项=GF_c×GFP_c" ///
             "括号内为城市层面聚类稳健标准误" ///
             "*** p<0.01, ** p<0.05, * p<0.1") ///
    compress nogaps

esttab INT_M1 INT_M2 INT_M3 INT_M4 using ///
    "$output_path/稳健性_剔除直辖市_LCT_GFP调节效应.csv", ///
    replace b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w interaction city_fe year_fe, fmt(%9.0f %9.4f %s %s %s) ///
    labels("N" "R2_within" "Interaction" "City_FE" "Year_FE")) ///
    mtitles("M1" "M2" "M3" "M4") compress nogaps plain

display as result _n(2) "========================================"
display as result "稳健性检验（剔除直辖市，LCT）全部完成"
display as result "========================================"
display as result "LCT_FORMULA = 100*((LCEE(t+3)/LCEE(t))^(1/3)-1)"
display as result "LCT_DROP_MUNICIPALITIES_COMPLETED"

log close
