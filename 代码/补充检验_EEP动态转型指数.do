/*==============================================================================
  补充检验：基于NDDF-EEP的低碳转型动态指数
  ──────────────────────────────────────────────────────────────────────────────
  指标构造：
  (1) EEP反映城市在低碳约束下相对生产前沿的静态效率水平；
  (2) 为体现“转型”的动态过程，以城市自身2012年EEP为基期，构造：

      LCTD_it = EEP_it / EEP_i,2012
      lnLCTD_it = ln(LCTD_it)

  其中，LCTD=1表示与2012年低碳转型水平相同；LCTD>1表示相对基期改善；
  lnLCTD便于解释为相对基期的累计对数改善幅度。

  被解释变量：LCTD、lnLCTD
  核心解释变量：GF
  控制变量：GDP_growth lnFDI Solid_rate lnWater Ind3_ratio
            Pop_growth Waste_rate fin
  固定效应：城市FE + 年份FE
  标准误：城市层面聚类稳健标准误
==============================================================================*/

clear all
set more off
set matsize 10000
set maxvar 10000

* ============================== 路径设置 ==============================
global data_path "/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx"
global output_path "/Users/feiyang/Desktop/实证研究/"

log using "$output_path/补充检验_EEP动态转型指数.log", replace

* ============================== 导入数据 ==============================
import excel "$data_path", firstrow clear
encode Cityname, gen(city_id)
xtset city_id Year

* ============================== 变量定义 ==============================
global x_core   "GF"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

* ============================== 构造低碳转型动态指数 ==============================
egen EEP_2012 = max(cond(Year == 2012, EEP, .)), by(city_id)
label var EEP_2012 "城市2012年EEP基期值"

gen LCTD = EEP / EEP_2012 if EEP_2012 > 0 & !missing(EEP)
label var LCTD "低碳转型动态指数(2012=1)"

gen lnLCTD = ln(LCTD) if LCTD > 0
label var lnLCTD "低碳转型动态指数对数"

gen LCTD_gap = EEP - EEP_2012 if !missing(EEP_2012, EEP)
label var LCTD_gap "EEP相对2012年累计变化"

display as result _n "低碳转型动态指数构造完成："
count if !missing(EEP)
display as text "EEP 原始有效观测值 = " r(N)
count if Year == 2012 & !missing(EEP)
display as text "具备2012年EEP基期值的城市数 = " r(N)
count if !missing(LCTD)
display as text "LCTD 有效观测值 = " r(N)
sum EEP LCTD lnLCTD LCTD_gap

preserve
keep Provname Cityname Year EEP EEP_2012 LCTD lnLCTD LCTD_gap GF GFP
sort Cityname Year
export delimited using "$output_path/低碳转型动态指数_测算结果.csv", replace
restore

* ==============================================================================
*  第一部分：GF 对低碳转型动态指数 LCTD 的影响
* ==============================================================================

display as result _n(2) "========================================"
display as result "第一部分：GF 对 LCTD 的影响"
display as result "========================================"

eststo clear

* ── 模型1：无控制变量 ──
eststo LCTD_M1: xtreg LCTD $x_core i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

* ── 模型2：经济与环境控制 ──
eststo LCTD_M2: xtreg LCTD $x_core GDP_growth lnFDI Ind3_ratio fin i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

* ── 模型3：全控制变量 ──
eststo LCTD_M3: xtreg LCTD $x_core $controls i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

display as text _n "LCTD 模型3（全控制）：GF 系数 = " %9.4f _b[$x_core] ///
    "  p值 = " %6.4f 2*ttail(e(df_r), abs(_b[$x_core]/_se[$x_core])) ///
    "  R²_within = " %6.4f e(r2_w)

* ==============================================================================
*  第二部分：GF 对低碳转型动态指数对数 lnLCTD 的影响
* ==============================================================================

display as result _n(2) "========================================"
display as result "第二部分：GF 对 lnLCTD 的影响"
display as result "========================================"

* ── 模型1：无控制变量 ──
eststo LN_M1: xtreg lnLCTD $x_core i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

* ── 模型2：经济与环境控制 ──
eststo LN_M2: xtreg lnLCTD $x_core GDP_growth lnFDI Ind3_ratio fin i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

* ── 模型3：全控制变量 ──
eststo LN_M3: xtreg lnLCTD $x_core $controls i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

display as text _n "lnLCTD 模型3（全控制）：GF 系数 = " %9.4f _b[$x_core] ///
    "  p值 = " %6.4f 2*ttail(e(df_r), abs(_b[$x_core]/_se[$x_core])) ///
    "  R²_within = " %6.4f e(r2_w)

* ============================== 输出回归表格 ==============================
esttab LCTD_M1 LCTD_M2 LCTD_M3 LN_M1 LN_M2 LN_M3 using "$output_path/补充检验_EEP动态转型指数.rtf", ///
    replace ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, ///
        fmt(%9.0f %9.4f %s %s) ///
        labels("观测值" "R²(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("LCTD(1)" "LCTD(2)" "LCTD(3)" "lnLCTD(1)" "lnLCTD(2)" "lnLCTD(3)") ///
    title("补充检验：绿色金融对城市低碳转型动态指数的影响") ///
    addnotes("LCTD = EEP_it / EEP_i,2012，表示相对2012年基期的低碳转型累计改善" ///
             "lnLCTD = ln(LCTD)，便于解释为相对基期的累计对数改善幅度" ///
             "若 GF 系数显著为正，说明绿色金融能够促进城市低碳转型水平相对基期持续改善" ///
             "括号内为城市层面聚类稳健标准误" ///
             "*** p<0.01, ** p<0.05, * p<0.1") ///
    compress nogaps

esttab LCTD_M1 LCTD_M2 LCTD_M3 LN_M1 LN_M2 LN_M3 using "$output_path/补充检验_EEP动态转型指数.csv", ///
    replace b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, fmt(%9.0f %9.4f %s %s) ///
    labels("N" "R2_within" "City_FE" "Year_FE")) ///
    mtitles("LCTD_M1" "LCTD_M2" "LCTD_M3" "lnLCTD_M1" "lnLCTD_M2" "lnLCTD_M3") ///
    compress nogaps plain

display as result _n(2) "========================================"
display as result "补充检验全部完成"
display as result "========================================"
display as result "输出文件："
display as result "  1. $output_path/低碳转型动态指数_测算结果.csv"
display as result "  2. $output_path/补充检验_EEP动态转型指数.rtf"
display as result "  3. $output_path/补充检验_EEP动态转型指数.csv"

log close
