/*==============================================================================
  内生性检验（四）：滞后一期GF作为工具变量
  ──────────────────────────────────────────────────────────────────────────────
  工具变量逻辑：
    IV = L.GF

  解释：
    滞后一期绿色金融水平与当期绿色金融水平高度相关；同时，滞后变量
    可以在一定程度上缓解当期反向因果问题。

  重要提醒：
    L.GF作为工具变量的排他性假设弱于Bartik IV，因为上一期绿色金融
    可能直接影响当期经济低碳转型。因此建议将该方法作为补充稳健性
    检验，而不是主内生性识别。
==============================================================================*/

clear all
set more off
set matsize 10000
set maxvar 10000

* ============================== 路径设置 ==============================
global data_path "/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx"
global output_path "/Users/feiyang/Desktop/实证研究/"

capture log close
log using "$output_path/内生性4_滞后一期GF_IV.log", replace

* ============================== 导入数据 ==============================
import excel "$data_path", firstrow clear
encode Cityname, gen(city_id)
xtset city_id Year

* ============================== 变量定义 ==============================
global y        "EEP"
global x_core   "GF"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

* ============================== 构造工具变量 ==============================
gen L1_GF = L.GF
gen sample_lag = !missing($y, $x_core, L1_GF, GDP_growth, lnFDI, Solid_rate, ///
    lnWater, Ind3_ratio, Pop_growth, Waste_rate, fin)

display as result _n "===== 工具变量描述性统计 ====="
sum L1_GF if sample_lag == 1, detail

* ============================== 第一阶段回归 ==============================
display as result _n "===== 第一阶段回归：L1_GF → GF ====="
reg GF L1_GF $controls i.city_id i.Year if sample_lag == 1, ///
    vce(cluster city_id)
test L1_GF
scalar first_stage_F = r(F)
scalar first_stage_p = r(p)
display as result "L1_GF的F统计量 = " %9.3f first_stage_F
display as result "L1_GF的p值 = " %9.4f first_stage_p

* ============================== 2SLS回归 ==============================
eststo clear

eststo IV_lag: xtivreg $y ($x_core = L1_GF) $controls i.Year ///
    if sample_lag == 1, fe vce(cluster city_id)
estadd local iv_method "L.GF IV"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar first_f = first_stage_F

eststo OLS_lag: xtreg $y $x_core $controls i.Year ///
    if sample_lag == 1, fe vce(cluster city_id)
estadd local iv_method "OLS"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar first_f = first_stage_F

* ============================== 报告关键结果 ==============================
estimates restore IV_lag
display as result _n "===== 2SLS回归结果：滞后一期GF IV ====="
display as result "GF系数 = " %9.4f _b[$x_core]
display as result "GF标准误 = " %9.4f _se[$x_core]
display as result "GF的p值 = " %9.4f 2*normal(-abs(_b[$x_core]/_se[$x_core]))
display as result "第一阶段F = " %9.3f first_stage_F

* ============================== 输出回归表格 ==============================
esttab IV_lag OLS_lag using "$output_path/内生性4_滞后一期GF_IV.rtf", ///
    replace ///
    keep(GF $controls) ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w first_f city_fe year_fe iv_method, ///
        fmt(%9.0f %9.4f %9.3f %s %s %s) ///
        labels("观测值" "R²(within)" "第一阶段F值" ///
               "城市固定效应" "年份固定效应" "估计方法")) ///
    mtitles("2SLS" "OLS") ///
    title("内生性检验：滞后一期GF作为工具变量") ///
    addnotes("括号内为城市层面聚类稳健标准误" ///
             "*** p<0.01, ** p<0.05, * p<0.1" ///
             "IV = L.GF" ///
             "该方法主要用于缓解反向因果，建议作为补充稳健性检验") ///
    compress nogaps

esttab IV_lag OLS_lag using "$output_path/内生性4_滞后一期GF_IV.csv", ///
    replace ///
    keep(GF $controls) ///
    b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w first_f city_fe year_fe iv_method, ///
        fmt(%9.0f %9.4f %9.3f %s %s %s) ///
        labels("N" "R2_within" "First_Stage_F" "City_FE" "Year_FE" "Method")) ///
    mtitles("2SLS" "OLS") ///
    compress nogaps plain

display as result _n "内生性检验完成 → $output_path/内生性4_滞后一期GF_IV.rtf"

log close

