/*=============================================================================
  高质量GML经济低碳转型（LCT）与绿色金融（GF/GFP）实证

  预注册原则：
    1. 仅使用白名单中、且测算文件实际提供的基期版动态口径：
       - 核心（缺失即中止）：GML_FEC_CRS_f1、SBM_FEC_CRS_f1；
       - 可选：GML_FEC_VRS_f1、SBM_FEC_VRS_f1、GML_3E_CRS_f1、
         SBM_3E_CRS_f1、GML_3Epost_CRS_f1、SBM_3Epost_CRS_f1；
       - 上述口径的_fill后缀版仅作filled282样本敏感性。
       同名无_f1变量仅用于核对终点版t-1→t与基期版的时序恒等。
    2. GF/GFP及控制变量唯一主来源为整合完成数据_Cleaned.xlsx。
    3. 冻结四指标GF为主；剥离GreenInvest的三指标GF（ε=0.001）
       仅作预先标记的构念敏感性，不替代主GF。
    4. 对每个LCT口径同时报告：模型自身样本、三口径共同样本；
       M1无控制、M2四项控制、M3八项控制；主效应和GF×GFP调节效应。
    5. 所有模型均为城市FE+年份FE，城市层面聚类标准误。
    6. 完整精度保存DTA；CSV/RTF展示四位小数；预设M3标题检验作BH校正。
    7. 禁止根据系数符号、p值或显著性筛选口径、GF版本或样本。

  默认输入：
    /Users/feiyang/Desktop/数据低碳转型/LCT高质量GML重测/结果/LCT_高质量GML_多口径.csv

  可选语法测试：
    do "...实证_高质量GML_GF_GFP.do" "严格样本CSV" "输出目录" ///
       "变量说明CSV" "填补样本CSV"
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

args measure_override out_override dict_override fill_override

global project   "/Users/feiyang/Desktop/实证研究"
global cleaned   "$project/整合完成数据_Cleaned.xlsx"
global gf_sens   "$project/LCT_GML_GF质量与重点城市验证/GF构念诊断_多口径面板.csv"
global measure_dict "/Users/feiyang/Desktop/数据低碳转型/LCT高质量GML重测/结果/变量说明.csv"
global measure_fallback "/Users/feiyang/Desktop/数据低碳转型/LCT高质量GML重测/结果/LCT_高质量GML_严格样本_汇总.csv"
global measure_fill "/Users/feiyang/Desktop/数据低碳转型/LCT高质量GML重测/结果/LCT_高质量GML_填补样本_汇总.csv"

if `"`measure_override'"' == "" {
    global measure "/Users/feiyang/Desktop/数据低碳转型/LCT高质量GML重测/结果/LCT_高质量GML_多口径.csv"
}
else {
    global measure `"`measure_override'"'
}

if `"`out_override'"' == "" {
    global out "$project/LCT高质量GML_GF_GFP结果"
}
else {
    global out `"`out_override'"'
}

if `"`dict_override'"' != "" {
    global measure_dict `"`dict_override'"'
}
if `"`fill_override'"' != "" {
    global measure_fill `"`fill_override'"'
}

global partial_controls "GDP_growth lnFDI Ind3_ratio fin"
global full_controls    "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

global core_specs "GML_FEC_CRS SBM_FEC_CRS"
global optional_specs "GML_FEC_VRS SBM_FEC_VRS GML_3E_CRS SBM_3E_CRS GML_3Epost_CRS SBM_3Epost_CRS"
global fill_specs "GML_FEC_CRS_fill SBM_FEC_CRS_fill GML_FEC_VRS_fill SBM_FEC_VRS_fill GML_3E_CRS_fill SBM_3E_CRS_fill GML_3Epost_CRS_fill SBM_3Epost_CRS_fill"
global whitelist_specs "$core_specs $optional_specs $fill_specs"

capture mkdir "$out"
capture log close _all
log using "$out/实证_高质量GML_GF_GFP.log", replace text name(hqgml)

display as result "===== 0. 文件与运行环境 ====="
confirm file "$cleaned"
capture confirm file "$measure"
if _rc {
    capture confirm file "$measure_fallback"
    if !_rc & `"`measure_override'"' == "" {
        display as text "请求的默认别名尚未生成，改用测算引擎严格样本汇总表。"
        global measure "$measure_fallback"
    }
    else {
        display as error "高质量GML测算文件尚未生成：$measure"
        display as error "本do已预设口径，待CSV生成后直接重跑。"
        log close hqgml
        exit 601
    }
}

capture which esttab
if _rc {
    display as error "缺少esttab/eststo（estout），请在正式运行前安装。"
    log close hqgml
    exit 199
}

/*------------------------ 1. 导入高质量GML ------------------------*/
display as result "===== 1. 导入并核对高质量GML测算文件 ====="

