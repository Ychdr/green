/*==============================================================================
  稳健性检验：GFP通过GF影响低碳转型的中介效应
  ──────────────────────────────────────────────────────────────────────────────
  参照：
    1. 稳健性_剔除直辖市.do
    2. 稳健性_替换Y.do
    3. 机制检验5_GFP_GF中介效应.do

  检验内容：
    (1) 剔除直辖市：GFP -> GF -> EEP
    (2) 替换Y为CEI：GFP -> GF -> CEI

  三步法模型：
    (1) Y  = c·GFP + Controls + CityFE + YearFE + ε
    (2) GF = a·GFP + Controls + CityFE + YearFE + ε
    (3) Y  = c'·GFP + b·GF + Controls + CityFE + YearFE + ε

  判断标准：
    1. 总效应c显著；
    2. 路径a显著：GFP显著影响GF；
    3. 路径b显著：GF显著影响Y；
    4. 加入GF后，GFP直接效应c'下降或不再显著。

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

capture log close
log using "$output_path/机制检验5_GFP_GF中介效应_稳健性.log", replace

* ============================== 导入数据 ==============================
import excel "$data_path", firstrow clear
encode Cityname, gen(city_id)
xtset city_id Year

* ============================== 变量定义 ==============================
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

label var EEP "经济低碳转型"
label var GFP "绿色金融政策发展"
label var GF  "绿色金融市场发展"
capture label var CEI "替换口径经济低碳转型"

* ============================== 样本处理 ==============================
egen miss_drop_muni = rowmiss(EEP GFP GF $controls)
gen sample_drop_muni = (miss_drop_muni == 0 & ///
    !inlist(Cityname, "北京市", "上海市", "天津市", "重庆市"))

egen miss_replace_y = rowmiss(CEI GFP GF $controls)
gen sample_replace_y = (miss_replace_y == 0)

display as text _n(2) "================================================"
display as text "稳健性中介效应估计样本"
display as text "================================================"
display as text "剔除直辖市样本："
tab sample_drop_muni, missing
display as text "替换Y为CEI样本："
tab sample_replace_y, missing

tempname robust_summary
postfile `robust_summary' ///
    str80 scenario str12 yvar ///
    double a_coef a_p b_coef b_p c_coef c_p cprime_coef cprime_p ///
    double indirect med_ratio direct_change N_total N_a N_b ///
    str80 conclusion ///
    using "$output_path/机制检验5_GFP_GF中介效应_稳健性_摘要.dta", replace

* ==============================================================================
*  第一部分：剔除直辖市后的GFP-GF中介效应（Y=EEP）
* ==============================================================================

display as result _n(2) "========================================"
display as result "第一部分：剔除直辖市后的GFP-GF中介效应"
display as result "========================================"

preserve
keep if sample_drop_muni == 1
display as result _n "===== 剔除直辖市估计样本城市数与年份范围 ====="
quietly levelsof city_id, local(cities_dm)
local n_city_dm: word count `cities_dm'
display as result "城市数 = " `n_city_dm'
summ Year
display as result "年份范围 = " r(min) " - " r(max)
restore

display as text _n(2) "================================================"
display as text "核心变量描述性统计（剔除直辖市样本）"
display as text "================================================"
summ EEP GFP GF $controls if sample_drop_muni == 1

display as text _n(2) "================================================"
display as text "核心变量相关系数（剔除直辖市样本）"
display as text "================================================"
pwcorr EEP GFP GF if sample_drop_muni == 1, sig star(0.1)

eststo clear

* ── 模型1：总效应 GFP -> EEP ──
eststo DM_Total: xtreg EEP GFP $controls i.Year if sample_drop_muni == 1, ///
    fe vce(cluster city_id)
estadd local model_step "Total"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar n_city = e(N_g)

scalar c_coef = _b[GFP]
scalar c_se   = _se[GFP]
scalar c_p    = 2 * ttail(e(df_r), abs(_b[GFP] / _se[GFP]))
scalar N_total = e(N)

display as text _n(2) "模型1：总效应 GFP -> EEP（剔除直辖市）"
display as result "GFP 系数 = " %9.4f c_coef ///
    "  标准误 = " %9.4f c_se ///
    "  p = " %6.4f c_p ///
    "  R²_within = " %6.4f e(r2_w)

* ── 模型2：路径a GFP -> GF ──
eststo DM_PathA: xtreg GF GFP $controls i.Year if sample_drop_muni == 1, ///
    fe vce(cluster city_id)
estadd local model_step "Path-a"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar n_city = e(N_g)

scalar a_coef = _b[GFP]
scalar a_se   = _se[GFP]
scalar a_p    = 2 * ttail(e(df_r), abs(_b[GFP] / _se[GFP]))
scalar N_a    = e(N)

display as text _n(2) "模型2：路径a GFP -> GF（剔除直辖市）"
display as result "GFP 系数 = " %9.4f a_coef ///
    "  标准误 = " %9.4f a_se ///
    "  p = " %6.4f a_p ///
    "  R²_within = " %6.4f e(r2_w)

* ── 模型3：路径b GF -> EEP + 直接效应 GFP -> EEP ──
eststo DM_PathB: xtreg EEP GFP GF $controls i.Year if sample_drop_muni == 1, ///
    fe vce(cluster city_id)
estadd local model_step "Path-b"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar n_city = e(N_g)

scalar b_coef      = _b[GF]
scalar b_se        = _se[GF]
scalar b_p         = 2 * ttail(e(df_r), abs(_b[GF] / _se[GF]))
scalar cprime_coef = _b[GFP]
scalar cprime_se   = _se[GFP]
scalar cprime_p    = 2 * ttail(e(df_r), abs(_b[GFP] / _se[GFP]))
scalar N_b         = e(N)

scalar indirect = a_coef * b_coef
scalar med_ratio = indirect / c_coef
scalar direct_change = c_coef - cprime_coef

estadd scalar indirect = indirect
estadd scalar med_ratio = med_ratio
estadd scalar direct_change = direct_change

display as text _n(2) "模型3：路径b GF -> EEP 与直接效应（剔除直辖市）"
display as result "GF 系数 = " %9.4f b_coef ///
    "  标准误 = " %9.4f b_se ///
    "  p = " %6.4f b_p
display as result "GFP 直接效应 = " %9.4f cprime_coef ///
    "  标准误 = " %9.4f cprime_se ///
    "  p = " %6.4f cprime_p ///
    "  R²_within = " %6.4f e(r2_w)

display as text _n(2) "================================================"
display as text "剔除直辖市：GFP-GF中介效应汇总"
display as text "================================================"
display as result "路径a（GFP -> GF）       = " %9.6f a_coef "，p = " %6.4f a_p
display as result "路径b（GF -> EEP）       = " %9.6f b_coef "，p = " %6.4f b_p
display as result "总效应c                 = " %9.6f c_coef "，p = " %6.4f c_p
display as result "直接效应c'              = " %9.6f cprime_coef "，p = " %6.4f cprime_p
display as result "间接效应a*b             = " %9.6f indirect
display as result "直接效应下降量c-c'      = " %9.6f direct_change
display as result "中介效应占比(a*b/c)     = " %9.4f med_ratio

local conclusion_dm "未通过"
if (c_p < 0.10 & a_p < 0.10 & b_p < 0.10) {
    local conclusion_dm "严格通过"
    display as result _n "结论：总效应、路径a与路径b均显著，剔除直辖市后中介机制通过。"
}
else if (a_p < 0.10 & b_p < 0.10) {
    local conclusion_dm "两段显著但总效应不显著"
    display as error _n "结论：路径a与路径b显著，但总效应不显著，按传统三步法不宜作为严格中介机制。"
}
else {
    display as error _n "结论：路径a或路径b不显著，剔除直辖市后中介机制未通过。"
}

post `robust_summary' ///
    ("剔除直辖市") ("EEP") ///
    (a_coef) (a_p) (b_coef) (b_p) (c_coef) (c_p) (cprime_coef) (cprime_p) ///
    (indirect) (med_ratio) (direct_change) (N_total) (N_a) (N_b) ///
    ("`conclusion_dm'")

esttab DM_Total DM_PathA DM_PathB using "$output_path/机制检验5_GFP_GF中介效应_稳健性_剔除直辖市.rtf", ///
    replace ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    keep(GFP GF $controls) ///
    order(GFP GF $controls) ///
    stats(N n_city r2_w indirect med_ratio direct_change model_step city_fe year_fe, ///
        fmt(%9.0f %9.0f %9.4f %9.6f %9.4f %9.6f %s %s %s) ///
        labels("观测值" "城市数" "R²(within)" "间接效应a×b" ///
               "中介效应占比" "直接效应下降量" "模型步骤" ///
               "城市固定效应" "年份固定效应")) ///
    mtitles("(1) EEP" "(2) GF" "(3) EEP") ///
    title("稳健性检验：剔除直辖市后的GFP-GF中介效应") ///
    addnotes("剔除城市：北京、上海、天津、重庆" ///
             "括号内为城市层面聚类稳健标准误" ///
             "三列回归均使用同一估计样本" ///
             "中介效应占比 = (GFP->GF系数 × GF->EEP系数) / 总效应" ///
             "*** p<0.01, ** p<0.05, * p<0.1") ///
    compress nogaps

esttab DM_Total DM_PathA DM_PathB using "$output_path/机制检验5_GFP_GF中介效应_稳健性_剔除直辖市.csv", ///
    replace ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    keep(GFP GF $controls) ///
    order(GFP GF $controls) ///
    stats(N n_city r2_w indirect med_ratio direct_change model_step city_fe year_fe, ///
        fmt(%9.0f %9.0f %9.4f %9.6f %9.4f %9.6f %s %s %s) ///
        labels("N" "Cities" "R2_within" "Indirect_ab" "Mediation_ratio" ///
               "Direct_change" "Step" "City_FE" "Year_FE")) ///
    mtitles("Total" "Path_a" "Path_b") ///
    compress nogaps plain

* ==============================================================================
*  第二部分：替换Y为CEI后的GFP-GF中介效应
* ==============================================================================

display as result _n(2) "========================================"
display as result "第二部分：替换Y为CEI后的GFP-GF中介效应"
display as result "========================================"

preserve
keep if sample_replace_y == 1
display as result _n "===== 替换Y为CEI估计样本城市数与年份范围 ====="
quietly levelsof city_id, local(cities_cei)
local n_city_cei: word count `cities_cei'
display as result "城市数 = " `n_city_cei'
summ Year
display as result "年份范围 = " r(min) " - " r(max)
restore

display as text _n(2) "================================================"
display as text "核心变量描述性统计（替换Y为CEI样本）"
display as text "================================================"
summ CEI GFP GF $controls if sample_replace_y == 1

display as text _n(2) "================================================"
display as text "核心变量相关系数（替换Y为CEI样本）"
display as text "================================================"
pwcorr CEI GFP GF if sample_replace_y == 1, sig star(0.1)

eststo clear

* ── 模型1：总效应 GFP -> CEI ──
eststo CEI_Total: xtreg CEI GFP $controls i.Year if sample_replace_y == 1, ///
    fe vce(cluster city_id)
estadd local model_step "Total"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar n_city = e(N_g)

scalar c_coef = _b[GFP]
scalar c_se   = _se[GFP]
scalar c_p    = 2 * ttail(e(df_r), abs(_b[GFP] / _se[GFP]))
scalar N_total = e(N)

display as text _n(2) "模型1：总效应 GFP -> CEI（替换Y）"
display as result "GFP 系数 = " %9.4f c_coef ///
    "  标准误 = " %9.4f c_se ///
    "  p = " %6.4f c_p ///
    "  R²_within = " %6.4f e(r2_w)

* ── 模型2：路径a GFP -> GF ──
eststo CEI_PathA: xtreg GF GFP $controls i.Year if sample_replace_y == 1, ///
    fe vce(cluster city_id)
estadd local model_step "Path-a"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar n_city = e(N_g)

scalar a_coef = _b[GFP]
scalar a_se   = _se[GFP]
scalar a_p    = 2 * ttail(e(df_r), abs(_b[GFP] / _se[GFP]))
scalar N_a    = e(N)

display as text _n(2) "模型2：路径a GFP -> GF（替换Y）"
display as result "GFP 系数 = " %9.4f a_coef ///
    "  标准误 = " %9.4f a_se ///
    "  p = " %6.4f a_p ///
    "  R²_within = " %6.4f e(r2_w)

* ── 模型3：路径b GF -> CEI + 直接效应 GFP -> CEI ──
eststo CEI_PathB: xtreg CEI GFP GF $controls i.Year if sample_replace_y == 1, ///
    fe vce(cluster city_id)
estadd local model_step "Path-b"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar n_city = e(N_g)

scalar b_coef      = _b[GF]
scalar b_se        = _se[GF]
scalar b_p         = 2 * ttail(e(df_r), abs(_b[GF] / _se[GF]))
scalar cprime_coef = _b[GFP]
scalar cprime_se   = _se[GFP]
scalar cprime_p    = 2 * ttail(e(df_r), abs(_b[GFP] / _se[GFP]))
scalar N_b         = e(N)

scalar indirect = a_coef * b_coef
scalar med_ratio = indirect / c_coef
scalar direct_change = c_coef - cprime_coef

estadd scalar indirect = indirect
estadd scalar med_ratio = med_ratio
estadd scalar direct_change = direct_change

display as text _n(2) "模型3：路径b GF -> CEI 与直接效应（替换Y）"
display as result "GF 系数 = " %9.4f b_coef ///
    "  标准误 = " %9.4f b_se ///
    "  p = " %6.4f b_p
display as result "GFP 直接效应 = " %9.4f cprime_coef ///
    "  标准误 = " %9.4f cprime_se ///
    "  p = " %6.4f cprime_p ///
    "  R²_within = " %6.4f e(r2_w)

display as text _n(2) "================================================"
display as text "替换Y为CEI：GFP-GF中介效应汇总"
display as text "================================================"
display as result "路径a（GFP -> GF）       = " %9.6f a_coef "，p = " %6.4f a_p
display as result "路径b（GF -> CEI）       = " %9.6f b_coef "，p = " %6.4f b_p
display as result "总效应c                 = " %9.6f c_coef "，p = " %6.4f c_p
display as result "直接效应c'              = " %9.6f cprime_coef "，p = " %6.4f cprime_p
display as result "间接效应a*b             = " %9.6f indirect
display as result "直接效应下降量c-c'      = " %9.6f direct_change
display as result "中介效应占比(a*b/c)     = " %9.4f med_ratio

local conclusion_cei "未通过"
if (c_p < 0.10 & a_p < 0.10 & b_p < 0.10) {
    local conclusion_cei "严格通过"
    display as result _n "结论：总效应、路径a与路径b均显著，替换Y为CEI后中介机制通过。"
}
else if (a_p < 0.10 & b_p < 0.10) {
    local conclusion_cei "两段显著但总效应不显著"
    display as error _n "结论：路径a与路径b显著，但总效应不显著，按传统三步法不宜作为严格中介机制。"
}
else {
    display as error _n "结论：路径a或路径b不显著，替换Y为CEI后中介机制未通过。"
}

post `robust_summary' ///
    ("替换Y为CEI") ("CEI") ///
    (a_coef) (a_p) (b_coef) (b_p) (c_coef) (c_p) (cprime_coef) (cprime_p) ///
    (indirect) (med_ratio) (direct_change) (N_total) (N_a) (N_b) ///
    ("`conclusion_cei'")

esttab CEI_Total CEI_PathA CEI_PathB using "$output_path/机制检验5_GFP_GF中介效应_稳健性_替换Y.rtf", ///
    replace ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    keep(GFP GF $controls) ///
    order(GFP GF $controls) ///
    stats(N n_city r2_w indirect med_ratio direct_change model_step city_fe year_fe, ///
        fmt(%9.0f %9.0f %9.4f %9.6f %9.4f %9.6f %s %s %s) ///
        labels("观测值" "城市数" "R²(within)" "间接效应a×b" ///
               "中介效应占比" "直接效应下降量" "模型步骤" ///
               "城市固定效应" "年份固定效应")) ///
    mtitles("(1) CEI" "(2) GF" "(3) CEI") ///
    title("稳健性检验：替换Y为CEI后的GFP-GF中介效应") ///
    addnotes("替换被解释变量：EEP -> CEI" ///
             "括号内为城市层面聚类稳健标准误" ///
             "三列回归均使用同一估计样本" ///
             "中介效应占比 = (GFP->GF系数 × GF->CEI系数) / 总效应" ///
             "*** p<0.01, ** p<0.05, * p<0.1") ///
    compress nogaps

esttab CEI_Total CEI_PathA CEI_PathB using "$output_path/机制检验5_GFP_GF中介效应_稳健性_替换Y.csv", ///
    replace ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    keep(GFP GF $controls) ///
    order(GFP GF $controls) ///
    stats(N n_city r2_w indirect med_ratio direct_change model_step city_fe year_fe, ///
        fmt(%9.0f %9.0f %9.4f %9.6f %9.4f %9.6f %s %s %s) ///
        labels("N" "Cities" "R2_within" "Indirect_ab" "Mediation_ratio" ///
               "Direct_change" "Step" "City_FE" "Year_FE")) ///
    mtitles("Total" "Path_a" "Path_b") ///
    compress nogaps plain

* ==============================================================================
*  输出汇总
* ==============================================================================

postclose `robust_summary'

use "$output_path/机制检验5_GFP_GF中介效应_稳健性_摘要.dta", clear
format a_coef b_coef c_coef cprime_coef indirect med_ratio direct_change %9.6f
format a_p b_p c_p cprime_p %9.4f
export delimited using "$output_path/机制检验5_GFP_GF中介效应_稳健性_摘要.csv", replace
save "$output_path/机制检验5_GFP_GF中介效应_稳健性_摘要.dta", replace

display as result _n(2) "========================================"
display as result "GFP-GF中介效应稳健性检验全部完成"
display as result "========================================"
display as result "输出文件："
display as result "  1. $output_path/机制检验5_GFP_GF中介效应_稳健性_剔除直辖市.rtf"
display as result "  2. $output_path/机制检验5_GFP_GF中介效应_稳健性_替换Y.rtf"
display as result "  3. $output_path/机制检验5_GFP_GF中介效应_稳健性_摘要.csv"

log close
