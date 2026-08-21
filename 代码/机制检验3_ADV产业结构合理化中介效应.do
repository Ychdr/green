/*==============================================================================
  双向固定效应回归：机制检验（六）产业结构合理化(ADV)中介效应
  ──────────────────────────────────────────────────────────────────────────────
  论文题目：绿色金融对我国经济低碳转型的影响及机制研究

  研究问题：
    绿色金融市场发展(GF)是否通过提升产业结构合理化水平(ADV)，
    进而促进经济低碳转型(EEP)？

  变量口径：
    本脚本直接调用整合完成数据_Cleaned.xlsx中的ADV变量。
    当前ADV为产业结构合理化原始指数的负数，即：
      ADV = -产业结构合理化原始指数
    原始产业结构合理化指数越小，表示产业结构越合理；因此ADV数值越大，
    表示产业结构合理化水平越高。

  机制逻辑：
    GF → ADV → EEP
    绿色金融通过优化金融资源配置、抑制高耗能低效率产业过度扩张、
    引导要素向绿色高效部门流动，提高产业结构合理化水平，进而推动
    经济低碳转型。

  三步法模型：
    (1) EEP = c·GF + Controls + CityFE + YearFE + ε
    (2) ADV = a·GF + Controls + CityFE + YearFE + ε
    (3) EEP = c'·GF + b·ADV + Controls + CityFE + YearFE + ε

  判断标准：
    1. 总效应c显著；
    2. 路径a显著且为正：绿色金融提升产业结构合理化水平；
    3. 路径b显著且为正：产业结构合理化促进低碳转型；
    4. 间接效应a*b为正，且加入ADV后GF直接效应下降。

  被解释变量：EEP
  核心解释变量：GF
  中介变量：ADV
  控制变量：GDP_growth lnFDI Solid_rate lnWater Ind3_ratio
            Pop_growth Waste_rate fin
  固定效应：城市FE + 年份FE
  标准误：城市层面聚类稳健标准误

  重要说明：
    本脚本在三步法中使用同一估计样本，即要求EEP、GF、ADV及所有控制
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
log using "$output_path/机制检验6_ADV产业结构合理化中介效应.log", replace

* ============================== 导入数据 ==============================
import excel "$data_path", firstrow clear
encode Cityname, gen(city_id)
xtset city_id Year

* ============================== 变量定义 ==============================
global y        "EEP"
global x_core   "GF"
global mediator "ADV"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

label var EEP "经济低碳转型"
label var GF  "绿色金融市场发展"
label var ADV "产业结构合理化水平"

capture confirm variable ADV
if _rc {
    display as error "变量ADV不存在，请先检查整合完成数据_Cleaned.xlsx。"
    exit 111
}

capture confirm numeric variable ADV
if _rc {
    destring ADV, replace ignore(",") force
}

* ============================== 样本处理 ==============================
egen miss_adv_mech = rowmiss($y $x_core $mediator $controls)
gen sample_adv = (miss_adv_mech == 0)

display as text _n(2) "================================================"
display as text "ADV产业结构合理化中介效应估计样本"
display as text "================================================"
tab sample_adv, missing

preserve
keep if sample_adv == 1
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
summ $y $x_core $mediator $controls if sample_adv == 1

display as text _n(2) "================================================"
display as text "核心变量相关系数（估计样本）"
display as text "================================================"
pwcorr $y $x_core $mediator if sample_adv == 1, sig star(0.1)

* ============================== 回归分析 ==============================
eststo clear

* ── 模型1：总效应 GF -> EEP ──
eststo M1_Total: xtreg $y $x_core $controls i.Year if sample_adv == 1, ///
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

* ── 模型2：路径a GF -> ADV ──
eststo M2_PathA: xtreg $mediator $x_core $controls i.Year if sample_adv == 1, ///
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
display as text "模型2：路径a GF -> ADV"
display as text "================================================"
display as result "GF 系数 = " %9.4f a_coef ///
    "  标准误 = " %9.4f a_se ///
    "  p = " %6.4f a_p ///
    "  R²_within = " %6.4f e(r2_w)

* ── 模型3：路径b ADV -> EEP + 直接效应 GF -> EEP ──
eststo M3_PathB: xtreg $y $x_core $mediator $controls i.Year if sample_adv == 1, ///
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
display as text "模型3：路径b ADV -> EEP 与直接效应"
display as text "================================================"
display as result "ADV 系数 = " %9.4f b_coef ///
    "  标准误 = " %9.4f b_se ///
    "  p = " %6.4f b_p
display as result "GF 直接效应 = " %9.4f cprime_coef ///
    "  标准误 = " %9.4f cprime_se ///
    "  p = " %6.4f cprime_p ///
    "  R²_within = " %6.4f e(r2_w)

* ============================== 中介效应汇总 ==============================
display as text _n(2) "================================================"
display as text "ADV产业结构合理化中介效应汇总"
display as text "================================================"
display as result "路径a（GF -> ADV）       = " %9.6f a_coef "，p = " %6.4f a_p
display as result "路径b（ADV -> EEP）      = " %9.6f b_coef "，p = " %6.4f b_p
display as result "总效应c                 = " %9.6f c_coef "，p = " %6.4f c_p
display as result "直接效应c'              = " %9.6f cprime_coef "，p = " %6.4f cprime_p
display as result "间接效应a*b             = " %9.6f indirect
display as result "直接效应下降量c-c'      = " %9.6f direct_change
display as result "中介效应占比(a*b/c)     = " %9.4f med_ratio

if (a_p < 0.10 & b_p < 0.10 & indirect > 0) {
    display as result _n "结论：路径a与路径b均显著且间接效应为正，ADV产业结构合理化中介机制通过。"
}
else {
    display as error _n "结论：路径a、路径b或间接效应方向未满足要求，ADV产业结构合理化中介机制未通过。"
}

* ============================== 输出摘要文件 ==============================
preserve
clear
set obs 1
gen str20 mediator = "ADV"
gen str60 mediator_name = "产业结构合理化水平"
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
export delimited using "$output_path/机制检验6_ADV产业结构合理化中介效应_摘要.csv", replace
save "$output_path/机制检验6_ADV产业结构合理化中介效应_摘要.dta", replace
restore

* ============================== 输出回归表格 ==============================
esttab M1_Total M2_PathA M3_PathB using "$output_path/机制检验6_ADV产业结构合理化中介效应.rtf", ///
    replace ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    keep(GF ADV $controls) ///
    order(GF ADV $controls) ///
    stats(N n_city r2_w indirect med_ratio direct_change model_step city_fe year_fe, ///
        fmt(%9.0f %9.0f %9.4f %9.6f %9.4f %9.6f %s %s %s) ///
        labels("观测值" "城市数" "R²(within)" "间接效应a×b" ///
               "中介效应占比" "直接效应下降量" "模型步骤" ///
               "城市固定效应" "年份固定效应")) ///
    mtitles("(1) EEP" "(2) ADV" "(3) EEP") ///
    title("机制检验：产业结构合理化(ADV)中介效应") ///
    addnotes("括号内为城市层面聚类稳健标准误" ///
             "三列回归均使用同一估计样本" ///
             "ADV为产业结构合理化原始指数的负数，数值越大表示产业结构越合理" ///
             "中介效应占比 = (GF->ADV系数 × ADV->EEP系数) / 总效应" ///
             "*** p<0.01, ** p<0.05, * p<0.1") ///
    compress nogaps

esttab M1_Total M2_PathA M3_PathB using "$output_path/机制检验6_ADV产业结构合理化中介效应.csv", ///
    replace ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    keep(GF ADV $controls) ///
    order(GF ADV $controls) ///
    stats(N n_city r2_w indirect med_ratio direct_change model_step city_fe year_fe, ///
        fmt(%9.0f %9.0f %9.4f %9.6f %9.4f %9.6f %s %s %s) ///
        labels("N" "Cities" "R2_within" "Indirect_ab" "Mediation_ratio" ///
               "Direct_change" "Step" "City_FE" "Year_FE")) ///
    mtitles("Total" "Path-a" "Path-b") ///
    compress nogaps plain

display as result _n "ADV产业结构合理化中介效应检验完成 → $output_path/机制检验6_ADV产业结构合理化中介效应.rtf"
display as result "摘要结果 → $output_path/机制检验6_ADV产业结构合理化中介效应_摘要.csv"

log close
