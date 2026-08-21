/*==============================================================================
  异质性分析（二）：经济发展水平高低城市
  ──────────────────────────────────────────────────────────────────────────────
  分组口径：
    使用2012年 lnPGDP 的城市层面中位数划分高、低经济发展水平城市。
    lnPGDP 为人均地区生产总值（元）的自然对数。采用基准期分组，
    避免使用结果期变量进行分组。

  设定：
    1. 分组回归：高经济发展水平、低经济发展水平城市分别估计
    2. 交互项检验：GF × 低经济发展水平城市
       交互项模型以高经济发展水平城市为基准组，使 GF 直接表示高组
       边际效应，GF × 低经济发展水平表示低组相对高组的差异。
==============================================================================*/

clear all
set more off
set matsize 10000
set maxvar 10000

* ============================== 路径设置 ==============================
global data_path "/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx"
global output_path "/Users/feiyang/Desktop/实证研究/"

capture log close
log using "$output_path/异质性2_经济发展水平.log", replace

* ============================== 导入数据 ==============================
import excel "$data_path", firstrow clear
encode Cityname, gen(city_id)
xtset city_id Year

* ============================== 变量定义 ==============================
global y        "EEP"
global x_core   "GF"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

* ============================== 基准期经济发展水平分组 ==============================
bys city_id: egen base_pgdp = max(cond(Year == 2012, lnPGDP, .))
summ base_pgdp if Year == 2012, detail
scalar med_pgdp = r(p50)

gen high_pgdp = .
replace high_pgdp = 1 if base_pgdp >= med_pgdp & !missing(base_pgdp)
replace high_pgdp = 0 if base_pgdp <  med_pgdp & !missing(base_pgdp)

label define high_pgdp_lbl 0 "低经济发展水平" 1 "高经济发展水平"
label values high_pgdp high_pgdp_lbl

display as result _n "===== 2012年 lnPGDP 中位数 ====="
display as result "median(lnPGDP_2012) = " %9.4f med_pgdp

display as result _n "===== 经济发展水平分组样本分布：观测值 ====="
tab high_pgdp, missing

display as result _n "===== 经济发展水平分组样本分布：城市数 ====="
preserve
keep city_id high_pgdp
duplicates drop
tab high_pgdp, missing
restore

* ============================== 分组回归 ==============================
eststo clear

eststo HighPGDP: xtreg $y $x_core $controls i.Year if high_pgdp == 1, ///
    fe vce(cluster city_id)
estadd local group "高经济发展水平"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar n_city = e(N_g)

eststo LowPGDP: xtreg $y $x_core $controls i.Year if high_pgdp == 0, ///
    fe vce(cluster city_id)
estadd local group "低经济发展水平"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar n_city = e(N_g)

* ============================== 交互项检验 ==============================
gen low_pgdp = (high_pgdp == 0) if !missing(high_pgdp)
gen GF_lowpgdp = $x_core * low_pgdp
label var GF_lowpgdp "GF × 低经济发展水平"

eststo Interact: xtreg $y $x_core GF_lowpgdp $controls i.Year ///
    if !missing(high_pgdp), fe vce(cluster city_id)
test GF_lowpgdp
scalar diff_F = r(F)
scalar diff_p = r(p)

scalar high_effect = _b[$x_core]
scalar high_effect_p = 2 * ttail(e(df_r), abs(_b[$x_core] / _se[$x_core]))

lincom GF + GF_lowpgdp
scalar low_effect = r(estimate)
scalar low_effect_p = r(p)

estadd local group "交互检验"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar n_city = e(N_g)
estadd scalar diff_f = diff_F
estadd scalar diff_p = diff_p
estadd scalar high_effect = high_effect
estadd scalar high_effect_p = high_effect_p
estadd scalar low_effect = low_effect
estadd scalar low_effect_p = low_effect_p

display as result _n "===== 经济发展水平异质性交互项检验 ====="
display as result "F统计量 = " %9.3f diff_F
display as result "p值 = " %9.4f diff_p
display as result "高经济发展水平组边际效应 = " %9.4f high_effect ///
    "，p值 = " %9.4f high_effect_p
display as result "低经济发展水平组边际效应 = " %9.4f low_effect ///
    "，p值 = " %9.4f low_effect_p

* ============================== 输出回归表格 ==============================
esttab HighPGDP LowPGDP Interact using "$output_path/异质性2_经济发展水平.rtf", ///
    replace ///
    keep(GF GF_lowpgdp $controls) ///
    order(GF GF_lowpgdp $controls) ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N n_city r2_w diff_f diff_p high_effect high_effect_p low_effect low_effect_p city_fe year_fe group, ///
        fmt(%9.0f %9.0f %9.4f %9.3f %9.4f %9.4f %9.4f %9.4f %9.4f %s %s %s) ///
        labels("观测值" "城市数" "R²(within)" "组间差异F值" ///
               "组间差异p值" "高组边际效应" "高组边际效应p值" ///
               "低组边际效应" "低组边际效应p值" ///
               "城市固定效应" "年份固定效应" "分组")) ///
    mtitles("高经济发展" "低经济发展" "交互项") ///
    title("异质性分析：经济发展水平") ///
    addnotes("括号内为城市层面聚类稳健标准误" ///
             "*** p<0.01, ** p<0.05, * p<0.1" ///
             "交互项模型以高经济发展水平城市为基准组" ///
             "分组依据为2012年 lnPGDP（人均地区生产总值，元，取自然对数）的城市层面中位数") ///
    compress nogaps

esttab HighPGDP LowPGDP Interact using "$output_path/异质性2_经济发展水平.csv", ///
    replace ///
    keep(GF GF_lowpgdp $controls) ///
    order(GF GF_lowpgdp $controls) ///
    b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N n_city r2_w diff_f diff_p high_effect high_effect_p low_effect low_effect_p city_fe year_fe group, ///
        fmt(%9.0f %9.0f %9.4f %9.3f %9.4f %9.4f %9.4f %9.4f %9.4f %s %s %s) ///
        labels("N" "Cities" "R2_within" "Diff_F" "Diff_p" ///
               "High_effect" "High_effect_p" "Low_effect" "Low_effect_p" ///
               "City_FE" "Year_FE" "Group")) ///
    mtitles("HighPGDP" "LowPGDP" "Interaction") ///
    compress nogaps plain

display as result _n "经济发展水平异质性分析完成 → $output_path/异质性2_经济发展水平.rtf"

log close
