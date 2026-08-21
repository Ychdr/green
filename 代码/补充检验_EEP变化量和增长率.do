/*==============================================================================
  补充检验：绿色金融是否加快城市低碳转型进程
  ──────────────────────────────────────────────────────────────────────────────
  检验思路：
  (1) 使用 EEP 的一阶变化量 D_EEP = EEP_t - EEP_{t-1}
  (2) 使用 EEP 的增长率 Growth_EEP = (EEP_t - EEP_{t-1}) / EEP_{t-1} × 100

  被解释变量：D_EEP、Growth_EEP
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

log using "$output_path/补充检验_EEP变化量和增长率.log", replace

* ============================== 导入数据 ==============================
import excel "$data_path", firstrow clear
encode Cityname, gen(city_id)
xtset city_id Year

* ============================== 变量定义 ==============================
global x_core   "GF"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

* ============================== 构造低碳转型进程变量 ==============================
gen D_EEP = D.EEP
label var D_EEP "EEP一阶变化量"

gen Growth_EEP = (D.EEP / L.EEP) * 100 if L.EEP > 0 & !missing(L.EEP)
label var Growth_EEP "EEP增长率(%)"

display as result _n "低碳转型进程变量构造完成："
count if !missing(D_EEP)
display as text "D_EEP 有效观测值 = " r(N)
count if !missing(Growth_EEP)
display as text "Growth_EEP 有效观测值 = " r(N)

* ==============================================================================
*  第一部分：GF 对 EEP 一阶变化量的影响
* ==============================================================================

display as result _n(2) "========================================"
display as result "第一部分：GF 对 EEP 一阶变化量的影响"
display as result "========================================"

eststo clear

* ── 模型1：无控制变量 ──
eststo D_M1: xtreg D_EEP $x_core i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

* ── 模型2：经济与环境控制 ──
eststo D_M2: xtreg D_EEP $x_core GDP_growth lnFDI Ind3_ratio fin i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

* ── 模型3：全控制变量 ──
eststo D_M3: xtreg D_EEP $x_core $controls i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

display as text _n "D_EEP 模型3（全控制）：GF 系数 = " %9.4f _b[$x_core] ///
    "  p值 = " %6.4f 2*ttail(e(df_r), abs(_b[$x_core]/_se[$x_core])) ///
    "  R²_within = " %6.4f e(r2_w)

* ==============================================================================
*  第二部分：GF 对 EEP 增长率的影响
* ==============================================================================

display as result _n(2) "========================================"
display as result "第二部分：GF 对 EEP 增长率的影响"
display as result "========================================"

* ── 模型1：无控制变量 ──
eststo G_M1: xtreg Growth_EEP $x_core i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

* ── 模型2：经济与环境控制 ──
eststo G_M2: xtreg Growth_EEP $x_core GDP_growth lnFDI Ind3_ratio fin i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

* ── 模型3：全控制变量 ──
eststo G_M3: xtreg Growth_EEP $x_core $controls i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

display as text _n "Growth_EEP 模型3（全控制）：GF 系数 = " %9.4f _b[$x_core] ///
    "  p值 = " %6.4f 2*ttail(e(df_r), abs(_b[$x_core]/_se[$x_core])) ///
    "  R²_within = " %6.4f e(r2_w)

* ============================== 输出回归表格 ==============================
esttab D_M1 D_M2 D_M3 G_M1 G_M2 G_M3 using "$output_path/补充检验_EEP变化量和增长率.rtf", ///
    replace ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, ///
        fmt(%9.0f %9.4f %s %s) ///
        labels("观测值" "R²(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("ΔEEP(1)" "ΔEEP(2)" "ΔEEP(3)" "增长率(1)" "增长率(2)" "增长率(3)") ///
    title("补充检验：绿色金融对城市低碳转型进程的影响") ///
    addnotes("ΔEEP = EEP_t - EEP_{t-1}" ///
             "增长率 = ΔEEP / EEP_{t-1} × 100" ///
             "若 GF 系数显著为正，说明绿色金融能够加快城市低碳转型进程" ///
             "括号内为城市层面聚类稳健标准误" ///
             "*** p<0.01, ** p<0.05, * p<0.1") ///
    compress nogaps

esttab D_M1 D_M2 D_M3 G_M1 G_M2 G_M3 using "$output_path/补充检验_EEP变化量和增长率.csv", ///
    replace b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, fmt(%9.0f %9.4f %s %s) ///
    labels("N" "R2_within" "City_FE" "Year_FE")) ///
    mtitles("D_EEP_M1" "D_EEP_M2" "D_EEP_M3" "Growth_EEP_M1" "Growth_EEP_M2" "Growth_EEP_M3") ///
    compress nogaps plain

display as result _n(2) "========================================"
display as result "补充检验全部完成"
display as result "========================================"
display as result "输出文件："
display as result "  1. $output_path/补充检验_EEP变化量和增长率.rtf"
display as result "  2. $output_path/补充检验_EEP变化量和增长率.csv"

log close
