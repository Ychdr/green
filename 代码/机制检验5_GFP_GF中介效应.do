/*==============================================================================
  双向固定效应回归：机制检验（五）绿色金融市场(GF)中介效应
  ──────────────────────────────────────────────────────────────────────────────
  论文题目：绿色金融对我国经济低碳转型的影响及机制研究

  研究问题：
    绿色金融政策发展(GFP)是否通过促进绿色金融市场发展(GF)，
    进而促进经济低碳转型(EEP)？

  机制逻辑：
    GFP → GF → EEP
    绿色金融政策通过制度引导、政策激励和监管约束，推动绿色金融市场
    发展，再通过市场化资金配置促进经济低碳转型。

  三步法模型：
    (1) EEP = c·GFP + Controls + CityFE + YearFE + ε
    (2) GF  = a·GFP + Controls + CityFE + YearFE + ε
    (3) EEP = c'·GFP + b·GF + Controls + CityFE + YearFE + ε

  判断标准：
    1. 总效应c显著；
    2. 路径a显著：GFP显著影响GF；
    3. 路径b显著：GF显著影响EEP；
    4. 加入GF后，GFP直接效应c'下降或不再显著，说明存在中介作用。

  被解释变量：EEP
  核心解释变量：GFP
  中介变量：GF
  控制变量：GDP_growth lnFDI Solid_rate lnWater Ind3_ratio
            Pop_growth Waste_rate fin
  固定效应：城市FE + 年份FE
  标准误：城市层面聚类稳健标准误

  重要说明：
    本脚本在三步法中使用同一估计样本，即要求EEP、GFP、GF及所有控制
    变量均非缺失，确保三列回归结果具有可比性。
==============================================================================*/

clear all
set more off
set matsize 10000
set maxvar 10000

* ============================== 路径设置 ==============================
global data_path "/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx"
global output_path "/Users/feiyang/Desktop/实证研究/"

capture log close
log using "$output_path/机制检验5_GFP_GF中介效应.log", replace

* ============================== 导入数据 ==============================
import excel "$data_path", firstrow clear
encode Cityname, gen(city_id)
xtset city_id Year

* ============================== 变量定义 ==============================
global y        "EEP"
global x_core   "GFP"
global mediator "GF"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

label var EEP "经济低碳转型"
label var GFP "绿色金融政策发展"
label var GF  "绿色金融市场发展"

* ============================== 样本处理 ==============================
egen miss_gfp_gf_mech = rowmiss($y $x_core $mediator $controls)
gen sample_gfp_gf = (miss_gfp_gf_mech == 0)

display as text _n(2) "================================================"
display as text "GFP-GF中介效应估计样本"
display as text "================================================"
tab sample_gfp_gf, missing

preserve
keep if sample_gfp_gf == 1
display as result _n "===== 估计样本城市数与年份范围 ====="
quietly levelsof city_id, local(cities)
local n_city: word count `cities'
display as result "城市数 = " `n_city'
summ Year
display as result "年份范围 = " r(min) " - " r(max)
restore

* ============================== 描述性检查 ==============================
display as text _n(2) "================================================"
display as text "机制变量描述性统计（估计样本）"
display as text "================================================"
summ $y $x_core $mediator $controls if sample_gfp_gf == 1

display as text _n(2) "================================================"
display as text "核心变量相关系数（估计样本）"
display as text "================================================"
pwcorr $y $x_core $mediator if sample_gfp_gf == 1, sig star(0.1)

* ============================== 回归分析 ==============================
eststo clear

* ── 模型1：总效应 GFP -> EEP ──
eststo M1_Total: xtreg $y $x_core $controls i.Year if sample_gfp_gf == 1, ///
    fe vce(cluster city_id)
estadd local model_step "Total"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar n_city = e(N_g)

scalar c_coef = _b[$x_core]
scalar c_se   = _se[$x_core]
scalar c_p    = 2 * ttail(e(df_r), abs(_b[$x_core] / _se[$x_core]))
scalar N_total = e(N)

display as text _n(2) "================================================"
display as text "模型1：总效应 GFP -> EEP"
display as text "================================================"
display as result "GFP 系数 = " %9.4f c_coef ///
    "  标准误 = " %9.4f c_se ///
    "  p = " %6.4f c_p ///
    "  R²_within = " %6.4f e(r2_w)

* ── 模型2：路径a GFP -> GF ──
eststo M2_PathA: xtreg $mediator $x_core $controls i.Year if sample_gfp_gf == 1, ///
    fe vce(cluster city_id)
estadd local model_step "Path-a"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar n_city = e(N_g)

scalar a_coef = _b[$x_core]
scalar a_se   = _se[$x_core]
scalar a_p    = 2 * ttail(e(df_r), abs(_b[$x_core] / _se[$x_core]))
scalar N_a    = e(N)

