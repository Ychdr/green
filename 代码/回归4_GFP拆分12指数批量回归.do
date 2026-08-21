/*==============================================================================
  GFP拆分指数批量回归：12个指数的主效应、调节效应、滞后一期主效应
  ──────────────────────────────────────────────────────────────────────────────
  参照：
    1. 回归2_GFP主效应.do
    2. 回归3_GFP调节效应.do
    3. 回归2_GFP滞后一期主效应.do

  输出：
    - 回归4_GFP拆分12指数_批量回归结果.xlsx
      Sheet: main_effect, moderation, lag_effect, sample_summary
    - 回归4_GFP拆分12指数_批量回归结果.csv
    - 三张核心模型RTF/CSV表
==============================================================================*/

clear all
set more off
set matsize 10000
set maxvar 10000

* ============================== 路径设置 ==============================
global data_path "/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx"
global output_path "/Users/feiyang/Desktop/实证研究/"

capture log close
log using "$output_path/回归4_GFP拆分12指数批量回归.log", replace

* ============================== 导入数据 ==============================
import excel "$data_path", firstrow clear
encode Cityname, gen(city_id)
xtset city_id Year

* ============================== 变量定义 ==============================
global y        "EEP"
global gf       "GF"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

global gfp_indices "GFP_finance GFP_pressure GFP_finance_raw GFP_pressure_raw GFP_finance_mm GFP_pressure_mm GFP_finance_win GFP_pressure_win GFP_finance_rank GFP_pressure_rank GFP_finance_year_rank GFP_pressure_year_rank"

* ============================== 样本检查 ==============================
preserve
contract Year
rename _freq N
export excel using "$output_path/回归4_GFP拆分12指数_批量回归结果.xlsx", ///
    sheet("sample_summary") firstrow(variables) replace
restore

display as result _n "===== 样本概况 ====="
display as result "观测值: " _N
quietly levelsof city_id, local(city_levels)
local city_n : word count `city_levels'
display as result "城市数: `city_n'"
summarize Year
display as result "年份范围: " %4.0f r(min) "-" %4.0f r(max)

* ============================== 结果容器 ==============================
tempfile main_results moderation_results lag_results all_results

postfile main_post str32 index_name str12 model ///
    double b se p N r2_w using `main_results', replace

postfile moderation_post str32 index_name str12 model ///
    double b_policy se_policy p_policy b_gf se_gf p_gf b_inter se_inter p_inter N r2_w ///
    double slope_low se_low p_low slope_mean se_mean p_mean slope_high se_high p_high ///
    using `moderation_results', replace

