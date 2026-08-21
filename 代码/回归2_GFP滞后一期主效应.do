/*==============================================================================
  双向固定效应回归（二-扩展）：绿色金融政策(GFP)滞后一期对经济低碳转型(EEP)的影响
  ──────────────────────────────────────────────────────────────────────────────
  被解释变量：EEP
  核心解释变量：L1_GFP = L.GFP
  控制变量：GDP_growth lnFDI Solid_rate lnWater Ind3_ratio
            Pop_growth Waste_rate fin
  固定效应：城市FE + 年份FE
  标准误：城市层面聚类稳健标准误

  说明：
    考虑绿色金融政策存在执行、资源配置和企业响应的滞后性，本脚本将
    核心政策变量替换为滞后一期 GFP，用于检验上一期政策状态对当期
    经济低碳转型的影响。
==============================================================================*/

clear all
set more off
set matsize 10000
set maxvar 10000

* ============================== 路径设置 ==============================
global data_path "/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx"
global output_path "/Users/feiyang/Desktop/实证研究/"

capture log close
log using "$output_path/回归2_GFP滞后一期主效应.log", replace

* ============================== 导入数据 ==============================
import excel "$data_path", firstrow clear
encode Cityname, gen(city_id)
xtset city_id Year

* ============================== 变量定义 ==============================
global y        "EEP"
global x_core   "L1_GFP"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

* ============================== 构造滞后一期政策变量 ==============================
gen L1_GFP = L.GFP
label variable L1_GFP "Lagged one-period GFP"

count if !missing(L1_GFP)
display as text _n "滞后一期GFP非缺失观测值 = " %9.0f r(N)
summarize GFP L1_GFP

* ============================== 回归分析 ==============================
eststo clear

* ── 模型1：无控制变量 ──
eststo M1: xtreg $y $x_core i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

* ── 模型2：经济与环境控制 ──
eststo M2: xtreg $y $x_core GDP_growth lnFDI Ind3_ratio fin i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

* ── 模型3：全控制变量 ──
eststo M3: xtreg $y $x_core $controls i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

display as text _n "模型3（全控制）：L1_GFP 系数 = " %9.4f _b[$x_core] ///
    "  p值 = " %6.4f 2*ttail(e(df_r), abs(_b[$x_core]/_se[$x_core])) ///
    "  R²_within = " %6.4f e(r2_w)

* ============================== 输出回归表格 ==============================
esttab M1 M2 M3 using "$output_path/回归2_GFP滞后一期主效应.rtf", ///
    replace ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, ///
        fmt(%9.0f %9.4f %s %s) ///
        labels("观测值" "R²(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("(1)" "(2)" "(3)") ///
    title("绿色金融政策(GFP)滞后一期对经济低碳转型(EEP)的影响") ///
    addnotes("括号内为城市层面聚类稳健标准误" ///
             "*** p<0.01, ** p<0.05, * p<0.1" ///
             "核心解释变量为滞后一期GFP；首期及面板间断观测因滞后项缺失而自动剔除") ///
    compress nogaps

esttab M1 M2 M3 using "$output_path/回归2_GFP滞后一期主效应.csv", ///
    replace b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, fmt(%9.0f %9.4f %s %s) ///
    labels("N" "R2_within" "City_FE" "Year_FE")) ///
    mtitles("M1" "M2" "M3") compress nogaps plain

display as result _n "滞后一期GFP主效应回归完成 → $output_path/回归2_GFP滞后一期主效应.rtf"

log close