* 填补样本为独立敏感性文件；合并时显式加_fill后缀。
scalar FILLED_FILE_PRESENT = 0
scalar FILLED_N = .
scalar FILLED_CITIES = .
scalar FILLED_STRICT_MATCHED = .
scalar FILLED_STRICT_ONLY = .
scalar FILLED_USING_ONLY = .
tempfile measured_fill
capture confirm file "$measure_fill"
if !_rc {
    import delimited using "$measure_fill", clear varnames(1) ///
        encoding("utf-8") case(preserve) asdouble
    foreach v in Provname Cityname Year {
        confirm variable `v'
    }
    isid Provname Cityname Year
    quietly count
    scalar FILLED_N = r(N)
    egen byte __fill_citytag = tag(Provname Cityname)
    quietly count if __fill_citytag
    scalar FILLED_CITIES = r(N)
    drop __fill_citytag

    local nonsample_specs "$core_specs $optional_specs"
    foreach spec of local nonsample_specs {
        capture confirm variable `spec'
        if !_rc rename `spec' `spec'_fill
        capture confirm variable `spec'_f1
        if !_rc rename `spec'_f1 `spec'_fill_f1
    }
    keep Provname Cityname Year *_fill *_fill_f1
    save `measured_fill', replace
    scalar FILLED_FILE_PRESENT = 1
}

import delimited using "$measure", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble

foreach v in Provname Cityname Year {
    confirm variable `v'
}
confirm numeric variable Year

quietly count
scalar STRICT_N = r(N)
egen byte __strict_citytag = tag(Provname Cityname)
quietly count if __strict_citytag
scalar STRICT_CITIES = r(N)
drop __strict_citytag

if scalar(FILLED_FILE_PRESENT) == 1 {
    merge 1:1 Provname Cityname Year using `measured_fill'
    quietly count if _merge == 1
    scalar FILLED_STRICT_ONLY = r(N)
    quietly count if _merge == 2
    scalar FILLED_USING_ONLY = r(N)
    quietly count if _merge == 3
    scalar FILLED_STRICT_MATCHED = r(N)
    drop _merge
}

isid Provname Cityname Year
assert inrange(Year, 2005, 2023)
quietly count
scalar MEASURE_N = r(N)
egen byte __measure_citytag = tag(Provname Cityname)
quietly count if __measure_citytag
scalar MEASURE_CITIES = r(N)
drop __measure_citytag
quietly summarize Year, meanonly
scalar MEASURE_YMIN = r(min)
scalar MEASURE_YMAX = r(max)

* 变量说明CSV存在时，只使用“说明CSV中已登记 ∩ do白名单”。
* 变量说明未生成时，允许白名单回退，但在核验表中明示记录。
scalar DICTIONARY_PRESENT = 0
local dict_names ""
capture confirm file "$measure_dict"
if !_rc {
    preserve
        import delimited using "$measure_dict", clear varnames(1) ///
            encoding("utf-8") case(preserve) stringcols(_all)
        capture confirm variable variable
        if _rc {
            capture confirm variable variable_name
            if !_rc rename variable_name variable
        }
        capture confirm variable variable
        if _rc {
            capture confirm variable varname
            if !_rc rename varname variable
        }
        capture confirm variable variable
        if _rc {
            capture confirm variable name
            if !_rc rename name variable
        }
        confirm variable variable
        quietly levelsof variable, local(dict_names) clean
        scalar DICTIONARY_PRESENT = 1
    restore
}

global hq_base_outcomes ""
global hq_endpoint_outcomes ""
global available_specs ""
global identity_specs ""

tempname specpost identitypost
postfile `specpost' str28 spec str36 base_variable str32 tier ///
    double base_present endpoint_present dictionary_listed selected ///
    using "$out/变量白名单与口径可用性_完整精度.dta", replace
postfile `identitypost' str28 spec double paired_N max_abs_diff passed ///
    using "$out/基期终点时序恒等核验_完整精度.dta", replace

local corelist "$core_specs"
local filllist "$fill_specs"
foreach spec of global whitelist_specs {
    local base "`spec'_f1"
    local endpoint "`spec'"
    local tier "optional"
    local corepos : list posof "`spec'" in corelist
    local fillpos : list posof "`spec'" in filllist
    if `corepos' > 0 local tier "core"
    if `fillpos' > 0 local tier "filled282_sensitivity"

    local base_present = 0
    capture confirm variable `base'
    if !_rc local base_present = 1
    local endpoint_present = 0
    capture confirm variable `endpoint'
    if !_rc local endpoint_present = 1

    local dict_listed = .
    local documented = 1
    if scalar(DICTIONARY_PRESENT) == 1 {
        local dictbase "`base'"
        if "`tier'" == "filled282_sensitivity" {
            local dictbase = subinstr("`base'", "_fill_f1", "_f1", .)
        }
        local dictpos : list posof "`dictbase'" in dict_names
        local dict_listed = (`dictpos' > 0)
        local documented = `dict_listed'
    }
    local selected = (`base_present' == 1 & `documented' == 1)

    if "`tier'" == "core" & `selected' == 0 {
        display as error "核心口径缺失或未在变量说明登记：`base'"
        post `specpost' ("`spec'") ("`base'") ("`tier'") ///
            (`base_present') (`endpoint_present') (`dict_listed') (0)
        postclose `specpost'
        postclose `identitypost'
        log close hqgml
        exit 111
    }

    if `selected' == 1 {
        confirm numeric variable `base'
        assert `base' > 0 if !missing(`base')
        global available_specs "$available_specs `spec'"
        global hq_base_outcomes "$hq_base_outcomes `base'"
        if `endpoint_present' == 1 {
            confirm numeric variable `endpoint'
            assert `endpoint' > 0 if !missing(`endpoint')
            global hq_endpoint_outcomes "$hq_endpoint_outcomes `endpoint'"
            global identity_specs "$identity_specs `spec'"
        }
    }

    post `specpost' ("`spec'") ("`base'") ("`tier'") ///
        (`base_present') (`endpoint_present') (`dict_listed') (`selected')
}