postfile lag_post str32 index_name str12 model ///
    double b se p N r2_w lag_nonmissing using `lag_results', replace

* ============================== 批量回归 ==============================
eststo clear
local main_models ""
local moderation_models ""
local lag_models ""

foreach x of global gfp_indices {
    display as text _n(2) "================================================"
    display as text "正在回归指数：`x'"
    display as text "================================================"

    * ------------------------------ 主效应：模型1-3 ------------------------------
    quietly xtreg $y `x' i.Year, fe vce(cluster city_id)
    local p = 2*ttail(e(df_r), abs(_b[`x']/_se[`x']))
    post main_post ("`x'") ("M1") (_b[`x']) (_se[`x']) (`p') (e(N)) (e(r2_w))

    quietly xtreg $y `x' GDP_growth lnFDI Ind3_ratio fin i.Year, fe vce(cluster city_id)
    local p = 2*ttail(e(df_r), abs(_b[`x']/_se[`x']))
    post main_post ("`x'") ("M2") (_b[`x']) (_se[`x']) (`p') (e(N)) (e(r2_w))

    eststo MAIN_`x': quietly xtreg $y `x' $controls i.Year, fe vce(cluster city_id)
    local p = 2*ttail(e(df_r), abs(_b[`x']/_se[`x']))
    post main_post ("`x'") ("M3_full") (_b[`x']) (_se[`x']) (`p') (e(N)) (e(r2_w))
    estadd local city_fe "Yes"
    estadd local year_fe "Yes"
    local main_models "`main_models' MAIN_`x'"

    * ------------------------------ 调节效应：模型1-4 ------------------------------
    capture drop GF_c X_c GF_x_X
    quietly summarize $gf
    scalar mean_GF_loop = r(mean)
    quietly summarize `x'
    scalar mean_X_loop = r(mean)
    gen GF_c = $gf - mean_GF_loop
    gen X_c = `x' - mean_X_loop
    gen GF_x_X = GF_c * X_c

    quietly xtreg $y GF_c X_c i.Year, fe vce(cluster city_id)
    local p_x = 2*ttail(e(df_r), abs(_b[X_c]/_se[X_c]))
    local p_gf = 2*ttail(e(df_r), abs(_b[GF_c]/_se[GF_c]))
    post moderation_post ("`x'") ("M1") ///
        (_b[X_c]) (_se[X_c]) (`p_x') (_b[GF_c]) (_se[GF_c]) (`p_gf') ///
        (.) (.) (.) (e(N)) (e(r2_w)) ///
        (.) (.) (.) (.) (.) (.) (.) (.) (.)

    quietly xtreg $y GF_c X_c GF_x_X i.Year, fe vce(cluster city_id)
    local p_x = 2*ttail(e(df_r), abs(_b[X_c]/_se[X_c]))
    local p_gf = 2*ttail(e(df_r), abs(_b[GF_c]/_se[GF_c]))
    local p_int = 2*ttail(e(df_r), abs(_b[GF_x_X]/_se[GF_x_X]))
    post moderation_post ("`x'") ("M2") ///
        (_b[X_c]) (_se[X_c]) (`p_x') (_b[GF_c]) (_se[GF_c]) (`p_gf') ///
        (_b[GF_x_X]) (_se[GF_x_X]) (`p_int') (e(N)) (e(r2_w)) ///
        (.) (.) (.) (.) (.) (.) (.) (.) (.)

    quietly xtreg $y GF_c X_c $controls i.Year, fe vce(cluster city_id)
    local p_x = 2*ttail(e(df_r), abs(_b[X_c]/_se[X_c]))
    local p_gf = 2*ttail(e(df_r), abs(_b[GF_c]/_se[GF_c]))
    post moderation_post ("`x'") ("M3_full") ///
        (_b[X_c]) (_se[X_c]) (`p_x') (_b[GF_c]) (_se[GF_c]) (`p_gf') ///
        (.) (.) (.) (e(N)) (e(r2_w)) ///
        (.) (.) (.) (.) (.) (.) (.) (.) (.)

    eststo MOD_`x': quietly xtreg $y GF_c X_c GF_x_X $controls i.Year, fe vce(cluster city_id)
    local p_x = 2*ttail(e(df_r), abs(_b[X_c]/_se[X_c]))
    local p_gf = 2*ttail(e(df_r), abs(_b[GF_c]/_se[GF_c]))
    local p_int = 2*ttail(e(df_r), abs(_b[GF_x_X]/_se[GF_x_X]))
    quietly summarize X_c if e(sample)
    local sd_x = r(sd)
    quietly lincom GF_c + GF_x_X * (-`sd_x')
    local slope_low = r(estimate)
    local se_low = r(se)
    local p_low = r(p)
    quietly lincom GF_c
    local slope_mean = r(estimate)
    local se_mean = r(se)
    local p_mean = r(p)
    quietly lincom GF_c + GF_x_X * (`sd_x')
    local slope_high = r(estimate)
    local se_high = r(se)
    local p_high = r(p)
    post moderation_post ("`x'") ("M4_inter") ///
        (_b[X_c]) (_se[X_c]) (`p_x') (_b[GF_c]) (_se[GF_c]) (`p_gf') ///
        (_b[GF_x_X]) (_se[GF_x_X]) (`p_int') (e(N)) (e(r2_w)) ///
        (`slope_low') (`se_low') (`p_low') ///
        (`slope_mean') (`se_mean') (`p_mean') ///
        (`slope_high') (`se_high') (`p_high')
    estadd local city_fe "Yes"
    estadd local year_fe "Yes"
    estadd local interaction "Yes"
    local moderation_models "`moderation_models' MOD_`x'"

    capture drop GF_c X_c GF_x_X

    * ------------------------------ 滞后一期主效应：模型1-3 ------------------------------
    capture drop L1_X
    gen L1_X = L.`x'
    quietly count if !missing(L1_X)
    local lag_n = r(N)

    quietly xtreg $y L1_X i.Year, fe vce(cluster city_id)
    local p = 2*ttail(e(df_r), abs(_b[L1_X]/_se[L1_X]))
    post lag_post ("`x'") ("M1") (_b[L1_X]) (_se[L1_X]) (`p') (e(N)) (e(r2_w)) (`lag_n')

    quietly xtreg $y L1_X GDP_growth lnFDI Ind3_ratio fin i.Year, fe vce(cluster city_id)
    local p = 2*ttail(e(df_r), abs(_b[L1_X]/_se[L1_X]))
    post lag_post ("`x'") ("M2") (_b[L1_X]) (_se[L1_X]) (`p') (e(N)) (e(r2_w)) (`lag_n')

    eststo LAG_`x': quietly xtreg $y L1_X $controls i.Year, fe vce(cluster city_id)
    local p = 2*ttail(e(df_r), abs(_b[L1_X]/_se[L1_X]))
    post lag_post ("`x'") ("M3_full") (_b[L1_X]) (_se[L1_X]) (`p') (e(N)) (e(r2_w)) (`lag_n')
    estadd local city_fe "Yes"
    estadd local year_fe "Yes"
    local lag_models "`lag_models' LAG_`x'"

    capture drop L1_X
}

postclose main_post
postclose moderation_post
postclose lag_post

* ============================== 导出结果数据 ==============================
use `main_results', clear
export excel using "$output_path/回归4_GFP拆分12指数_批量回归结果.xlsx", ///
    sheet("main_effect") firstrow(variables) sheetreplace
export delimited using "$output_path/回归4_GFP拆分12指数_主效应汇总.csv", replace

use `moderation_results', clear
export excel using "$output_path/回归4_GFP拆分12指数_批量回归结果.xlsx", ///
    sheet("moderation") firstrow(variables) sheetreplace
export delimited using "$output_path/回归4_GFP拆分12指数_调节效应汇总.csv", replace

use `lag_results', clear
export excel using "$output_path/回归4_GFP拆分12指数_批量回归结果.xlsx", ///
    sheet("lag_effect") firstrow(variables) sheetreplace
export delimited using "$output_path/回归4_GFP拆分12指数_滞后一期汇总.csv", replace

* 合并为长表，便于快速筛选
use `main_results', clear
gen regression_type = "main_effect"
rename b b_policy
rename se se_policy
rename p p_policy
gen b_gf = .
gen se_gf = .
gen p_gf = .
gen b_inter = .
gen se_inter = .
gen p_inter = .
gen lag_nonmissing = .
save `all_results', replace

use `moderation_results', clear
gen regression_type = "moderation"
gen lag_nonmissing = .
append using `all_results'
save `all_results', replace

use `lag_results', clear
gen regression_type = "lag_effect"
rename b b_policy
rename se se_policy
rename p p_policy
gen b_gf = .
gen se_gf = .
gen p_gf = .
gen b_inter = .
gen se_inter = .
gen p_inter = .
gen slope_low = .
gen se_low = .
gen p_low = .
gen slope_mean = .
gen se_mean = .
gen p_mean = .
gen slope_high = .
gen se_high = .
gen p_high = .
append using `all_results'
order regression_type index_name model b_policy se_policy p_policy b_gf se_gf p_gf b_inter se_inter p_inter slope_low se_low p_low slope_mean se_mean p_mean slope_high se_high p_high N r2_w lag_nonmissing
export delimited using "$output_path/回归4_GFP拆分12指数_批量回归结果.csv", replace

* ============================== 核心模型表 ==============================
esttab `main_models' using "$output_path/回归4_GFP拆分12指数_主效应全控制.rtf", ///
    replace keep($gfp_indices) b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, fmt(%9.0f %9.4f %s %s) ///
    labels("观测值" "R²(within)" "城市固定效应" "年份固定效应")) ///
    mtitles($gfp_indices) title("GFP拆分指数主效应：全控制模型") compress nogaps

esttab `main_models' using "$output_path/回归4_GFP拆分12指数_主效应全控制.csv", ///
    replace keep($gfp_indices) b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, fmt(%9.0f %9.4f %s %s) ///
    labels("N" "R2_within" "City_FE" "Year_FE")) ///
    mtitles($gfp_indices) compress nogaps plain

esttab `moderation_models' using "$output_path/回归4_GFP拆分12指数_调节效应核心模型.rtf", ///
    replace keep(GF_c X_c GF_x_X) b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w interaction city_fe year_fe, fmt(%9.0f %9.4f %s %s %s) ///
    labels("观测值" "R²(within)" "交互项" "城市固定效应" "年份固定效应")) ///
    mtitles($gfp_indices) title("GFP拆分指数调节效应：全控制+交互项模型") compress nogaps

esttab `moderation_models' using "$output_path/回归4_GFP拆分12指数_调节效应核心模型.csv", ///
    replace keep(GF_c X_c GF_x_X) b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w interaction city_fe year_fe, fmt(%9.0f %9.4f %s %s %s) ///
    labels("N" "R2_within" "Interaction" "City_FE" "Year_FE")) ///
    mtitles($gfp_indices) compress nogaps plain

esttab `lag_models' using "$output_path/回归4_GFP拆分12指数_滞后一期全控制.rtf", ///
    replace keep(L1_X) b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, fmt(%9.0f %9.4f %s %s) ///
    labels("观测值" "R²(within)" "城市固定效应" "年份固定效应")) ///
    mtitles($gfp_indices) title("GFP拆分指数滞后一期主效应：全控制模型") compress nogaps

esttab `lag_models' using "$output_path/回归4_GFP拆分12指数_滞后一期全控制.csv", ///
    replace keep(L1_X) b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w city_fe year_fe, fmt(%9.0f %9.4f %s %s) ///
    labels("N" "R2_within" "City_FE" "Year_FE")) ///
    mtitles($gfp_indices) compress nogaps plain

display as result _n "批量回归完成 → $output_path/回归4_GFP拆分12指数_批量回归结果.xlsx"

log close
