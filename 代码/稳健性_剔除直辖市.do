/*==============================================================================
  稳健性检验：剔除四个直辖市后的回归分析
  ──────────────────────────────────────────────────────────────────────────────
  剔除城市：北京市、上海市、天津市、重庆市
  
  包含三个部分：
  (1) GF主效应（剔除直辖市）
  (2) GFP主效应（剔除直辖市）
  (3) GFP调节效应（剔除直辖市）
  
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

log using "$output_path/稳健性_剔除直辖市.log", replace

* ============================== 导入数据 ==============================
import excel "$data_path", firstrow clear

* ============================== 剔除四个直辖市 ==============================
drop if Cityname == "北京市" | Cityname == "上海市" | Cityname == "天津市" | Cityname == "重庆市"

display as result _n "剔除直辖市后观测值数量：" _N
tab Cityname

encode Cityname, gen(city_id)
xtset city_id Year

* ============================== 变量定义 ==============================
global y        "EEP"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

* ==============================================================================
*  第一部分：GF主效应（剔除直辖市）
* ==============================================================================

display as result _n(2) "========================================"
display as result "第一部分：GF主效应（剔除直辖市）"
display as result "========================================"

global x_core "GF"

eststo clear

* ── 模型1：无控制变量 ──
eststo GF_M1: xtreg $y $x_core i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

* ── 模型2：经济与环境控制 ──
eststo GF_M2: xtreg $y $x_core GDP_growth lnFDI Ind3_ratio fin i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

* ── 模型3：全控制变量 ──
eststo GF_M3: xtreg $y $x_core $controls i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

display as text _n "模型3（全控制）：GF 系数 = " %9.4f _b[$x_core] ///
    "  p值 = " %6.4f 2*ttail(e(df_r), abs(_b[$x_core]/_se[$x_core])) ///
    "  R²_within = " %6.4f e(r2_w)

* ============================== 输出GF回归表格 ==============================
esttab GF_M1 GF_M2 GF_M3 using "$output_path/稳健性_剔除直辖市_GF主效应.rtf", ///
    replace ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, ///
        fmt(%9.0f %9.4f %s %s) ///
        labels("观测值" "R²(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("(1)" "(2)" "(3)") ///
    title("稳健性检验：剔除直辖市后GF对EEP的影响") ///
    addnotes("剔除城市：北京、上海、天津、重庆" ///
             "括号内为城市层面聚类稳健标准误" ///
             "*** p<0.01, ** p<0.05, * p<0.1") ///
    compress nogaps

esttab GF_M1 GF_M2 GF_M3 using "$output_path/稳健性_剔除直辖市_GF主效应.csv", ///
    replace b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, fmt(%9.0f %9.4f %s %s) ///
    labels("N" "R2_within" "City_FE" "Year_FE")) ///
    mtitles("M1" "M2" "M3") compress nogaps plain

display as result _n "GF主效应完成 → $output_path/稳健性_剔除直辖市_GF主效应.rtf"

* ==============================================================================
*  第二部分：GFP主效应（剔除直辖市）
* ==============================================================================

display as result _n(2) "========================================"
display as result "第二部分：GFP主效应（剔除直辖市）"
display as result "========================================"

global x_core "GFP"

eststo clear

* ── 模型1：无控制变量 ──
eststo GFP_M1: xtreg $y $x_core i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

* ── 模型2：经济与环境控制 ──
eststo GFP_M2: xtreg $y $x_core GDP_growth lnFDI Ind3_ratio fin i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

* ── 模型3：全控制变量 ──
eststo GFP_M3: xtreg $y $x_core $controls i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"

display as text _n "模型3（全控制）：GFP 系数 = " %9.4f _b[$x_core] ///
    "  p值 = " %6.4f 2*ttail(e(df_r), abs(_b[$x_core]/_se[$x_core])) ///
    "  R²_within = " %6.4f e(r2_w)

* ============================== 输出GFP回归表格 ==============================
esttab GFP_M1 GFP_M2 GFP_M3 using "$output_path/稳健性_剔除直辖市_GFP主效应.rtf", ///
    replace ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, ///
        fmt(%9.0f %9.4f %s %s) ///
        labels("观测值" "R²(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("(1)" "(2)" "(3)") ///
    title("稳健性检验：剔除直辖市后GFP对EEP的影响") ///
    addnotes("剔除城市：北京、上海、天津、重庆" ///
             "括号内为城市层面聚类稳健标准误" ///
             "*** p<0.01, ** p<0.05, * p<0.1") ///
    compress nogaps

esttab GFP_M1 GFP_M2 GFP_M3 using "$output_path/稳健性_剔除直辖市_GFP主效应.csv", ///
    replace b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, fmt(%9.0f %9.4f %s %s) ///
    labels("N" "R2_within" "City_FE" "Year_FE")) ///
    mtitles("M1" "M2" "M3") compress nogaps plain

display as result _n "GFP主效应完成 → $output_path/稳健性_剔除直辖市_GFP主效应.rtf"

* ==============================================================================
*  第三部分：GFP调节效应（剔除直辖市）
* ==============================================================================

display as result _n(2) "========================================"
display as result "第三部分：GFP调节效应（剔除直辖市）"
display as result "========================================"

* ============================== 均值中心化 ==============================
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

eststo clear

* ── 模型1：仅主效应（无交互项），无控制变量 ──
eststo INT_M1: xtreg $y GF_c GFP_c i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd local interaction "No"

* ── 模型2：主效应 + 交互项，无控制变量 ──
eststo INT_M2: xtreg $y GF_c GFP_c GF_x_GFP i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd local interaction "Yes"

* ── 模型3：主效应（无交互项），全控制变量 ──
eststo INT_M3: xtreg $y GF_c GFP_c $controls i.Year, fe vce(cluster city_id)
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd local interaction "No"

* ── 模型4：主效应 + 交互项，全控制变量（核心模型）──
eststo INT_M4: xtreg $y GF_c GFP_c GF_x_GFP $controls i.Year, fe vce(cluster city_id)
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

* ============================== 输出调节效应回归表格 ==============================
esttab INT_M1 INT_M2 INT_M3 INT_M4 using "$output_path/稳健性_剔除直辖市_GFP调节效应.rtf", ///
    replace ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w interaction city_fe year_fe, ///
        fmt(%9.0f %9.4f %s %s %s) ///
        labels("观测值" "R²(within)" "交互项" "城市固定效应" "年份固定效应")) ///
    mtitles("(1)" "(2)" "(3)" "(4)") ///
    title("稳健性检验：剔除直辖市后GFP对GF的调节效应") ///
    addnotes("剔除城市：北京、上海、天津、重庆" ///
             "GF和GFP已均值中心化" ///
             "交互项 = GF_c × GFP_c" ///
             "括号内为城市层面聚类稳健标准误" ///
             "*** p<0.01, ** p<0.05, * p<0.1") ///
    compress nogaps

esttab INT_M1 INT_M2 INT_M3 INT_M4 using "$output_path/稳健性_剔除直辖市_GFP调节效应.csv", ///
    replace b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w interaction city_fe year_fe, fmt(%9.0f %9.4f %s %s %s) ///
    labels("N" "R2_within" "Interaction" "City_FE" "Year_FE")) ///
    mtitles("M1" "M2" "M3" "M4") compress nogaps plain

display as result _n "GFP调节效应完成 → $output_path/稳健性_剔除直辖市_GFP调节效应.rtf"

* ==============================================================================
*  完成
* ==============================================================================
display as result _n(2) "========================================"
display as result "稳健性检验（剔除直辖市）全部完成"
display as result "========================================"
display as result "输出文件："
display as result "  1. $output_path/稳健性_剔除直辖市_GF主效应.rtf"
display as result "  2. $output_path/稳健性_剔除直辖市_GFP主效应.rtf"
display as result "  3. $output_path/稳健性_剔除直辖市_GFP调节效应.rtf"

log close
