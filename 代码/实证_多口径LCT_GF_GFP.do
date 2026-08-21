/*=============================================================================
  多口径经济低碳转型（LCT）与绿色金融（GF/GFP）实证

  目的：
    1. 同时报告水平状态、动态进程和生产率变化三类结果；
    2. 所有主时序模型均以基期t的GF/GFP解释t到未来期的转型；
    3. 终点版结果配合一期滞后解释变量仅作时序恒等/兼容核验；
    4. 同时报告模型自身样本和同类指标共同样本；
    5. 不按符号、p值或显著性筛选指标、样本和模型。

  数据：
    - GF/GFP及控制变量唯一来源：整合完成数据_Cleaned.xlsx
    - 新LCT测度：LCT多口径重构与回归结果/多口径LCT_测算面板.csv

  估计：城市固定效应 + 年份固定效应；城市层面聚类稳健标准误。
  注意：2012年人为设置为1的展示值不得进入GML或终点版进程回归。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

global project  "/Users/feiyang/Desktop/实证研究"
global code     "$project/代码"
global cleaned  "$project/整合完成数据_Cleaned.xlsx"
global out      "$project/LCT多口径重构与回归结果"
global measure  "$out/多口径LCT_测算面板.csv"

global partial_controls "GDP_growth lnFDI Ind3_ratio fin"
global full_controls    "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"
global lag_partial_controls "L1_GDP_growth L1_lnFDI L1_Ind3_ratio L1_fin"
global lag_full_controls    "L1_GDP_growth L1_lnFDI L1_Solid_rate L1_lnWater L1_Ind3_ratio L1_Pop_growth L1_Waste_rate L1_fin"

capture mkdir "$out"
capture log close _all
log using "$out/实证_多口径LCT_GF_GFP.log", replace text name(multilct)

display as result "===== 0. 文件存在性 ====="
confirm file "$cleaned"
confirm file "$measure"

/*---------------------- 1. 导入并标准化测算面板 -----------------------*/
display as result "===== 1. 导入多口径LCT测算面板 ====="
import delimited using "$measure", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble

confirm variable Provname Cityname Year
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
quietly count
scalar MEASURE_N = r(N)
egen byte __measure_citytag = tag(Provname Cityname)
quietly count if __measure_citytag
scalar MEASURE_CITIES = r(N)
drop __measure_citytag

* 若测算文件携带GF/GFP副本，先改名，稍后与Cleaned冻结值严格逐项核对。
capture confirm variable GF
if !_rc rename GF GF_measure
capture confirm variable GFP
if !_rc rename GFP GFP_measure

* 变量名适配程序：仅允许预先列明的同义名称，不进行模糊匹配。
tempname maph
postfile `maph' str32 expected_name str32 source_name str16 family ///
    str24 timing_definition using "$out/变量名适配记录.dta", replace
global MAPH "`maph'"

capture program drop standardize_lct_name
program define standardize_lct_name
    args target family timing aliases
    local actual ""
    capture confirm variable `target'
    if !_rc local actual "`target'"
    if `"`actual'"' == "" {
        foreach candidate of local aliases {
            capture confirm variable `candidate'
            if !_rc & `"`actual'"' == "" {
                rename `candidate' `target'
                local actual "`candidate'"
            }
        }
    }
    if `"`actual'"' == "" {
        display as error "缺少测算变量 `target'；允许的同义名：`aliases'"
        exit 111
    }
    post $MAPH ("`target'") ("`actual'") ("`family'") ("`timing'")
    display as text "变量适配：`actual' -> `target'"
end

standardize_lct_name LCT_state "state" "year_t_level" ///
    "LCT_level LCT_state_main LCT_state_real"
standardize_lct_name LCT_state_oldGDP "state" "year_t_level" ///
    "LCT_state_oldgdp LCT_state_old_gdp LCT_state_legacyGDP"
standardize_lct_name LCT_state_chainGDP "state" "year_t_level" ///
    "LCT_state_chaingdp LCT_state_chain_gdp"
standardize_lct_name LCT_state_nominal "state" "year_t_level" ///
    "LCT_state_nomGDP LCT_state_nominalgdp LCT_state_currentGDP"
standardize_lct_name LCT_CEP_state "state" "year_t_level" ///
    "LCT_carbon_energy_state"
standardize_lct_name LCT_power_state_raw "state" "year_t_level_limited" ///
    "LCT_power_state"

standardize_lct_name LCT_progress1 "dynamic" "base_t_to_t1" ///
    "LCT_progress_1 LCT_progress1_base LCT_CP_1"
standardize_lct_name LCT_progress3 "dynamic" "base_t_to_t3" ///
    "LCT_progress_3 LCT_progress3_base LCT_CP_3"
standardize_lct_name LCT_progress5 "dynamic" "base_t_to_t5" ///
    "LCT_progress_5 LCT_progress5_base LCT_CP_5"
standardize_lct_name LCT_Tapio3_favorable "dynamic" "base_t_to_t3" ///
    "Tapio_favorable LCT_Tapio_favorable LCT_tapio_good"
standardize_lct_name LCT_AD3 "dynamic" "base_t_to_t3" ///
    "Tapio_absolute LCT_Tapio_absolute LCT_tapio_abs"
standardize_lct_name LCT_CEP_progress1 "dynamic" "base_t_to_t1" ///
    "LCT_carbon_energy_progress1"
standardize_lct_name LCT_CEP_progress3 "dynamic" "base_t_to_t3" ///
    "LCT_carbon_energy_progress3"
standardize_lct_name LCT_CEP_progress5 "dynamic" "base_t_to_t5" ///
    "LCT_carbon_energy_progress5"
standardize_lct_name LCT_power_progress1_raw "dynamic" "base_t_to_t1_limited" ///
    "LCT_power_progress1"