display as text "已选择的高质量GML口径：$available_specs"

* 测算文件若携带GF/GFP，仅保留为待核对副本。
capture confirm variable GF
if !_rc rename GF GF_measure
capture confirm variable GFP
if !_rc rename GFP GFP_measure

egen long __measure_city_id = group(Provname Cityname), label
xtset __measure_city_id Year

foreach v of global hq_base_outcomes {
    assert `v' > 0 if !missing(`v')
}

* 已提供终点版的口径逐项核对；可选口径未提供则不中止主回归。
foreach spec of global identity_specs {
    tempvar __diff
    generate double `__diff' = abs(`spec'_f1 - F.`spec') ///
        if !missing(`spec'_f1, F.`spec')
    quietly count if !missing(`__diff')
    local pairn = r(N)
    quietly summarize `__diff', meanonly
    local maxdiff = r(max)
    local passed = (`pairn' > 0 & `maxdiff' <= 1e-10)
    assert `passed' == 1
    post `identitypost' ("`spec'") (`pairn') (`maxdiff') (`passed')
}

postclose `specpost'
postclose `identitypost'
drop __measure_city_id
tempfile measured
save `measured', replace

/*--------------------- 2. 合并Cleaned并冻结主GF/GFP ----------------*/
display as result "===== 2. 合并Cleaned主面板 ====="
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
scalar MEASURE_MASTER_ONLY = r(N)
quietly count if _merge == 2
scalar MEASURE_USING_ONLY = r(N)
quietly count if _merge == 3
scalar MEASURE_MATCHED = r(N)
assert MEASURE_MATCHED > 0

* 测算样本可覆盖Cleaned之外城市；明示记录后仅保留实证主面板。
drop if _merge == 2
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
    generate double __GF_measurediff = abs(GF - GF_measure) ///
        if !missing(GF_measure)
    quietly summarize __GF_measurediff, meanonly
    scalar GF_MEASURE_MAXDIFF = r(max)
    assert GF_MEASURE_MAXDIFF <= 1e-12
}
capture confirm variable GFP_measure
if !_rc {
    scalar GFP_MEASURE_PRESENT = 1
    generate double __GFP_measurediff = abs(GFP - GFP_measure) ///
        if !missing(GFP_measure)
    quietly summarize __GFP_measurediff, meanonly
    scalar GFP_MEASURE_MAXDIFF = r(max)
    assert GFP_MEASURE_MAXDIFF <= 1e-12
}

drop __GF_frozen __GFP_frozen __GF_postdiff __GFP_postdiff
capture drop __GF_measurediff __GFP_measurediff

/*---------------- 3. 无GreenInvest GF的预设构念敏感性 ---------------*/
display as result "===== 3. 核对并合并剥离GreenInvest的GF ====="
scalar NOINVEST_PRESENT = 0
scalar NOINVEST_MASTER_ONLY = .
scalar NOINVEST_USING_ONLY = .
scalar NOINVEST_MATCHED = .
scalar NOINVEST_FROZEN_MAXDIFF = .
scalar NOINVEST_CORR_WITH_FROZEN = .

capture confirm file "$gf_sens"
if !_rc {
    preserve
        import delimited using "$gf_sens", clear varnames(1) ///
            encoding("utf-8") case(preserve) asdouble
        foreach v in Provname Cityname Year GF_noInvest_eps001 GF_frozen {
            confirm variable `v'
        }
        isid Provname Cityname Year
        keep Provname Cityname Year GF_noInvest_eps001 GF_frozen
        rename GF_noInvest_eps001 GF_noInvest
        rename GF_frozen GF_frozen_sens
        tempfile gfnoinvest
        save `gfnoinvest', replace
    restore

    merge 1:1 Provname Cityname Year using `gfnoinvest'
    quietly count if _merge == 1
    scalar NOINVEST_MASTER_ONLY = r(N)
    quietly count if _merge == 2
    scalar NOINVEST_USING_ONLY = r(N)
    quietly count if _merge == 3
    scalar NOINVEST_MATCHED = r(N)
    assert NOINVEST_MATCHED > 0
    drop if _merge == 2

    generate double __GF_frozen_sensdiff = abs(GF - GF_frozen_sens) ///
        if _merge == 3
    quietly summarize __GF_frozen_sensdiff, meanonly
    scalar NOINVEST_FROZEN_MAXDIFF = r(max)
    assert NOINVEST_FROZEN_MAXDIFF <= 1e-12
    quietly correlate GF GF_noInvest if _merge == 3
    scalar NOINVEST_CORR_WITH_FROZEN = r(rho)
    assert !missing(GF_noInvest) if _merge == 3

    drop _merge __GF_frozen_sensdiff GF_frozen_sens
    label variable GF_noInvest ///
        "剥离GreenInvest三指标GF（全局熵值、epsilon=0.001）"
    scalar NOINVEST_PRESENT = 1
}
else {
    display as text "未发现无GreenInvest面板，本次仅运行冻结四指标GF。"
}

