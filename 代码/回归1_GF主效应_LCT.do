/*==============================================================================
  双向固定效应回归（一）：绿色金融市场(GF)对经济低碳转型(LCT)的影响
  ──────────────────────────────────────────────────────────────────────────────
  被解释变量：LCT = 原LCEE从t年至t+3年的三年复合年化增长率(%)
  核心解释变量：GF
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
log using "$output_path/回归1_GF主效应_LCT.log", replace text

confirm file "$data_path"
confirm file "$lcee_path"
which xtreg
which esttab

* ======================== 使用原LCEE计算LCT ==========================
* 原LCEE在源表中名为EEP；必须在2012—2023年完整面板中取得t+3终点。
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

* LCT(t)衡量LCEE从t年至t+3年的复合年化增长率；正值表示效率改善。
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

merge 1:1 Provname Cityname Year using `lct_source', ///
    keep(master match) generate(__merge_lct)
assert __merge_lct == 3
drop __merge_lct

* 核验实证数据中的LCEE与原NDDF源表EEP逐值一致。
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
global x_core   "GF"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

foreach v in $y $x_core $controls {
    confirm numeric variable `v'
}

* ============================== 回归分析 ==============================
eststo clear

* ── 模型1：无控制变量 ──
eststo M1: xtreg $y $x_core i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

* ── 模型2：经济与环境控制 ──
eststo M2: xtreg $y $x_core GDP_growth lnFDI Ind3_ratio fin i.Year, ///
    fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

* ── 模型3：全控制变量 ──
eststo M3: xtreg $y $x_core $controls i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

display as text _n "模型3（全控制）：GF 系数 = " %9.4f _b[$x_core] ///
    "  p值 = " %6.4f 2*ttail(e(df_r), abs(_b[$x_core]/_se[$x_core])) ///
    "  R²_within = " %6.4f e(r2_w)

* ============================== 输出回归表格 ==========================
esttab M1 M2 M3 using "$output_path/回归1_GF主效应_LCT.rtf", ///
    replace ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, ///
        fmt(%9.0f %9.4f %s %s) ///
        labels("观测值" "R²(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("(1)" "(2)" "(3)") ///
    title("绿色金融市场(GF)对经济低碳转型(LCT)的影响") ///
    addnotes("LCT=100×[(LCEE(t+3)/LCEE(t))^(1/3)-1]" ///
             "括号内为城市层面聚类稳健标准误" ///
             "*** p<0.01, ** p<0.05, * p<0.1") ///
    compress nogaps

esttab M1 M2 M3 using "$output_path/回归1_GF主效应_LCT.csv", ///
    replace b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, fmt(%9.0f %9.4f %s %s) ///
    labels("N" "R2_within" "City_FE" "Year_FE")) ///
    mtitles("M1" "M2" "M3") compress nogaps plain

display as result _n "回归1完成 → $output_path/回归1_GF主效应_LCT.rtf"
display as result "LCT_FORMULA = 100*((LCEE(t+3)/LCEE(t))^(1/3)-1)"
display as result "LCT_GF_MAIN_COMPLETED"

log close