foreach gdpver in oldGDP chainGDP nominal {
    foreach h in 1 3 5 {
        standardize_lct_name LCT_progress`h'_`gdpver' "dynamic" ///
            "base_t_to_t`h'_gdp_version" ""
    }
}

standardize_lct_name LCT_GML_actual "productivity" "end_t_minus1_to_t" ///
    "LCT_GML LCT_radial_GML_actual Radial_GML_actual"
standardize_lct_name LCT_GML_f1 "productivity" "base_t_to_t1" ///
    "LCT_GML_base"
standardize_lct_name LCT_SBM_actual "productivity" "end_t_minus1_to_t" ///
    "LCT_SBM LCT_SBM_GML LCT_SBM_GML_actual SBM_GML_actual"
standardize_lct_name LCT_SBM_f1 "productivity" "base_t_to_t1" ///
    "LCT_SBM_base"

* 终点版progress1优先读取测算文件；若未提供，则由基期版严格平移生成。
capture confirm variable LCT_progress1_end
if _rc {
    sort Provname Cityname Year
    egen long __measure_city_id = group(Provname Cityname)
    xtset __measure_city_id Year
    generate double LCT_progress1_end = L.LCT_progress1
    drop __measure_city_id
    post $MAPH ("LCT_progress1_end") ("generated_L.LCT_progress1") ///
        ("dynamic") ("end_t_minus1_to_t")
}
else {
    post $MAPH ("LCT_progress1_end") ("LCT_progress1_end") ///
        ("dynamic") ("end_t_minus1_to_t")
}

postclose `maph'
macro drop MAPH

foreach v in LCT_state LCT_state_oldGDP LCT_state_chainGDP LCT_state_nominal ///
    LCT_CEP_state LCT_power_state_raw ///
    LCT_progress1 LCT_progress3 LCT_progress5 ///
    LCT_Tapio3_favorable LCT_AD3 ///
    LCT_CEP_progress1 LCT_CEP_progress3 LCT_CEP_progress5 ///
    LCT_power_progress1_raw ///
    LCT_progress1_oldGDP LCT_progress3_oldGDP LCT_progress5_oldGDP ///
    LCT_progress1_chainGDP LCT_progress3_chainGDP LCT_progress5_chainGDP ///
    LCT_progress1_nominal LCT_progress3_nominal LCT_progress5_nominal ///
    LCT_GML_actual LCT_GML_f1 LCT_SBM_actual LCT_SBM_f1 ///
    LCT_progress1_end {
    confirm numeric variable `v'
}

