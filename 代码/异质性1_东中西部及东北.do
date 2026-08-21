/*==============================================================================
  异质性分析（一）：区域异质性（东部、中部、西部、东北）
  ──────────────────────────────────────────────────────────────────────────────
  论文：绿色金融对我国经济低碳转型的影响及机制研究

  说明：
    1. 按国家统计局常用四大区域划分：东部、中部、西部、东北。
       由于东北地区不宜随意并入东/中/西任一区域，脚本默认将其单独列示。
    2. 同时报告分组回归和交互项检验：
       - 分组回归：分别估计各区域内 GF 对 EEP 的影响
       - 交互项检验：以东部为基准，检验中部/西部/东北与东部的系数差异
==============================================================================*/

clear all
set more off
set matsize 10000
set maxvar 10000

* ============================== 路径设置 ==============================
global data_path "/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx"
global output_path "/Users/feiyang/Desktop/实证研究/"

capture log close
log using "$output_path/异质性1_东中西部及东北.log", replace

* ============================== 导入数据 ==============================
import excel "$data_path", firstrow clear
encode Cityname, gen(city_id)
xtset city_id Year

* ============================== 变量定义 ==============================
global y        "EEP"
global x_core   "GF"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

* ============================== 区域分组 ==============================
gen region = .

* 东部：北京、天津、河北、上海、江苏、浙江、福建、山东、广东、海南
replace region = 1 if inlist(Provname, "北京", "天津", "河北", "上海", "江苏")
replace region = 1 if inlist(Provname, "浙江", "福建", "山东", "广东", "海南")

* 中部：山西、安徽、江西、河南、湖北、湖南
replace region = 2 if inlist(Provname, "山西", "安徽", "江西", "河南", "湖北", "湖南")

* 西部：内蒙古、广西、重庆、四川、贵州、云南、陕西、甘肃、青海、宁夏、新疆、西藏
replace region = 3 if inlist(Provname, "内蒙古", "广西", "重庆", "四川", "贵州")
replace region = 3 if inlist(Provname, "云南", "陕西", "甘肃", "青海", "宁夏")
replace region = 3 if Provname == "新疆"
replace region = 3 if Provname == "西藏"

* 东北：辽宁、吉林、黑龙江
replace region = 4 if inlist(Provname, "辽宁", "吉林", "黑龙江")

label define region_lbl 1 "东部" 2 "中部" 3 "西部" 4 "东北"
label values region region_lbl

display as result _n "===== 区域分组样本分布：观测值 ====="
tab region, missing

display as result _n "===== 区域分组样本分布：城市数 ====="
preserve
keep city_id region
duplicates drop
tab region, missing
restore

* ============================== 分组回归 ==============================
eststo clear

eststo East: xtreg $y $x_core $controls i.Year if region == 1, ///
    fe vce(cluster city_id)
estadd local group "东部"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar n_city = e(N_g)

eststo Central: xtreg $y $x_core $controls i.Year if region == 2, ///
    fe vce(cluster city_id)
estadd local group "中部"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar n_city = e(N_g)

eststo West: xtreg $y $x_core $controls i.Year if region == 3, ///
    fe vce(cluster city_id)
estadd local group "西部"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar n_city = e(N_g)

eststo Northeast: xtreg $y $x_core $controls i.Year if region == 4, ///
    fe vce(cluster city_id)
estadd local group "东北"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar n_city = e(N_g)

* ============================== 交互项检验 ==============================
gen GF_central  = $x_core * (region == 2)
gen GF_west     = $x_core * (region == 3)
gen GF_northeast = $x_core * (region == 4)

label var GF_central   "GF × 中部"
label var GF_west      "GF × 西部"
label var GF_northeast "GF × 东北"

eststo Interact: xtreg $y $x_core GF_central GF_west GF_northeast ///
    $controls i.Year if !missing(region), fe vce(cluster city_id)
test GF_central GF_west GF_northeast
scalar diff_F = r(F)
scalar diff_p = r(p)

scalar east_effect = _b[$x_core]
scalar east_effect_p = 2 * ttail(e(df_r), abs(_b[$x_core] / _se[$x_core]))

lincom GF + GF_central
scalar central_effect = r(estimate)
scalar central_effect_p = r(p)

lincom GF + GF_west
scalar west_effect = r(estimate)
scalar west_effect_p = r(p)

lincom GF + GF_northeast
scalar northeast_effect = r(estimate)
scalar northeast_effect_p = r(p)

estadd local group "交互检验"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar n_city = e(N_g)
estadd scalar diff_f = diff_F
estadd scalar diff_p = diff_p

display as result _n "===== 区域异质性交互项联合检验 ====="
display as result "F统计量 = " %9.3f diff_F
display as result "p值 = " %9.4f diff_p
display as result _n "===== 交互项模型各区域边际效应 ====="
display as result "东部边际效应 = " %9.4f east_effect ///
    "，p值 = " %9.4f east_effect_p
display as result "中部边际效应 = " %9.4f central_effect ///
    "，p值 = " %9.4f central_effect_p
display as result "西部边际效应 = " %9.4f west_effect ///
    "，p值 = " %9.4f west_effect_p
display as result "东北边际效应 = " %9.4f northeast_effect ///
    "，p值 = " %9.4f northeast_effect_p

* ============================== 输出回归表格 ==============================
esttab East Central West Northeast Interact using "$output_path/异质性1_东中西部及东北.rtf", ///
    replace ///
    keep(GF GF_central GF_west GF_northeast $controls) ///
    order(GF GF_central GF_west GF_northeast $controls) ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N n_city r2_w diff_f diff_p city_fe year_fe group, ///
        fmt(%9.0f %9.0f %9.4f %9.3f %9.4f %s %s %s) ///
        labels("观测值" "城市数" "R²(within)" "组间差异F值" ///
               "组间差异p值" "城市固定效应" "年份固定效应" "分组")) ///
    mtitles("东部" "中部" "西部" "东北" "交互项") ///
    title("异质性分析：区域异质性") ///
    addnotes("括号内为城市层面聚类稳健标准误" ///
             "*** p<0.01, ** p<0.05, * p<0.1" ///
             "交互项模型以东部地区为基准组" ///
             "区域划分采用东部、中部、西部、东北四大区域；西藏因样本缺失不进入回归样本") ///
    compress nogaps

esttab East Central West Northeast Interact using "$output_path/异质性1_东中西部及东北.csv", ///
    replace ///
    keep(GF GF_central GF_west GF_northeast $controls) ///
    order(GF GF_central GF_west GF_northeast $controls) ///
    b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N n_city r2_w diff_f diff_p city_fe year_fe group, ///
        fmt(%9.0f %9.0f %9.4f %9.3f %9.4f %s %s %s) ///
        labels("N" "Cities" "R2_within" "Diff_F" "Diff_p" ///
               "City_FE" "Year_FE" "Group")) ///
    mtitles("East" "Central" "West" "Northeast" "Interaction") ///
    compress nogaps plain

display as result _n "区域异质性分析完成 → $output_path/异质性1_东中西部及东北.rtf"

log close
