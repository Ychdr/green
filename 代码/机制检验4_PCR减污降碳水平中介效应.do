/*==============================================================================
  双向固定效应回归：机制检验（四）减污降碳水平(PCR)中介效应
  ──────────────────────────────────────────────────────────────────────────────
  论文题目：绿色金融对我国经济低碳转型的影响及机制研究

  研究问题：
    绿色金融市场发展(GF)是否通过提升减污降碳水平(PCR)，
    进而促进经济低碳转型(EEP)？

  变量口径：
    本脚本直接调用整合完成数据_Cleaned.xlsx中的PCR变量。
    PCR = 减污降碳水平，数值越大表示减污降碳水平越高。

  机制逻辑：
    GF → PCR → EEP
    绿色金融通过引导资金流向节能环保、清洁生产和低碳技术改造项目，
    推动污染减排与碳减排协同提升，进而促进经济低碳转型。

  三步法模型：
    (1) EEP = c·GF + Controls + CityFE + YearFE + ε
    (2) PCR = a·GF + Controls + CityFE + YearFE + ε
    (3) EEP = c'·GF + b·PCR + Controls + CityFE + YearFE + ε

  判断标准：
    1. 总效应c显著；
    2. 路径a显著且为正：绿色金融提升减污降碳水平；
    3. 路径b显著且为正：减污降碳水平促进低碳转型；
    4. 间接效应a*b为正，且加入PCR后GF直接效应下降。

  被解释变量：EEP
  核心解释变量：GF
  中介变量：PCR
  控制变量：GDP_growth lnFDI Solid_rate lnWater Ind3_ratio
            Pop_growth Waste_rate fin
  固定效应：城市FE + 年份FE
  标准误：城市层面聚类稳健标准误

  重要说明：
    本脚本在三步法中使用同一估计样本，即要求EEP、GF、PCR及所有控制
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
log using "$output_path/机制检验4_PCR减污降碳水平中介效应.log", replace

* ============================== 导入数据 ==============================
import excel "$data_path", firstrow clear
encode Cityname, gen(city_id)
xtset city_id Year

* ============================== 变量定义 ==============================
global y        "EEP"
global x_core   "GF"
global mediator "PCR"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

label var EEP "经济低碳转型"
label var GF  "绿色金融市场发展"
label var PCR "减污降碳水平"

capture confirm variable PCR
if _rc {
    display as error "变量PCR不存在，请先检查整合完成数据_Cleaned.xlsx。"
    exit 111
}

capture confirm numeric variable PCR
if _rc {
    destring PCR, replace ignore(",") force
}

* ============================== 样本处理 ==============================
egen miss_pcr_mech = rowmiss($y $x_core $mediator $controls)
gen sample_pcr = (miss_pcr_mech == 0)

display as text _n(2) "================================================"
display as text "PCR减污降碳水平中介效应估计样本"
display as text "================================================"
tab sample_pcr, missing

preserve
keep if sample_pcr == 1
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
summ $y $x_core $mediator $controls if sample_pcr == 1

display as text _n(2) "================================================"
display as text "核心变量相关系数（估计样本）"
display as text "================================================"
pwcorr $y $x_core $mediator if sample_pcr == 1, sig star(0.1)

* ============================== 回归分析 ==============================
eststo clear

* ── 模型1：总效应 GF -> EEP ──
eststo M1_Total: xtreg $y $x_core $controls i.Year if sample_pcr == 1, ///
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
display as text "模型1：总效应 GF -> EEP"
display as text "================================================"
display as result "GF 系数 = " %9.4f c_coef ///
    "  标准误 = " %9.4f c_se ///
    "  p = " %6.4f c_p ///
    "  R²_within = " %6.4f e(r2_w)

* ── 模型2：路径a GF -> PCR ──
eststo M2_PathA: xtreg $mediator $x_core $controls i.Year if sample_pcr == 1, ///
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
display as text "模型2：路径a GF -> PCR"
display as text "================================================"
display as result "GF 系数 = " %9.4f a_coef ///
    "  标准误 = " %9.4f a_se ///
    "  p = " %6.4f a_p ///
    "  R²_within = " %6.4f e(r2_w)

* ── 模型3：路径b PCR -> EEP + 直接效应 GF -> EEP ──
eststo M3_PathB: xtreg $y $x_core $mediator $controls i.Year if sample_pcr == 1, ///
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
display as text "模型3：路径b PCR -> EEP 与直接效应"
display as text "================================================"
display as result "PCR 系数 = " %9.4f b_coef ///
    "  标准误 = " %9.4f b_se ///
    "  p = " %6.4f b_p
display as result "GF 直接效应 = " %9.4f cprime_coef ///
    "  标准误 = " %9.4f cprime_se ///
    "  p = " %6.4f cprime_p ///
    "  R²_within = " %6.4f e(r2_w)

* ============================== 中介效应汇总 ==============================
display as text _n(2) "================================================"
display as text "PCR减污降碳水平中介效应汇总"
display as text "================================================"
display as result "路径a（GF -> PCR）       = " %9.6f a_coef "，p = " %6.4f a_p
display as result "路径b（PCR -> EEP）      = " %9.6f b_coef "，p = " %6.4f b_p
display as result "总效应c                 = " %9.6f c_coef "，p = " %6.4f c_p
display as result "直接效应c'              = " %9.6f cprime_coef "，p = " %6.4f cprime_p
display as result "间接效应a*b             = " %9.6f indirect
display as result "直接效应下降量c-c'      = " %9.6f direct_change
display as result "中介效应占比(a*b/c)     = " %9.4f med_ratio

if (a_p < 0.10 & b_p < 0.10 & a_coef > 0 & b_coef > 0 & indirect > 0) {
    display as result _n "结论：路径a与路径b均显著且间接效应为正，PCR减污降碳水平中介机制通过。"
}
else if (a_p < 0.10 & b_p < 0.10) {
    display as text _n "结论：路径a与路径b均显著，但方向与“GF提升PCR、PCR促进EEP”的正向机制预期不一致，不宜作为正向中介机制。"
}
else {
    display as text _n "结论：路径a或路径b未通过显著性检验，PCR中介机制证据不足。"
}

* ============================== 保存摘要结果 ==============================
preserve
clear
set obs 1
gen mediator = "PCR"
gen a_coef = a_coef
gen a_se = a_se
gen a_p = a_p
gen b_coef = b_coef
gen b_se = b_se
gen b_p = b_p
gen c_coef = c_coef
gen c_se = c_se
gen c_p = c_p
gen cprime_coef = cprime_coef
gen cprime_se = cprime_se
gen cprime_p = cprime_p
gen indirect = indirect
gen direct_change = direct_change
gen med_ratio = med_ratio
gen N_total = N_total
gen N_a = N_a
gen N_b = N_b
format a_coef a_se b_coef b_se c_coef c_se cprime_coef cprime_se indirect direct_change med_ratio %9.6f
format a_p b_p c_p cprime_p %9.4f
save "$output_path/机制检验4_PCR减污降碳水平中介效应_摘要.dta", replace
export delimited using "$output_path/机制检验4_PCR减污降碳水平中介效应_摘要.csv", replace
restore

* ============================== 输出回归表格 ==============================
esttab M1_Total M2_PathA M3_PathB using "$output_path/机制检验4_PCR减污降碳水平中介效应.rtf", ///
    replace ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    keep(GF PCR $controls) ///
    order(GF PCR $controls) ///
    stats(N n_city r2_w model_step city_fe year_fe indirect med_ratio direct_change, ///
        fmt(%9.0f %9.0f %9.4f %s %s %s %9.6f %9.4f %9.6f) ///
        labels("观测值" "城市数" "R²(within)" "模型步骤" "城市固定效应" "年份固定效应" ///
               "间接效应a*b" "中介效应占比" "直接效应下降量")) ///
    mtitles("(1) EEP" "(2) PCR" "(3) EEP") ///
    title("减污降碳水平(PCR)中介效应检验") ///
    addnotes("括号内为城市层面聚类稳健标准误" ///
             "*** p<0.01, ** p<0.05, * p<0.1" ///
             "三列回归均使用同一非缺失样本") ///
    compress nogaps

esttab M1_Total M2_PathA M3_PathB using "$output_path/机制检验4_PCR减污降碳水平中介效应.csv", ///
    replace ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    keep(GF PCR $controls) ///
    order(GF PCR $controls) ///
    stats(N n_city r2_w model_step city_fe year_fe indirect med_ratio direct_change, ///
        fmt(%9.0f %9.0f %9.4f %s %s %s %9.6f %9.4f %9.6f) ///
        labels("N" "N_city" "R2_within" "Step" "City_FE" "Year_FE" ///
               "Indirect" "Mediation_Ratio" "Direct_Change")) ///
    mtitles("Total" "Path_a" "Path_b") ///
    compress nogaps plain

display as result _n "PCR减污降碳水平中介效应检验完成 → $output_path/机制检验4_PCR减污降碳水平中介效应.rtf"
display as result "摘要结果 → $output_path/机制检验4_PCR减污降碳水平中介效应_摘要.csv"

log close
