/*==============================================================================
  双向固定效应回归（三）：绿色金融政策(GFP)对绿色金融市场(GF)的调节效应
  ──────────────────────────────────────────────────────────────────────────────
  研究问题：GFP是否调节GF对EEP的影响？
  即：绿色金融政策是否增强了绿色金融市场对经济低碳转型的促进作用？

  模型设定：
    EEP = α + β1·GF + β2·GFP + β3·GF×GFP + Controls + CityFE + YearFE + ε

  β3 > 0 且显著 → GFP正向调节GF对EEP的影响（政策增强了市场效应）
  β3 < 0 且显著 → GFP负向调节GF对EEP的影响
  β3 不显著     → 无调节效应

  ★ 关键操作：对GF和GFP进行均值中心化，以：
    (1) 降低交互项与主效应之间的多重共线性
    (2) 使主效应系数可解释为"在GFP均值水平上GF的边际效应"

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
* ★ 请根据实际路径修改 ★
global data_path "/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx"
global output_path "/Users/feiyang/Desktop/实证研究/"

log using "$output_path/回归3_GFP调节效应.log", replace

* ============================== 导入数据 ==============================
import excel "$data_path", firstrow clear
encode Cityname, gen(city_id)
xtset city_id Year

* ============================== 变量定义 ==============================
global y        "EEP"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

* ============================== 均值中心化 ==============================
* 中心化前保存原始均值，用于后续简单斜率分析
quietly summarize GF
scalar mean_GF = r(mean)
quietly summarize GFP
scalar mean_GFP = r(mean)

display as text "GF  均值 = " %9.4f mean_GF
display as text "GFP 均值 = " %9.4f mean_GFP

gen GF_c  = GF  - mean_GF
gen GFP_c = GFP - mean_GFP

* 生成交互项（基于中心化变量）
gen GF_x_GFP = GF_c * GFP_c

* ============================== 回归分析 ==============================
eststo clear

* ── 模型1：仅主效应（无交互项），无控制变量 ──
eststo M1: xtreg $y GF_c GFP_c i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd local interaction "No"

* ── 模型2：主效应 + 交互项，无控制变量 ──
eststo M2: xtreg $y GF_c GFP_c GF_x_GFP i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd local interaction "Yes"

* ── 模型3：主效应（无交互项），全控制变量 ──
eststo M3: xtreg $y GF_c GFP_c $controls i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd local interaction "No"

* ── 模型4：主效应 + 交互项，全控制变量（核心模型）──
eststo M4: xtreg $y GF_c GFP_c GF_x_GFP $controls i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd local interaction "Yes"

display as text _n(2) "================================================"
display as text "核心结果：模型4（全控制 + 交互项）"
display as text "================================================"
display as result "GF_c   系数 = " %9.4f _b[GF_c]   "  p = " %6.4f 2*ttail(e(df_r), abs(_b[GF_c]/_se[GF_c]))
display as result "GFP_c  系数 = " %9.4f _b[GFP_c]  "  p = " %6.4f 2*ttail(e(df_r), abs(_b[GFP_c]/_se[GFP_c]))
display as result "交互项 系数 = " %9.4f _b[GF_x_GFP] "  p = " %6.4f 2*ttail(e(df_r), abs(_b[GF_x_GFP]/_se[GF_x_GFP]))
display as result "R²_within = " %6.4f e(r2_w)

* ============================== 简单斜率分析 ==============================
* 在GFP高/低水平（均值±1SD）下，GF对EEP的边际效应
display as text _n(2) "================================================"
display as text "简单斜率分析"
display as text "================================================"

quietly summarize GFP_c
local sd_gfp = r(sd)
local gfp_high = `sd_gfp'    // GFP = 均值 + 1SD
local gfp_low  = -`sd_gfp'   // GFP = 均值 - 1SD

* 从模型4提取系数
quietly xtreg $y GF_c GFP_c GF_x_GFP $controls i.Year, fe vce(cluster city_id)

* GFP高水平时 GF 的边际效应 = β_GF + β_interaction × GFP_high
local slope_high = _b[GF_c] + _b[GF_x_GFP] * `gfp_high'
local se_high = sqrt(_se[GF_c]^2 + (_b[GF_x_GFP]^2 * 0 + 2 * `gfp_high' * _se[GF_c] * _se[GF_x_GFP]))

* 用 lincom 精确计算标准误和p值
display as text _n "GFP = 均值+1SD 时，GF的边际效应："
lincom GF_c + GF_x_GFP * `gfp_high'

display as text _n "GFP = 均值-1SD 时，GF的边际效应："
lincom GF_c + GF_x_GFP * `gfp_low'

display as text _n "GFP = 均值 时，GF的边际效应："
lincom GF_c

* ============================== 输出回归表格 ==============================
esttab M1 M2 M3 M4 using "$output_path/回归3_GFP调节效应.rtf", ///
    replace ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w interaction city_fe year_fe, ///
        fmt(%9.0f %9.4f %s %s %s) ///
        labels("观测值" "R²(within)" "交互项" "城市固定效应" "年份固定效应")) ///
    mtitles("(1)" "(2)" "(3)" "(4)") ///
    title("绿色金融政策(GFP)对绿色金融市场(GF)的调节效应") ///
    addnotes("GF和GFP已均值中心化" ///
             "交互项 = GF_c × GFP_c" ///
             "括号内为城市层面聚类稳健标准误" ///
             "*** p<0.01, ** p<0.05, * p<0.1") ///
    compress nogaps

esttab M1 M2 M3 M4 using "$output_path/回归3_GFP调节效应.csv", ///
    replace b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w interaction city_fe year_fe, fmt(%9.0f %9.4f %s %s %s) ///
    labels("N" "R2_within" "Interaction" "City_FE" "Year_FE")) ///
    mtitles("M1" "M2" "M3" "M4") compress nogaps plain

display as result _n "回归3完成 → $output_path/回归3_GFP调节效应.rtf"

log close