/*-------------------------- 4. 面板和共同样本 -----------------------*/
display as result "===== 4. 构造城市面板和共同样本 ====="
egen long city_id = group(Provname Cityname), label
isid city_id Year
xtset city_id Year

foreach spec of global available_specs {
    label variable `spec'_f1 "高质量GML经济低碳转型：`spec'（t→t+1）"
}

foreach y of global hq_base_outcomes {
    quietly count if !missing(`y')
    assert r(N) > 0
    egen byte __tag_`y' = tag(city_id) if !missing(`y')
    quietly count if __tag_`y'
    assert r(N) >= 2
    drop __tag_`y'
}

egen byte __miss_common4 = rowmiss($hq_base_outcomes GF GFP $full_controls)
generate byte common_frozen4 = (__miss_common4 == 0)
drop __miss_common4

if scalar(NOINVEST_PRESENT) == 1 {
    egen byte __miss_common3 = rowmiss($hq_base_outcomes GF_noInvest GFP ///
        $full_controls)
    generate byte common_noInvest3 = (__miss_common3 == 0)
    drop __miss_common3
}

order Provname Cityname Year city_id $hq_base_outcomes ///
    $hq_endpoint_outcomes GF GFP
sort city_id Year
compress
save "$out/实证面板_高质量GML_GF_GFP.dta", replace
export delimited using "$out/实证面板_高质量GML_GF_GFP.csv", replace

/*-------------------------- 5. 描述统计 -------------------------------*/
display as result "===== 5. 高质量GML口径描述统计 ====="
tempname descpost
postfile `descpost' str20 method str32 outcome double N cities mean sd min ///
    p25 median p75 max share_gt1 between_sd within_sd ///
    using "$out/指标描述与变异分解_完整精度.dta", replace
global DESCPOST "`descpost'"