display as text _n(2) "================================================"
display as text "模型2：路径a GFP -> GF"
display as text "================================================"
display as result "GFP 系数 = " %9.4f a_coef ///
    "  标准误 = " %9.4f a_se ///
    "  p = " %6.4f a_p ///
    "  R²_within = " %6.4f e(r2_w)

* ── 模型3：路径b GF -> EEP + 直接效应 GFP -> EEP ──
eststo M3_PathB: xtreg $y $x_core $mediator $controls i.Year if sample_gfp_gf == 1, ///
    fe vce(cluster city_id)
estadd local model_step "Path-b"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar n_city = e(N_g)

scalar b_coef      = _b[$mediator]
scalar b_se        = _se[$mediator]
scalar b_p         = 2 * ttail(e(df_r), abs(_b[$mediator] / _se[$mediator]))
scalar cprime_coef = _b[$x_core]
scalar cprime_se   = _se[$x_core]
scalar cprime_p    = 2 * ttail(e(df_r), abs(_b[$x_core] / _se[$x_core]))
scalar N_b         = e(N)

scalar indirect = a_coef * b_coef
scalar direct   = cprime_coef
scalar total    = c_coef
scalar med_ratio = indirect / total
scalar direct_change = c_coef - cprime_coef

estadd scalar indirect = indirect
estadd scalar med_ratio = med_ratio
estadd scalar direct_change = direct_change

display as text _n(2) "================================================"
display as text "模型3：路径b GF -> EEP 与直接效应"
display as text "================================================"
display as result "GF 系数 = " %9.4f b_coef ///
    "  标准误 = " %9.4f b_se ///
    "  p = " %6.4f b_p
display as result "GFP 直接效应 = " %9.4f cprime_coef ///
    "  标准误 = " %9.4f cprime_se ///
    "  p = " %6.4f cprime_p ///
    "  R²_within = " %6.4f e(r2_w)

* ============================== 中介效应汇总 ==============================
display as text _n(2) "================================================"
display as text "GFP-GF中介效应汇总"
display as text "================================================"
display as result "路径a（GFP -> GF）       = " %9.6f a_coef "，p = " %6.4f a_p
display as result "路径b（GF -> EEP）       = " %9.6f b_coef "，p = " %6.4f b_p
display as result "总效应c                 = " %9.6f c_coef "，p = " %6.4f c_p
display as result "直接效应c'              = " %9.6f cprime_coef "，p = " %6.4f cprime_p
display as result "间接效应a*b             = " %9.6f indirect
display as result "直接效应下降量c-c'      = " %9.6f direct_change
display as result "中介效应占比(a*b/c)     = " %9.4f med_ratio

if (c_p < 0.10 & a_p < 0.10 & b_p < 0.10) {
    display as result _n "结论：总效应、路径a与路径b均显著，GFP通过GF影响EEP的中介机制通过。"
}
else if (a_p < 0.10 & b_p < 0.10) {
    display as error _n "结论：路径a与路径b显著，但总效应不显著，按传统三步法不宜作为严格中介机制。"
}
else {
    display as error _n "结论：路径a或路径b不显著，GFP通过GF影响EEP的中介机制未通过。"
}

* ============================== 输出摘要文件 ==============================
preserve
clear
set obs 1
gen str20 mediator = "GF"
gen a_coef = a_coef
gen a_p = a_p
gen b_coef = b_coef
gen b_p = b_p
gen c_coef = c_coef
gen c_p = c_p
gen cprime_coef = cprime_coef
gen cprime_p = cprime_p
gen indirect = indirect
gen med_ratio = med_ratio
gen direct_change = direct_change
gen N_total = N_total
gen N_a = N_a
gen N_b = N_b
format a_coef b_coef c_coef cprime_coef indirect med_ratio direct_change %9.6f
format a_p b_p c_p cprime_p %9.4f
export delimited using "$output_path/机制检验5_GFP_GF中介效应_摘要.csv", replace
save "$output_path/机制检验5_GFP_GF中介效应_摘要.dta", replace
restore

* ============================== 输出回归表格 ==============================
esttab M1_Total M2_PathA M3_PathB using "$output_path/机制检验5_GFP_GF中介效应.rtf", ///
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
    title("机制检验：绿色金融政策通过绿色金融市场发展的中介效应") ///
    addnotes("括号内为城市层面聚类稳健标准误" ///
             "三列回归均使用同一估计样本" ///
             "中介效应占比 = (GFP->GF系数 × GF->EEP系数) / 总效应" ///
             "*** p<0.01, ** p<0.05, * p<0.1") ///
    compress nogaps

esttab M1_Total M2_PathA M3_PathB using "$output_path/机制检验5_GFP_GF中介效应.csv", ///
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

display as result _n "GFP-GF中介效应检验完成 → $output_path/机制检验5_GFP_GF中介效应.rtf"
display as result "摘要结果 → $output_path/机制检验5_GFP_GF中介效应_摘要.csv"

log close