tempfile measured
save `measured', replace

/*------------------------- 2. 合并Cleaned并冻结GF/GFP ------------------*/
display as result "===== 2. 合并Cleaned并严格核验GF/GFP ====="
import excel "$cleaned", sheet("Sheet1") firstrow clear
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
quietly count
scalar CLEANED_N = r(N)
egen byte __clean_citytag = tag(Provname Cityname)
quietly count if __clean_citytag
scalar CLEANED_CITIES = r(N)
drop __clean_citytag

foreach v in GF GFP $full_controls {
    confirm numeric variable `v'
    assert !missing(`v')
}
clonevar __GF_frozen = GF
clonevar __GFP_frozen = GFP

merge 1:1 Provname Cityname Year using `measured'
quietly count if _merge == 1
scalar MERGE_MASTER_ONLY = r(N)
quietly count if _merge == 2
scalar MERGE_USING_ONLY = r(N)
quietly count if _merge == 3
scalar MERGE_MATCHED = r(N)
assert _merge == 3
drop _merge

generate double __GF_postdiff = abs(GF - __GF_frozen)
generate double __GFP_postdiff = abs(GFP - __GFP_frozen)
quietly summarize __GF_postdiff, meanonly
scalar GF_POSTMERGE_MAXDIFF = r(max)
quietly summarize __GFP_postdiff, meanonly
scalar GFP_POSTMERGE_MAXDIFF = r(max)
assert GF_POSTMERGE_MAXDIFF <= 1e-12
assert GFP_POSTMERGE_MAXDIFF <= 1e-12

scalar GF_MEASURE_PRESENT = 0
scalar GFP_MEASURE_PRESENT = 0
scalar GF_MEASURE_MAXDIFF = 0
scalar GFP_MEASURE_MAXDIFF = 0
capture confirm variable GF_measure
if !_rc {
    scalar GF_MEASURE_PRESENT = 1
    assert !missing(GF_measure)
    generate double __GF_measurediff = abs(GF - GF_measure)
    quietly summarize __GF_measurediff, meanonly
    scalar GF_MEASURE_MAXDIFF = r(max)
    assert GF_MEASURE_MAXDIFF <= 1e-12
}
capture confirm variable GFP_measure
if !_rc {
    scalar GFP_MEASURE_PRESENT = 1
    assert !missing(GFP_measure)
    generate double __GFP_measurediff = abs(GFP - GFP_measure)
    quietly summarize __GFP_measurediff, meanonly
    scalar GFP_MEASURE_MAXDIFF = r(max)
    assert GFP_MEASURE_MAXDIFF <= 1e-12
}

drop __GF_frozen __GFP_frozen __GF_postdiff __GFP_postdiff
capture drop __GF_measurediff __GFP_measurediff

/*------------------------ 3. 时序对齐与变量核验 ------------------------*/
display as result "===== 3. 构造基期版GML/SBM并核验时间恒等式 ====="
egen long city_id = group(Provname Cityname), label
isid city_id Year
xtset city_id Year

* 正式测算文件已提供GML/SBM基期版f1；与终点actual前移值逐项核对。
assert abs(LCT_GML_f1 - F.LCT_GML_actual) < 1e-10 ///
    if !missing(LCT_GML_f1, F.LCT_GML_actual)
assert abs(LCT_SBM_f1 - F.LCT_SBM_actual) < 1e-10 ///
    if !missing(LCT_SBM_f1, F.LCT_SBM_actual)

* 终点版必须在2012年缺失；2012年展示用的1不允许进入该变量。
assert missing(LCT_GML_actual) if Year == 2012
assert missing(LCT_SBM_actual) if Year == 2012
assert missing(LCT_progress1_end) if Year == 2012
assert LCT_GML_actual > 0 if !missing(LCT_GML_actual)
assert LCT_SBM_actual > 0 if !missing(LCT_SBM_actual)
assert LCT_GML_f1 > 0 if !missing(LCT_GML_f1)
assert LCT_SBM_f1 > 0 if !missing(LCT_SBM_f1)

* 测算定义：基期版进程在未来终点不可用。
assert missing(LCT_progress1) if Year == 2023
assert missing(LCT_progress3) if Year > 2020
assert missing(LCT_progress5) if Year > 2018

* 基期版与终点版/前移版逐项恒等。
assert abs(LCT_progress1_end - L.LCT_progress1) < 1e-10 ///
    if !missing(LCT_progress1_end, L.LCT_progress1)
assert abs(LCT_GML_actual - L.LCT_GML_f1) < 1e-10 ///
    if !missing(LCT_GML_actual, L.LCT_GML_f1)
assert abs(LCT_SBM_actual - L.LCT_SBM_f1) < 1e-10 ///
    if !missing(LCT_SBM_actual, L.LCT_SBM_f1)

foreach v in LCT_Tapio3_favorable LCT_AD3 {
    assert inlist(`v', 0, 1, .)
}

* 冻结的核心覆盖验收值；不符即中止。
quietly count if !missing(LCT_state)
assert r(N) == 3301
quietly count if !missing(LCT_progress1)
assert r(N) == 3020
quietly count if !missing(LCT_progress3)
assert r(N) == 2456
quietly count if !missing(LCT_progress5)
assert r(N) == 1892

* 一期滞后解释变量只服务于终点版兼容核验。
foreach v in GF GFP $full_controls {
    generate double L1_`v' = L.`v'
}

global state_outcomes "LCT_state LCT_state_oldGDP LCT_state_chainGDP LCT_state_nominal LCT_CEP_state LCT_power_state_raw"
global dynamic_outcomes "LCT_progress1 LCT_progress3 LCT_progress5 LCT_Tapio3_favorable LCT_AD3 LCT_CEP_progress3 LCT_power_progress1_raw"
global dynamic_sensitivity "LCT_progress1_oldGDP LCT_progress3_oldGDP LCT_progress5_oldGDP LCT_progress1_chainGDP LCT_progress3_chainGDP LCT_progress5_chainGDP LCT_progress1_nominal LCT_progress3_nominal LCT_progress5_nominal LCT_CEP_progress1 LCT_CEP_progress5"
global productivity_outcomes "LCT_GML_f1 LCT_SBM_f1"
global primary_outcomes "$state_outcomes $dynamic_outcomes $dynamic_sensitivity $productivity_outcomes"

label variable LCT_state "经济低碳转型状态指数（主口径）"
label variable LCT_state_oldGDP "经济低碳转型状态指数（旧GDP口径）"
label variable LCT_state_chainGDP "经济低碳转型状态指数（链式GDP口径）"
label variable LCT_state_nominal "经济低碳转型状态指数（名义口径）"
label variable LCT_CEP_state "碳—能源联合生产率状态"
label variable LCT_power_state_raw "实际GDP电力生产率状态（受限原始样本）"
label variable LCT_progress1 "未来1年经济低碳转型进程"
label variable LCT_progress3 "未来3年经济低碳转型进程"
label variable LCT_progress5 "未来5年经济低碳转型进程"
label variable LCT_Tapio3_favorable "未来3年Tapio有利脱钩"
label variable LCT_AD3 "未来3年绝对脱钩"
label variable LCT_CEP_progress1 "碳—能源联合生产率未来1年进程"
label variable LCT_CEP_progress3 "碳—能源联合生产率未来3年进程"
label variable LCT_CEP_progress5 "碳—能源联合生产率未来5年进程"
label variable LCT_power_progress1_raw "电力生产率未来1年进程（受限原始样本）"
label variable LCT_GML_f1 "GML经济低碳转型（基期版）"
label variable LCT_SBM_f1 "SBM-GML经济低碳转型（基期版）"

* 同类共同样本统一包含GF、GFP和完整八项控制，确保同类模型可比。
egen byte __miss_state = rowmiss($state_outcomes GF GFP $full_controls)
generate byte common_state = (__miss_state == 0)
drop __miss_state
egen byte __miss_dynamic = rowmiss($dynamic_outcomes GF GFP $full_controls)
generate byte common_dynamic = (__miss_dynamic == 0)
drop __miss_dynamic
egen byte __miss_dynamic_sensitivity = rowmiss($dynamic_sensitivity GF GFP $full_controls)
generate byte common_dynamic_sensitivity = (__miss_dynamic_sensitivity == 0)
drop __miss_dynamic_sensitivity
egen byte __miss_productivity = rowmiss($productivity_outcomes GF GFP $full_controls)
generate byte common_productivity = (__miss_productivity == 0)
drop __miss_productivity

* 终点版恒等核验的共同样本。
egen byte __miss_endpoint = rowmiss(LCT_progress1_end LCT_GML_actual LCT_SBM_actual ///
    L1_GF L1_GFP $lag_full_controls)
generate byte common_endpoint = (__miss_endpoint == 0)
drop __miss_endpoint
generate byte common_base_timing = (F.common_endpoint == 1)
replace common_base_timing = 0 if missing(common_base_timing)

order Provname Cityname Year city_id $primary_outcomes ///
    LCT_progress1_end LCT_GML_actual LCT_SBM_actual GF GFP
sort city_id Year
compress
save "$out/实证面板_多口径LCT_GF_GFP.dta", replace
export delimited using "$out/实证面板_多口径LCT_GF_GFP.csv", replace

/*--------------------- 4. 描述统计、年度统计与变异分解 ------------------*/
display as result "===== 4. 指标描述统计与截面—时序变异 ====="
tempname descpost yearpost
postfile `descpost' str16 family str32 outcome double N cities mean sd min ///
    p25 median p75 max share_gt0 share_gt1 between_sd within_sd ///
    using "$out/指标描述与变异分解.dta", replace
global DESCPOST "`descpost'"
postfile `yearpost' str16 family str32 outcome int Year double N cities ///
    mean sd median using "$out/指标年度汇总.dta", replace
global YEARPOST "`yearpost'"

capture program drop post_descriptives
program define post_descriptives
    args family outcome
    quietly summarize `outcome', detail
    local n = r(N)
    if `n' == 0 {
        display as error "结果变量 `outcome' 没有可用观测"
        exit 2000
    }
    local mean = r(mean)
    local sd = r(sd)
    local min = r(min)
    local p25 = r(p25)
    local med = r(p50)
    local p75 = r(p75)
    local max = r(max)
    quietly count if `outcome' > 0 & !missing(`outcome')
    local gt0 = r(N) / `n'
    quietly count if `outcome' > 1 & !missing(`outcome')
    local gt1 = r(N) / `n'

    tempvar tag citymean dev
    egen byte `tag' = tag(city_id) if !missing(`outcome')
    quietly count if `tag' == 1
    local cities = r(N)
    bysort city_id: egen double `citymean' = mean(`outcome')
    quietly summarize `citymean' if `tag' == 1
    local bsd = r(sd)
    generate double `dev' = `outcome' - `citymean' if !missing(`outcome')
    quietly summarize `dev'
    local wsd = r(sd)

    post $DESCPOST ("`family'") ("`outcome'") (`n') (`cities') ///
        (`mean') (`sd') (`min') (`p25') (`med') (`p75') (`max') ///
        (`gt0') (`gt1') (`bsd') (`wsd')

    quietly levelsof Year if !missing(`outcome'), local(years)
    foreach yr of local years {
        quietly summarize `outcome' if Year == `yr', detail
        local yn = r(N)
        local ym = r(mean)
        local ysd = r(sd)
        local ymed = r(p50)
        egen byte __ytag = tag(city_id) if Year == `yr' & !missing(`outcome')
        quietly count if __ytag == 1
        local yc = r(N)
        drop __ytag
        post $YEARPOST ("`family'") ("`outcome'") (`yr') (`yn') (`yc') ///
            (`ym') (`ysd') (`ymed')
    }
end

foreach y of global state_outcomes {
    post_descriptives "state" `y'
}
foreach y of global dynamic_outcomes {
    post_descriptives "dynamic" `y'
}
foreach y of global dynamic_sensitivity {
    post_descriptives "dynamic_sens" `y'
}
foreach y of global productivity_outcomes {
    post_descriptives "productivity" `y'
}
postclose `descpost'
postclose `yearpost'
macro drop DESCPOST YEARPOST

/*-------------------------- 5. FE结果收集程序 --------------------------*/
display as result "===== 5. 模型自身样本与同类共同样本回归 ====="
tempname regpost margpost
postfile `regpost' str32 analysis_set str16 family str32 outcome ///
    str24 timing str8 model str16 control_set str24 term str12 effect_role ///
    str4 headline double coefficient std_error p_value ci_low ci_high ///
    N cities r2_within year_min year_max str4 city_fe str4 year_fe ///
    str8 se_cluster str40 sample_definition ///
    using "$out/回归结果_完整精度.dta", replace
global REGPOST "`regpost'"

postfile `margpost' str16 family str32 outcome str24 timing str12 support_point ///
    double GFP_value marginal_effect std_error p_value ci_low ci_high N cities ///
    using "$out/调节边际效应_完整精度.dta", replace
global MARGPOST "`margpost'"

capture program drop run_fe_model
program define run_fe_model
    args analysis_set family outcome timing model control_set rhs termlist ///
        sample_definition filter headline

    quietly xtreg `outcome' `rhs' i.Year if `filter', fe vce(cluster city_id)
    local N = e(N)
    local cities = e(N_g)
    local r2w = e(r2_w)
    local dfr = e(df_r)
    quietly summarize Year if e(sample), meanonly
    local ymin = r(min)
    local ymax = r(max)

    foreach term of local termlist {
        capture local b = _b[`term']
        if _rc {
            display as error "模型 `analysis_set'/`outcome'/`timing'/`model' 缺少项 `term'"
            exit 459
        }
        local se = _se[`term']
        local p = 2 * ttail(`dfr', abs(`b' / `se'))
        local crit = invttail(`dfr', 0.025)
        local lb = `b' - `crit' * `se'
        local ub = `b' + `crit' * `se'
        local role "other"
        if inlist("`term'", "GF", "L1_GF") local role "GF_main"
        if inlist("`term'", "GFP", "L1_GFP") local role "GFP_main"
        if inlist("`term'", "c.GF#c.GFP", "c.L1_GF#c.L1_GFP") ///
            local role "GFxGFP"
        post $REGPOST ("`analysis_set'") ("`family'") ("`outcome'") ///
            ("`timing'") ("`model'") ("`control_set'") ("`term'") ///
            ("`role'") ("`headline'") (`b') (`se') (`p') (`lb') (`ub') ///
            (`N') (`cities') (`r2w') (`ymin') (`ymax') ///
            ("Yes") ("Yes") ("City") ("`sample_definition'")
    }

    * 仅对标题口径的完整调节模型计算实际支持范围内的边际效应。
    if "`analysis_set'" == "model_specific" & "`headline'" == "Yes" ///
        & "`model'" == "MOD3" {
        local x "GF"
        local z "GFP"
        local inter "c.GF#c.GFP"
        if "`timing'" == "endpoint_L1" {
            local x "L1_GF"
            local z "L1_GFP"
            local inter "c.L1_GF#c.L1_GFP"
        }
        quietly summarize `z' if e(sample), detail
        local g75 = r(p75)
        local g90 = r(p90)
        local g95 = r(p95)
        local gvalues "0 `g75' `g90' `g95'"
        local glabels "GFP_0 GFP_P75 GFP_P90 GFP_P95"
        local j = 0
        foreach g of local gvalues {
            local ++j
            local glabel : word `j' of `glabels'
            quietly lincom `x' + (`g') * `inter'
            post $MARGPOST ("`family'") ("`outcome'") ("`timing'") ///
                ("`glabel'") (`g') (r(estimate)) (r(se)) (r(p)) ///
                (r(lb)) (r(ub)) (`N') (`cities')
        }
    }
end

* 五类模型调用的公共封装。
capture program drop run_four_current
program define run_four_current
    args analysis_set family outcome sample_definition filter headline
    run_fe_model "`analysis_set'" "`family'" "`outcome'" "base_t" ///
        "M1" "none" "GF" "GF" "`sample_definition'" "`filter'" "`headline'"
    run_fe_model "`analysis_set'" "`family'" "`outcome'" "base_t" ///
        "M2" "partial" "GF $partial_controls" "GF" ///
        "`sample_definition'" "`filter'" "`headline'"
    run_fe_model "`analysis_set'" "`family'" "`outcome'" "base_t" ///
        "M3" "full" "GF $full_controls" "GF" ///
        "`sample_definition'" "`filter'" "`headline'"
    run_fe_model "`analysis_set'" "`family'" "`outcome'" "base_t" ///
        "MOD3" "full" "c.GF##c.GFP $full_controls" ///
        "GF GFP c.GF#c.GFP" "`sample_definition'" "`filter'" "`headline'"
end

* 数据版本与补充窗口至少报告完整控制及调节模型。
capture program drop run_full_current
program define run_full_current
    args analysis_set family outcome sample_definition filter headline
    run_fe_model "`analysis_set'" "`family'" "`outcome'" "base_t" ///
        "M3" "full" "GF $full_controls" "GF" ///
        "`sample_definition'" "`filter'" "`headline'"
    run_fe_model "`analysis_set'" "`family'" "`outcome'" "base_t" ///
        "MOD3" "full" "c.GF##c.GFP $full_controls" ///
        "GF GFP c.GF#c.GFP" "`sample_definition'" "`filter'" "`headline'"
end

capture program drop run_four_endpoint
program define run_four_endpoint
    args analysis_set family outcome sample_definition filter headline
    run_fe_model "`analysis_set'" "`family'" "`outcome'" "endpoint_L1" ///
        "M1" "none" "L1_GF" "L1_GF" ///
        "`sample_definition'" "`filter'" "`headline'"
    run_fe_model "`analysis_set'" "`family'" "`outcome'" "endpoint_L1" ///
        "M2" "partial" "L1_GF $lag_partial_controls" "L1_GF" ///
        "`sample_definition'" "`filter'" "`headline'"
    run_fe_model "`analysis_set'" "`family'" "`outcome'" "endpoint_L1" ///
        "M3" "full" "L1_GF $lag_full_controls" "L1_GF" ///
        "`sample_definition'" "`filter'" "`headline'"
    run_fe_model "`analysis_set'" "`family'" "`outcome'" "endpoint_L1" ///
        "MOD3" "full" "c.L1_GF##c.L1_GFP $lag_full_controls" ///
        "L1_GF L1_GFP c.L1_GF#c.L1_GFP" ///
        "`sample_definition'" "`filter'" "`headline'"
end

* A. 模型自身样本：全部预设主结果变量（不按显著性筛选）。
foreach y of global state_outcomes {
    run_four_current "model_specific" "state" "`y'" "own_available" "1" "Yes"
}
foreach y of global dynamic_outcomes {
    run_four_current "model_specific" "dynamic" "`y'" "own_available" "1" "Yes"
}
foreach y of global dynamic_sensitivity {
    run_full_current "model_specific" "dynamic" "`y'" ///
        "own_available_sensitivity" "1" "Yes"
}
foreach y of global productivity_outcomes {
    run_four_current "model_specific" "productivity" "`y'" "own_available" "1" "Yes"
}

* B. 同类共同样本：同一类别内所有结果变量使用完全相同的城市—年份。
foreach y of global state_outcomes {
    run_four_current "common_family" "state" "`y'" ///
        "common_state" "common_state == 1" "No"
}
foreach y of global dynamic_outcomes {
    run_four_current "common_family" "dynamic" "`y'" ///
        "common_dynamic" "common_dynamic == 1" "No"
}
foreach y of global dynamic_sensitivity {
    run_full_current "common_family" "dynamic" "`y'" ///
        "common_dynamic_sensitivity" "common_dynamic_sensitivity == 1" "No"
}
foreach y of global productivity_outcomes {
    run_four_current "common_family" "productivity" "`y'" ///
        "common_productivity" "common_productivity == 1" "No"
}

* C. 基期版与终点版必须在完全相同的连续配对样本上比较。
*    非平衡面板下禁止把model-specific基期样本与endpoint own sample强行比较。
run_four_current "timing_identity_base" "dynamic" "LCT_progress1" ///
    "paired_all_three_base" "common_base_timing == 1" "No"
run_four_current "timing_identity_base" "productivity" "LCT_GML_f1" ///
    "paired_all_three_base" "common_base_timing == 1" "No"
run_four_current "timing_identity_base" "productivity" "LCT_SBM_f1" ///
    "paired_all_three_base" "common_base_timing == 1" "No"

run_four_endpoint "timing_identity_endpoint" "dynamic" "LCT_progress1_end" ///
    "paired_all_three_endpoint" "common_endpoint == 1" "No"
run_four_endpoint "timing_identity_endpoint" "productivity" "LCT_GML_actual" ///
    "paired_all_three_endpoint" "common_endpoint == 1" "No"
run_four_endpoint "timing_identity_endpoint" "productivity" "LCT_SBM_actual" ///
    "paired_all_three_endpoint" "common_endpoint == 1" "No"

* D. 三年非重叠窗口敏感性：固定使用2012、2015、2018三个基期。
run_fe_model "nonoverlap3" "dynamic" "LCT_progress3" "base_t" ///
    "M3" "full" "GF $full_controls" "GF" ///
    "bases_2012_2015_2018" "inlist(Year, 2012, 2015, 2018)" "No"
run_fe_model "nonoverlap3" "dynamic" "LCT_progress3" "base_t" ///
    "MOD3" "full" "c.GF##c.GFP $full_controls" ///
    "GF GFP c.GF#c.GFP" "bases_2012_2015_2018" ///
    "inlist(Year, 2012, 2015, 2018)" "No"

postclose `regpost'
postclose `margpost'
macro drop REGPOST MARGPOST

/*-------------------- 6. Mundlak/CRE截面—城市内诊断 -------------------*/
display as result "===== 6. 水平状态指标Mundlak/CRE诊断（仅相关） ====="
use "$out/实证面板_多口径LCT_GF_GFP.dta", clear
xtset city_id Year

tempname crepost
postfile `crepost' str32 outcome str16 association_scope str20 term ///
    double coefficient std_error p_value ci_low ci_high N cities ///
    r2_within r2_between r2_overall year_min year_max ///
    str20 interpretation using "$out/Mundlak_CRE_完整精度.dta", replace
global CREPOST "`crepost'"

capture program drop run_cre
program define run_cre
    args outcome
    preserve
        egen byte __cremiss = rowmiss(`outcome' GF $full_controls)
        keep if __cremiss == 0
        drop __cremiss
        foreach x in GF $full_controls {
            bysort city_id: egen double b_`x' = mean(`x')
            generate double w_`x' = `x' - b_`x'
        }
        quietly xtreg `outcome' w_GF b_GF ///
            w_GDP_growth b_GDP_growth w_lnFDI b_lnFDI ///
            w_Solid_rate b_Solid_rate w_lnWater b_lnWater ///
            w_Ind3_ratio b_Ind3_ratio w_Pop_growth b_Pop_growth ///
            w_Waste_rate b_Waste_rate w_fin b_fin ///
            i.Year, re vce(cluster city_id)
        local N = e(N)
        local cities = e(N_g)
        local r2w = e(r2_w)
        local r2b = e(r2_b)
        local r2o = e(r2_o)
        local dfr = e(df_r)
        quietly summarize Year if e(sample), meanonly
        local ymin = r(min)
        local ymax = r(max)
        foreach term in w_GF b_GF {
            local b = _b[`term']
            local se = _se[`term']
            if missing(`dfr') {
                local p = 2 * normal(-abs(`b' / `se'))
                local crit = invnormal(0.975)
            }
            else {
                local p = 2 * ttail(`dfr', abs(`b' / `se'))
                local crit = invttail(`dfr', 0.025)
            }
            local lb = `b' - `crit' * `se'
            local ub = `b' + `crit' * `se'
            local scope "within_city"
            if "`term'" == "b_GF" local scope "between_city"
            post $CREPOST ("`outcome'") ("`scope'") ("`term'") ///
                (`b') (`se') (`p') (`lb') (`ub') (`N') (`cities') ///
                (`r2w') (`r2b') (`r2o') (`ymin') (`ymax') ///
                ("correlation_only")
        }
    restore
end

foreach y of global state_outcomes {
    run_cre `y'
}
postclose `crepost'
macro drop CREPOST

/*------------------------ 7. BH多重检验与时序恒等 ----------------------*/
display as result "===== 7. 预设标题检验BH校正与时序系数核验 ====="
use "$out/回归结果_完整精度.dta", clear
assert !missing(coefficient, std_error, p_value, ci_low, ci_high, N, cities)
generate long result_id = _n
generate str40 bh_family = ""
replace bh_family = family + "_M3_GF" if analysis_set == "model_specific" ///
    & headline == "Yes" & model == "M3" & effect_role == "GF_main"
replace bh_family = family + "_MOD3_GFxGFP" if analysis_set == "model_specific" ///
    & headline == "Yes" & model == "MOD3" & effect_role == "GFxGFP"

preserve
    keep if bh_family != ""
    sort bh_family p_value result_id
    by bh_family: generate int bh_rank = _n
    by bh_family: generate int bh_tests = _N
    generate double __q_raw = p_value * bh_tests / bh_rank
    gsort bh_family -bh_rank
    by bh_family: generate double p_bh = __q_raw if _n == 1
    by bh_family: replace p_bh = min(__q_raw, p_bh[_n-1]) if _n > 1
    replace p_bh = min(p_bh, 1)
    keep result_id bh_family bh_rank bh_tests p_bh
    tempfile bhvals
    save `bhvals', replace
restore

drop bh_family
merge 1:1 result_id using `bhvals', nogen
assert p_bh + 1e-12 >= p_value if !missing(p_bh)
generate byte raw_p_lt_10 = (p_value < 0.10)
generate byte raw_p_lt_05 = (p_value < 0.05)
generate byte bh_p_lt_10 = (p_bh < 0.10) if !missing(p_bh)
generate byte bh_p_lt_05 = (p_bh < 0.05) if !missing(p_bh)
sort analysis_set family outcome timing model term
save "$out/回归结果_完整精度.dta", replace

preserve
    keep if !missing(p_bh)
    sort bh_family p_value family outcome
    save "$out/BH核心检验_完整精度.dta", replace
    format coefficient std_error p_value p_bh ci_low ci_high r2_within %12.4f
    export delimited using "$out/BH核心检验_四位小数.csv", replace datafmt
restore

preserve
    format coefficient std_error p_value p_bh ci_low ci_high r2_within %12.4f
    format N cities year_min year_max %12.0f
    export delimited using "$out/回归结果_四位小数.csv", replace datafmt
restore

* 基期版与终点版的系数、标准误、样本量必须一致。
preserve
    keep if (analysis_set == "timing_identity_base" & ///
        inlist(outcome, "LCT_progress1", "LCT_GML_f1", "LCT_SBM_f1")) ///
        | (analysis_set == "timing_identity_endpoint" & ///
        inlist(outcome, "LCT_progress1_end", "LCT_GML_actual", "LCT_SBM_actual"))
    generate str16 pair = ""
    replace pair = "progress1" if inlist(outcome, "LCT_progress1", "LCT_progress1_end")
    replace pair = "GML" if inlist(outcome, "LCT_GML_f1", "LCT_GML_actual")
    replace pair = "SBM" if inlist(outcome, "LCT_SBM_f1", "LCT_SBM_actual")
    generate str8 side = cond(analysis_set == "timing_identity_base", "base", "endpoint")
    keep pair side model effect_role coefficient std_error p_value N cities r2_within
    isid pair side model effect_role
    reshape wide coefficient std_error p_value N cities r2_within, ///
        i(pair model effect_role) j(side) string
    generate double absdiff_b = abs(coefficientbase - coefficientendpoint)
    generate double absdiff_se = abs(std_errorbase - std_errorendpoint)
    generate double absdiff_p = abs(p_valuebase - p_valueendpoint)
    generate double absdiff_r2 = abs(r2_withinbase - r2_withinendpoint)
    assert absdiff_b < 1e-9
    assert absdiff_se < 1e-9
    assert absdiff_p < 1e-9
    assert absdiff_r2 < 1e-9
    assert Nbase == Nendpoint
    assert citiesbase == citiesendpoint
    save "$out/基期终点时序恒等核验.dta", replace
    format coefficient* std_error* p_value* r2_within* absdiff* %12.4f
    format N* cities* %12.0f
    export delimited using "$out/基期终点时序恒等核验_四位小数.csv", ///
        replace datafmt
restore

/*--------------------------- 8. 导出其他结果 ---------------------------*/
use "$out/指标描述与变异分解.dta", clear
format N cities %12.0f
format mean sd min p25 median p75 max share_gt0 share_gt1 between_sd within_sd %12.4f
sort family outcome
export delimited using "$out/指标描述与变异分解_四位小数.csv", replace datafmt

use "$out/指标年度汇总.dta", clear
format N cities Year %12.0f
format mean sd median %12.4f
sort family outcome Year
export delimited using "$out/指标年度汇总_四位小数.csv", replace datafmt

use "$out/调节边际效应_完整精度.dta", clear
format GFP_value marginal_effect std_error p_value ci_low ci_high %12.4f
format N cities %12.0f
sort family outcome support_point
export delimited using "$out/调节边际效应_四位小数.csv", replace datafmt

use "$out/Mundlak_CRE_完整精度.dta", clear
format coefficient std_error p_value ci_low ci_high r2_within r2_between r2_overall %12.4f
format N cities year_min year_max %12.0f
sort outcome association_scope
export delimited using "$out/Mundlak_CRE_四位小数.csv", replace datafmt

use "$out/变量名适配记录.dta", clear
sort family expected_name
export delimited using "$out/变量名适配记录.csv", replace

/*------------------------- 9. 四位小数RTF结果表 ------------------------*/
display as result "===== 9. 输出模型自身样本与共同样本RTF ====="
use "$out/实证面板_多口径LCT_GF_GFP.dta", clear
xtset city_id Year

capture program drop export_primary_rtf
program define export_primary_rtf
    args outcome stem
    eststo clear
    quietly xtreg `outcome' GF i.Year, fe vce(cluster city_id)
    eststo M1
    quietly xtreg `outcome' GF $partial_controls i.Year, fe vce(cluster city_id)
    eststo M2
    quietly xtreg `outcome' GF $full_controls i.Year, fe vce(cluster city_id)
    eststo M3
    quietly xtreg `outcome' c.GF##c.GFP $full_controls i.Year, ///
        fe vce(cluster city_id)
    eststo MOD3
    esttab M1 M2 M3 MOD3 using "$out/回归表_`stem'_自身样本.rtf", replace ///
        cells("b(star fmt(4)) se(par fmt(4)) p(fmt(4))") ///
        star(* 0.10 ** 0.05 *** 0.01) drop(*.Year) compress nogaps ///
        stats(N N_g r2_w, fmt(0 0 4) ///
        labels("Observations" "Cities" "Within R2")) ///
        mtitles("M1" "M2" "M3" "MOD3")
end

capture program drop export_common_rtf
program define export_common_rtf
    args outcome stem filter
    eststo clear
    quietly xtreg `outcome' GF $full_controls i.Year if `filter', ///
        fe vce(cluster city_id)
    eststo M3
    quietly xtreg `outcome' c.GF##c.GFP $full_controls i.Year if `filter', ///
        fe vce(cluster city_id)
    eststo MOD3
    esttab M3 MOD3 using "$out/回归表_`stem'_同类共同样本.rtf", replace ///
        cells("b(star fmt(4)) se(par fmt(4)) p(fmt(4))") ///
        star(* 0.10 ** 0.05 *** 0.01) drop(*.Year) compress nogaps ///
        stats(N N_g r2_w, fmt(0 0 4) ///
        labels("Observations" "Cities" "Within R2")) ///
        mtitles("M3" "MOD3")
end

capture program drop export_full_rtf
program define export_full_rtf
    args outcome stem filter sampletag
    eststo clear
    quietly xtreg `outcome' GF $full_controls i.Year if `filter', ///
        fe vce(cluster city_id)
    eststo M3
    quietly xtreg `outcome' c.GF##c.GFP $full_controls i.Year if `filter', ///
        fe vce(cluster city_id)
    eststo MOD3
    esttab M3 MOD3 using "$out/回归表_`stem'_`sampletag'.rtf", replace ///
        cells("b(star fmt(4)) se(par fmt(4)) p(fmt(4))") ///
        star(* 0.10 ** 0.05 *** 0.01) drop(*.Year) compress nogaps ///
        stats(N N_g r2_w, fmt(0 0 4) ///
        labels("Observations" "Cities" "Within R2")) ///
        mtitles("M3" "MOD3")
end

foreach y of global state_outcomes {
    export_primary_rtf `y' `y'
    export_common_rtf `y' `y' "common_state == 1"
}
foreach y of global dynamic_outcomes {
    export_primary_rtf `y' `y'
    export_common_rtf `y' `y' "common_dynamic == 1"
}
foreach y of global dynamic_sensitivity {
    export_full_rtf `y' `y' "1" "自身样本"
    export_full_rtf `y' `y' "common_dynamic_sensitivity == 1" ///
        "同类共同样本"
}
foreach y of global productivity_outcomes {
    export_primary_rtf `y' `y'
    export_common_rtf `y' `y' "common_productivity == 1"
}

/*-------------------------- 10. 数据与样本核验 -------------------------*/
display as result "===== 10. 数据与样本核验清单 ====="
quietly count if GFP == 0
scalar GFP_ZERO_N = r(N)
scalar GFP_ZERO_SHARE = GFP_ZERO_N / CLEANED_N
quietly count if Year == 2012 & !missing(LCT_GML_actual)
scalar GML_2012_NONMISSING = r(N)
quietly count if Year == 2012 & !missing(LCT_SBM_actual)
scalar SBM_2012_NONMISSING = r(N)
quietly count if Year == 2012 & !missing(LCT_progress1_end)
scalar PROGRESS1_END_2012_NONMISSING = r(N)
quietly count if common_state
scalar COMMON_STATE_N = r(N)
quietly count if common_dynamic
scalar COMMON_DYNAMIC_N = r(N)
quietly count if common_dynamic_sensitivity
scalar COMMON_DYNAMIC_SENSITIVITY_N = r(N)
quietly count if common_productivity
scalar COMMON_PRODUCTIVITY_N = r(N)
quietly count if common_endpoint
scalar TIMING_ENDPOINT_PAIR_N = r(N)
quietly count if common_base_timing
scalar TIMING_BASE_PAIR_N = r(N)
assert TIMING_ENDPOINT_PAIR_N == TIMING_BASE_PAIR_N

tempname qch
postfile `qch' str52 check double value str80 note ///
    using "$out/数据与样本核验.dta", replace
post `qch' ("Cleaned_rows") (CLEANED_N) ("GF/GFP唯一冻结来源")
post `qch' ("Cleaned_cities") (CLEANED_CITIES) ("Provname-Cityname")
post `qch' ("Measurement_rows") (MEASURE_N) ("多口径测算面板")
post `qch' ("Measurement_cities") (MEASURE_CITIES) ("多口径测算面板")
post `qch' ("Merge_matched") (MERGE_MATCHED) ("应等于Cleaned_rows")
post `qch' ("Merge_master_only") (MERGE_MASTER_ONLY) ("必须为0")
post `qch' ("Merge_using_only") (MERGE_USING_ONLY) ("必须为0")
post `qch' ("GF_postmerge_max_absdiff") (GF_POSTMERGE_MAXDIFF) ("阈值1e-12")
post `qch' ("GFP_postmerge_max_absdiff") (GFP_POSTMERGE_MAXDIFF) ("阈值1e-12")
post `qch' ("GF_measure_copy_present") (GF_MEASURE_PRESENT) ("若有则额外核对")
post `qch' ("GFP_measure_copy_present") (GFP_MEASURE_PRESENT) ("若有则额外核对")
post `qch' ("GF_measure_max_absdiff") (GF_MEASURE_MAXDIFF) ("阈值1e-12")
post `qch' ("GFP_measure_max_absdiff") (GFP_MEASURE_MAXDIFF) ("阈值1e-12")
post `qch' ("GFP_zero_rows") (GFP_ZERO_N) ("政策关注度零值")
post `qch' ("GFP_zero_share") (GFP_ZERO_SHARE) ("政策关注度零值比例")
post `qch' ("GML_actual_2012_nonmissing") (GML_2012_NONMISSING) ("必须为0")
post `qch' ("SBM_actual_2012_nonmissing") (SBM_2012_NONMISSING) ("必须为0")
post `qch' ("Progress1_end_2012_nonmissing") ///
    (PROGRESS1_END_2012_NONMISSING) ("必须为0")
post `qch' ("Common_state_rows") (COMMON_STATE_N) ("同类共同样本")
post `qch' ("Common_dynamic_rows") (COMMON_DYNAMIC_N) ("同类共同样本")
post `qch' ("Common_dynamic_sensitivity_rows") ///
    (COMMON_DYNAMIC_SENSITIVITY_N) ("GDP版本与补充窗口共同样本")
post `qch' ("Common_productivity_rows") ///
    (COMMON_PRODUCTIVITY_N) ("同类共同样本")
post `qch' ("Timing_base_paired_rows") ///
    (TIMING_BASE_PAIR_N) ("基期/终点恒等核验配对样本")
post `qch' ("Timing_endpoint_paired_rows") ///
    (TIMING_ENDPOINT_PAIR_N) ("基期/终点恒等核验配对样本")
post `qch' ("Significance_based_filtering") (0) ("禁止按p值筛选")
postclose `qch'

use "$out/数据与样本核验.dta", clear
format value %16.4f
export delimited using "$out/数据与样本核验_四位小数.csv", replace datafmt

display as result "===== 多口径LCT全部回归运行完成 ====="
display as text "主时序：基期t的GF/GFP解释t到未来期的经济低碳转型。"
display as text "终点版+一期滞后仅作恒等核验；三年非重叠窗口仅作小样本敏感性。"
display as text "结果目录：$out"
log close multilct
exit, clear