capture program drop hq_describe
program define hq_describe
    args method outcome
    quietly summarize `outcome', detail
    local n = r(N)
    local mean = r(mean)
    local sd = r(sd)
    local min = r(min)
    local p25 = r(p25)
    local med = r(p50)
    local p75 = r(p75)
    local max = r(max)
    quietly count if `outcome' > 1 & !missing(`outcome')
    local gt1 = r(N) / `n'

    tempvar tag citymean dev
    egen byte `tag' = tag(city_id) if !missing(`outcome')
    quietly count if `tag'
    local cities = r(N)
    bysort city_id: egen double `citymean' = mean(`outcome')
    quietly summarize `citymean' if `tag'
    local bsd = r(sd)
    generate double `dev' = `outcome' - `citymean' if !missing(`outcome')
    quietly summarize `dev', meanonly
    local wsd = r(sd)
    post $DESCPOST ("`method'") ("`outcome'") (`n') (`cities') ///
        (`mean') (`sd') (`min') (`p25') (`med') (`p75') (`max') ///
        (`gt1') (`bsd') (`wsd')
end

foreach spec of global available_specs {
    hq_describe "`spec'" `spec'_f1
}
postclose `descpost'
macro drop DESCPOST

/*------------------- 6. FE主效应与调节效应收集 -------------------*/
display as result "===== 6. 模型自身样本与共同样本FE回归 ====="
tempname regpost margpost
postfile `regpost' str20 analysis_set str16 gf_version str20 method ///
    str32 outcome str20 timing str6 model str12 equation str12 control_set ///
    str28 term str12 effect_role str4 headline double coefficient ///
    std_error p_value ci_low ci_high N cities r2_within year_min year_max ///
    str4 city_fe str4 year_fe str8 se_cluster str44 sample_definition ///
    using "$out/回归结果_完整精度.dta", replace
global REGPOST "`regpost'"

postfile `margpost' str16 gf_version str20 method str32 outcome ///
    str16 analysis_set str12 support_point double GFP_value marginal_effect ///
    std_error p_value ci_low ci_high N cities ///
    using "$out/调节边际效应_完整精度.dta", replace
global MARGPOST "`margpost'"

capture program drop hq_run_model
program define hq_run_model
    args analysis_set gf_version method outcome timing model equation ///
        control_set xvar rhs termlist sample_definition filter headline

    quietly xtreg `outcome' `rhs' i.Year if `filter', ///
        fe vce(cluster city_id)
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
            display as error "回归缺少预设项：`outcome'/`gf_version'/`model'/`equation'/`term'"
            exit 459
        }
        local se = _se[`term']
        local p = 2 * ttail(`dfr', abs(`b' / `se'))
        local crit = invttail(`dfr', 0.025)
        local lb = `b' - `crit' * `se'
        local ub = `b' + `crit' * `se'
        local role "other"
        if "`term'" == "`xvar'" local role "GF_main"
        if "`term'" == "GFP" local role "GFP_main"
        if "`term'" == "c.`xvar'#c.GFP" local role "GFxGFP"

        post $REGPOST ("`analysis_set'") ("`gf_version'") ///
            ("`method'") ("`outcome'") ("`timing'") ("`model'") ///
            ("`equation'") ("`control_set'") ("`term'") ("`role'") ///
            ("`headline'") (`b') (`se') (`p') (`lb') (`ub') ///
            (`N') (`cities') (`r2w') (`ymin') (`ymax') ///
            ("Yes") ("Yes") ("City") ("`sample_definition'")
    }

    * 完整调节模型在GFP实际支持内报告GF边际效应。
    if "`equation'" == "moderation" & "`model'" == "M3" {
        quietly summarize GFP if e(sample), detail
        local g75 = r(p75)
        local g90 = r(p90)
        local g95 = r(p95)
        local gvalues "0 `g75' `g90' `g95'"
        local glabels "GFP_0 GFP_P75 GFP_P90 GFP_P95"
        local j = 0
        foreach g of local gvalues {
            local ++j
            local glabel : word `j' of `glabels'
            quietly lincom `xvar' + (`g') * c.`xvar'#c.GFP
            post $MARGPOST ("`gf_version'") ("`method'") ///
                ("`outcome'") ("`analysis_set'") ("`glabel'") ///
                (`g') (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) ///
                (`N') (`cities')
        }
    }
end

capture program drop hq_run_six
program define hq_run_six
    args analysis_set gf_version method outcome xvar ///
        sample_definition filter headline

    hq_run_model "`analysis_set'" "`gf_version'" "`method'" ///
        "`outcome'" "base_t_to_t1" "M1" "main" "none" "`xvar'" ///
        "`xvar'" "`xvar'" "`sample_definition'" "`filter'" "`headline'"
    hq_run_model "`analysis_set'" "`gf_version'" "`method'" ///
        "`outcome'" "base_t_to_t1" "M2" "main" "partial" "`xvar'" ///
        "`xvar' $partial_controls" "`xvar'" ///
        "`sample_definition'" "`filter'" "`headline'"
    hq_run_model "`analysis_set'" "`gf_version'" "`method'" ///
        "`outcome'" "base_t_to_t1" "M3" "main" "full" "`xvar'" ///
        "`xvar' $full_controls" "`xvar'" ///
        "`sample_definition'" "`filter'" "`headline'"

    hq_run_model "`analysis_set'" "`gf_version'" "`method'" ///
        "`outcome'" "base_t_to_t1" "M1" "moderation" "none" "`xvar'" ///
        "c.`xvar'##c.GFP" "`xvar' GFP c.`xvar'#c.GFP" ///
        "`sample_definition'" "`filter'" "`headline'"
    hq_run_model "`analysis_set'" "`gf_version'" "`method'" ///
        "`outcome'" "base_t_to_t1" "M2" "moderation" "partial" "`xvar'" ///
        "c.`xvar'##c.GFP $partial_controls" ///
        "`xvar' GFP c.`xvar'#c.GFP" ///
        "`sample_definition'" "`filter'" "`headline'"
    hq_run_model "`analysis_set'" "`gf_version'" "`method'" ///
        "`outcome'" "base_t_to_t1" "M3" "moderation" "full" "`xvar'" ///
        "c.`xvar'##c.GFP $full_controls" ///
        "`xvar' GFP c.`xvar'#c.GFP" ///
        "`sample_definition'" "`filter'" "`headline'"
end

* A. 冻结四指标GF：主结果。核心FEC-CRS标记为标题口径。
local corelist "$core_specs"
local filllist "$fill_specs"
foreach spec of global available_specs {
    local corepos : list posof "`spec'" in corelist
    local fillpos : list posof "`spec'" in filllist
    local headline "No"
    local ownsample "own_available"
    if `corepos' > 0 local headline "Yes"
    if `fillpos' > 0 local ownsample "own_available_filled282"

    hq_run_six "model_specific" "frozen4" "`spec'" ///
        "`spec'_f1" "GF" "`ownsample'" "1" "`headline'"
    hq_run_six "common_methods" "frozen4" "`spec'" ///
        "`spec'_f1" "GF" "common_all_selected_methods" ///
        "common_frozen4 == 1" "No"
}

* B. 剥离GreenInvest的三指标GF：预设构念敏感性。
if scalar(NOINVEST_PRESENT) == 1 {
    foreach spec of global available_specs {
        local fillpos : list posof "`spec'" in filllist
        local ownsample "own_available_noInvest"
        if `fillpos' > 0 local ownsample "own_available_fill_noInvest"

        hq_run_six "model_specific" "noInvest3" "`spec'" ///
            "`spec'_f1" "GF_noInvest" "`ownsample'" "1" "No"
        hq_run_six "common_methods" "noInvest3" "`spec'" ///
            "`spec'_f1" "GF_noInvest" "common_all_selected_methods" ///
            "common_noInvest3 == 1" "No"
    }
}

postclose `regpost'
postclose `margpost'
macro drop REGPOST MARGPOST

/*----------------------- 7. BH校正与四位小数输出 --------------------*/
display as result "===== 7. 预设M3标题检验BH校正 ====="
use "$out/回归结果_完整精度.dta", clear
assert !missing(coefficient, std_error, p_value, ci_low, ci_high, N, cities)
generate long result_id = _n
generate str24 spec_tier = "optional"
replace spec_tier = "core" if inlist(method, "GML_FEC_CRS", "SBM_FEC_CRS")
replace spec_tier = "filled_sensitivity" if strpos(method, "_fill") > 0
generate str52 bh_family = ""
replace bh_family = gf_version + "_" + spec_tier + "_M3_GF" ///
    if analysis_set == "model_specific" & model == "M3" ///
    & equation == "main" & effect_role == "GF_main"
replace bh_family = gf_version + "_" + spec_tier + "_MOD3_GFxGFP" ///
    if analysis_set == "model_specific" & model == "M3" ///
    & equation == "moderation" & effect_role == "GFxGFP"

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
sort gf_version analysis_set method outcome equation model term
save "$out/回归结果_完整精度.dta", replace

preserve
    keep if !missing(p_bh)
    sort gf_version bh_family p_value method outcome
    save "$out/BH核心检验_完整精度.dta", replace
    format coefficient std_error p_value p_bh ci_low ci_high r2_within %12.4f
    format N cities year_min year_max %12.0f
    export delimited using "$out/BH核心检验_四位小数.csv", ///
        replace datafmt
restore

preserve
    format coefficient std_error p_value p_bh ci_low ci_high r2_within %12.4f
    format N cities year_min year_max %12.0f
    export delimited using "$out/回归结果_四位小数.csv", ///
        replace datafmt
restore

use "$out/调节边际效应_完整精度.dta", clear
format GFP_value marginal_effect std_error p_value ci_low ci_high %12.4f
format N cities %12.0f
sort gf_version analysis_set method outcome support_point
export delimited using "$out/调节边际效应_四位小数.csv", replace datafmt

use "$out/指标描述与变异分解_完整精度.dta", clear
format N cities %12.0f
format mean sd min p25 median p75 max share_gt1 between_sd within_sd %12.4f
sort method outcome
export delimited using "$out/指标描述与变异分解_四位小数.csv", replace datafmt

/*--------------------------- 8. RTF回归表 ----------------------------*/
display as result "===== 8. 输出四位小数RTF回归表 ====="
use "$out/实证面板_高质量GML_GF_GFP.dta", clear
xtset city_id Year

capture program drop hq_export_rtf
program define hq_export_rtf
    args outcome stem xvar gfver sampletag filter
    eststo clear
    quietly xtreg `outcome' `xvar' i.Year if `filter', ///
        fe vce(cluster city_id)
    eststo MAIN1
    quietly xtreg `outcome' `xvar' $partial_controls i.Year if `filter', ///
        fe vce(cluster city_id)
    eststo MAIN2
    quietly xtreg `outcome' `xvar' $full_controls i.Year if `filter', ///
        fe vce(cluster city_id)
    eststo MAIN3
    quietly xtreg `outcome' c.`xvar'##c.GFP i.Year if `filter', ///
        fe vce(cluster city_id)
    eststo MOD1
    quietly xtreg `outcome' c.`xvar'##c.GFP $partial_controls i.Year ///
        if `filter', fe vce(cluster city_id)
    eststo MOD2
    quietly xtreg `outcome' c.`xvar'##c.GFP $full_controls i.Year ///
        if `filter', fe vce(cluster city_id)
    eststo MOD3

    esttab MAIN1 MAIN2 MAIN3 MOD1 MOD2 MOD3 ///
        using "$out/回归表_`stem'_`gfver'_`sampletag'.rtf", replace ///
        cells("b(star fmt(4)) se(par fmt(4)) p(fmt(4))") ///
        star(* 0.10 ** 0.05 *** 0.01) drop(*.Year) compress nogaps ///
        stats(N N_g r2_w, fmt(0 0 4) ///
        labels("Observations" "Cities" "Within R2")) ///
        mtitles("MAIN-M1" "MAIN-M2" "MAIN-M3" ///
        "MOD-M1" "MOD-M2" "MOD-M3")
end

foreach spec of global available_specs {
    hq_export_rtf `spec'_f1 `spec' GF frozen4 own 1
    hq_export_rtf `spec'_f1 `spec' GF frozen4 common ///
        "common_frozen4 == 1"
}

if scalar(NOINVEST_PRESENT) == 1 {
    foreach spec of global available_specs {
        hq_export_rtf `spec'_f1 `spec' GF_noInvest noInvest3 own 1
        hq_export_rtf `spec'_f1 `spec' GF_noInvest noInvest3 common ///
            "common_noInvest3 == 1"
    }
}

/*------------------------- 9. 数据与样本核验 --------------------------*/
display as result "===== 9. 数据与样本核验清单 ====="
quietly count if GFP == 0
scalar GFP_ZERO_N = r(N)
scalar GFP_ZERO_SHARE = GFP_ZERO_N / CLEANED_N
quietly count if common_frozen4
scalar COMMON_FROZEN4_N = r(N)
local available_n : word count $available_specs
scalar AVAILABLE_SPEC_N = `available_n'
scalar COMMON_NOINVEST3_N = .
if scalar(NOINVEST_PRESENT) == 1 {
    quietly count if common_noInvest3
    scalar COMMON_NOINVEST3_N = r(N)
}

tempname qch
postfile `qch' str52 check double value str100 note ///
    using "$out/数据与样本核验_完整精度.dta", replace
post `qch' ("Measurement_rows") (MEASURE_N) ("LCT高质量GML多口径CSV")
post `qch' ("Measurement_cities") (MEASURE_CITIES) ("Provname-Cityname")
post `qch' ("Strict_measurement_rows") (STRICT_N) ("严格样本汇总表")
post `qch' ("Strict_measurement_cities") (STRICT_CITIES) ("严格样本汇总表")
post `qch' ("Filled_file_present") (FILLED_FILE_PRESENT) ("1=已合并_fill敏感性")
post `qch' ("Filled_measurement_rows") (FILLED_N) ("填补样本汇总表")
post `qch' ("Filled_measurement_cities") (FILLED_CITIES) ("填补样本汇总表")
post `qch' ("Filled_strict_matched") (FILLED_STRICT_MATCHED) ("严格-填补1:1匹配")
post `qch' ("Filled_strict_only") (FILLED_STRICT_ONLY) ("只在严格样本汇总表")
post `qch' ("Filled_using_only") (FILLED_USING_ONLY) ("只在填补样本汇总表")
post `qch' ("Measurement_year_min") (MEASURE_YMIN) ("测算年份起点")
post `qch' ("Measurement_year_max") (MEASURE_YMAX) ("测算年份终点")
post `qch' ("Variable_dictionary_present") (DICTIONARY_PRESENT) ("1=变量说明CSV与白名单双重限定")
post `qch' ("Selected_LCT_specifications") (AVAILABLE_SPEC_N) ("核心FEC-CRS必须在内")
post `qch' ("Cleaned_rows") (CLEANED_N) ("GF/GFP与控制变量主面板")
post `qch' ("Cleaned_cities") (CLEANED_CITIES) ("Provname-Cityname")
post `qch' ("Measurement_merge_matched") (MEASURE_MATCHED) ("测算与Cleaned匹配")
post `qch' ("Measurement_master_only") (MEASURE_MASTER_ONLY) ("Cleaned有而测算无")
post `qch' ("Measurement_using_only") (MEASURE_USING_ONLY) ("测算有而Cleaned无，已明示排除")
post `qch' ("GF_postmerge_max_absdiff") (GF_POSTMERGE_MAXDIFF) ("阈值1e-12")
post `qch' ("GFP_postmerge_max_absdiff") (GFP_POSTMERGE_MAXDIFF) ("阈值1e-12")
post `qch' ("GF_measure_copy_present") (GF_MEASURE_PRESENT) ("测算文件若带GF则核对")
post `qch' ("GFP_measure_copy_present") (GFP_MEASURE_PRESENT) ("测算文件若带GFP则核对")
post `qch' ("GF_measure_max_absdiff") (GF_MEASURE_MAXDIFF) ("阈值1e-12")
post `qch' ("GFP_measure_max_absdiff") (GFP_MEASURE_MAXDIFF) ("阈值1e-12")
post `qch' ("NoInvest_panel_present") (NOINVEST_PRESENT) ("1=已作预设敏感性")
post `qch' ("NoInvest_merge_matched") (NOINVEST_MATCHED) ("城市-年份精确匹配")
post `qch' ("NoInvest_master_only") (NOINVEST_MASTER_ONLY) ("实证面板有而GF敏感性面板无")
post `qch' ("NoInvest_using_only") (NOINVEST_USING_ONLY) ("GF敏感性面板有而实证面板无")
post `qch' ("NoInvest_frozenGF_maxdiff") (NOINVEST_FROZEN_MAXDIFF) ("冻结GF副本阈值1e-12")
post `qch' ("NoInvest_corr_frozenGF") (NOINVEST_CORR_WITH_FROZEN) ("仅作构念差异描述")
post `qch' ("GFP_zero_rows") (GFP_ZERO_N) ("政策关注度零值")
post `qch' ("GFP_zero_share") (GFP_ZERO_SHARE) ("政策关注度零值比例")
post `qch' ("Common_frozen4_rows") (COMMON_FROZEN4_N) ("所有已选LCT口径共同样本")
post `qch' ("Common_noInvest3_rows") (COMMON_NOINVEST3_N) ("所有已选LCT口径共同样本")
post `qch' ("Significance_based_filtering") (0) ("禁止按p值筛选")
postclose `qch'

use "$out/数据与样本核验_完整精度.dta", clear
format value %16.4f
export delimited using "$out/数据与样本核验_四位小数.csv", replace datafmt

use "$out/变量白名单与口径可用性_完整精度.dta", clear
format base_present endpoint_present dictionary_listed selected %12.0f
sort tier spec
export delimited using "$out/变量白名单与口径可用性_四位小数.csv", ///
    replace datafmt

use "$out/基期终点时序恒等核验_完整精度.dta", clear
format paired_N passed %12.0f
format max_abs_diff %12.4f
sort spec
export delimited using "$out/基期终点时序恒等核验_四位小数.csv", ///
    replace datafmt

display as result "===== 高质量GML全部预设回归运行完成 ====="
display as text "主结果：冻结四指标GF；无GreenInvest GF仅作构念敏感性。"
display as text "时序：基期t的GF/GFP解释t→t+1的LCT。"
display as text "结果目录：$out"
log close hqgml
exit, clear
