/*=============================================================================
  3E_FULL（2012—2023）regular EBM-GML：GF与GF×GFP实证

  - 基期t的GF/GFP解释t→t+1的EBM-GML，回归基期为2012—2022。
  - strict/common/carbon三个事前参数口径并列报告，不按显著性选参。
  - GF、GFP和八项控制只读Cleaned；城市/年份FE，城市聚类标准误。
  - super在深圳市2023年不可行，只跑可行链接诊断，不进BH或标题结论。
  - 3E_FULL是电力+市辖区燃气/LPG代理，不是城市终端能源消费总量。

  调用：
    do "实证_3E_FULL_EBM_GML_GF_GFP.do" run_label project measure_csv out_dir
  环境变量（均可选）：
    LCT_EMP_ROOT LCT_DATA_ROOT LCT_3E_MEASURE LCT_CLEANED_XLSX LCT_3E_OUT
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000
capture set processors 1
set seed 20260821

args run_label project_override measure_override out_override
if "`run_label'" == "" local run_label "A"

local env_project : environment LCT_EMP_ROOT
if "`project_override'" != "" global project "`project_override'"
else if "`env_project'" != "" global project "`env_project'"
else global project "`c(pwd)'"

local env_data : environment LCT_DATA_ROOT
if "`env_data'" == "" local env_data "$project/../数据低碳转型"
local env_measure : environment LCT_3E_MEASURE
if "`measure_override'" != "" global measure "`measure_override'"
else if "`env_measure'" != "" global measure "`env_measure'"
else global measure "`env_data'/LCT超效率EBM_GML重测/结果_2012_2023/3E_FULL敏感性/LCT_EBM_GML_2012_2023_Stata短名.csv"

local env_cleaned : environment LCT_CLEANED_XLSX
if "`env_cleaned'" != "" global cleaned "`env_cleaned'"
else global cleaned "$project/整合完成数据_Cleaned.xlsx"

local env_out : environment LCT_3E_OUT
if "`out_override'" != "" global out "`out_override'"
else if "`env_out'" != "" global out "`env_out'/run`run_label'"
else global out "$project/3E_FULL_EBM_GML_LCT_GF_GFP结果/run`run_label'"

global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"
capture mkdir "$project/3E_FULL_EBM_GML_LCT_GF_GFP结果"
capture mkdir "$out"
capture log close _all
log using "$out/实证_3E_FULL_EBM_GML_GF_GFP.log", replace text name(e3f)
confirm file "$measure"
confirm file "$cleaned"

/* 1. 测度数据验收 */
import delimited using "$measure", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
quietly count
assert r(N) == 3252
scalar MEASURE_N = r(N)
egen byte __tag = tag(Provname Cityname)
quietly count if __tag
assert r(N) == 271
scalar MEASURE_CITIES = r(N)
drop __tag
by Year, sort: assert _N == 271

local specs "st ce cb"
foreach s of local specs {
    foreach v in eg_e3f_r_`s' lct_e3f_r_`s' lct_e3f_r_`s'_f1 ///
        lct_e3f_r_`s'_a1 eg_e3f_s_`s' eg_e3f_s_`s'_ok ///
        lct_e3f_s_`s'_f1 {
        confirm numeric variable `v'
    }
    assert eg_e3f_r_`s' > 0 & eg_e3f_r_`s' <= 1 + 1e-8
    assert missing(lct_e3f_r_`s'_f1) if Year == 2023
    assert !missing(lct_e3f_r_`s'_f1) if Year <= 2022
    quietly count if !missing(lct_e3f_r_`s'_f1)
    assert r(N) == 2981
    tempvar d
    generate double `d' = abs(lct_e3f_r_`s'_a1-lct_e3f_r_`s'_f1) ///
        if !missing(lct_e3f_r_`s'_a1,lct_e3f_r_`s'_f1)
    quietly summarize `d', meanonly
    assert r(max) <= 1e-10
    drop `d'

    assert inlist(eg_e3f_s_`s'_ok,0,1)
    assert eg_e3f_s_`s'_ok == !missing(eg_e3f_s_`s')
    quietly count if eg_e3f_s_`s'_ok == 0
    assert r(N) == 1
    assert Provname=="广东" & Cityname=="深圳市" & Year==2023 ///
        if eg_e3f_s_`s'_ok==0
    quietly count if !missing(lct_e3f_s_`s'_f1)
    assert r(N) == 2980
}

egen long __cid = group(Provname Cityname)
xtset __cid Year
foreach s of local specs {
    tempvar d
    generate double `d' = abs(lct_e3f_r_`s'_f1-F.lct_e3f_r_`s') ///
        if !missing(lct_e3f_r_`s'_f1,F.lct_e3f_r_`s')
    quietly count if !missing(`d')
    assert r(N) == 2981
    quietly summarize `d', meanonly
    assert r(max) <= 1e-10
    drop `d'
}
drop __cid
tempfile measured
save `measured', replace

/* 2. 合并冻结的GF/GFP主面板 */
import excel "$cleaned", sheet("Sheet1") firstrow clear
isid Provname Cityname Year
assert inrange(Year,2012,2023)
quietly count
assert r(N)==3325
scalar CLEANED_N=r(N)
egen byte __tag=tag(Provname Cityname)
quietly count if __tag
assert r(N)==282
scalar CLEANED_CITIES=r(N)
drop __tag
foreach v in GF GFP $controls {
    confirm numeric variable `v'
    assert !missing(`v')
}
clonevar __GF=GF
clonevar __GFP=GFP
merge 1:1 Provname Cityname Year using `measured'
quietly count if _merge==1
scalar MERGE_MASTER_ONLY=r(N)
quietly count if _merge==2
scalar MERGE_USING_ONLY=r(N)
quietly count if _merge==3
scalar MERGE_MATCHED=r(N)
assert MERGE_MATCHED==3201
assert MERGE_MASTER_ONLY==124
assert MERGE_USING_ONLY==51
preserve
    keep if _merge!=3
    generate str20 merge_status=cond(_merge==1,"Cleaned_only","3E_only")
    keep Provname Cityname Year merge_status
    sort merge_status Provname Cityname Year
    save "$out/测度与Cleaned未匹配键_完整精度.dta", replace
    export delimited using "$out/测度与Cleaned未匹配键.csv", replace
restore
drop if _merge==2
drop _merge
generate double __dGF=abs(GF-__GF)
generate double __dGFP=abs(GFP-__GFP)
quietly summarize __dGF, meanonly
scalar GF_MAXDIFF=r(max)
quietly summarize __dGFP, meanonly
scalar GFP_MAXDIFF=r(max)
assert GF_MAXDIFF<=1e-12 & GFP_MAXDIFF<=1e-12
drop __GF __GFP __dGF __dGFP
egen long city_id=group(Provname Cityname), label
isid city_id Year
xtset city_id Year
egen byte __miss=rowmiss(lct_e3f_r_st_f1 lct_e3f_r_ce_f1 ///
    lct_e3f_r_cb_f1 GF GFP $controls)
generate byte common_regular=(__miss==0)
drop __miss
quietly count if common_regular
assert r(N)==2931
scalar REG_N=r(N)
egen byte __tag=tag(city_id) if common_regular
quietly count if __tag
assert r(N)==271
scalar REG_CITIES=r(N)
drop __tag
egen byte __miss=rowmiss(lct_e3f_s_st_f1 lct_e3f_s_ce_f1 ///
    lct_e3f_s_cb_f1 GF GFP $controls)
generate byte common_super=(__miss==0)
drop __miss
quietly count if common_super
assert r(N)==2930
scalar SUPER_N=r(N)
compress
save "$out/实证面板_3E_FULL_EBM_GML_GF_GFP.dta", replace

/* 3. M3主效应、调节效应和条件边际效应 */
tempname rp mp
postfile `rp' str18 analysis_set str28 method str32 outcome ///
    str14 equation str20 term str14 role str12 report_tier ///
    double coefficient std_error p_value ci_low ci_high N cities ///
    r2_within year_min year_max using "$out/回归结果_完整精度.dta", replace
global RP "`rp'"
postfile `mp' str28 method str32 outcome str12 support_point ///
    double GFP_value marginal_effect std_error p_value ci_low ci_high ///
    N cities using "$out/调节边际效应_完整精度.dta", replace
global MP "`mp'"

capture program drop e3f_model
program define e3f_model
    args aset method outcome equation tier domarg
    local sampleif "if !missing(`outcome')"
    if "`aset'"=="exclude_break2016" ///
        local sampleif "if !missing(`outcome') & Year!=2016"
    if "`aset'"=="postbreak2017_22" ///
        local sampleif "if !missing(`outcome') & inrange(Year,2017,2022)"
    if "`equation'"=="main" {
        quietly xtreg `outcome' GF $controls i.Year `sampleif', ///
            fe vce(cluster city_id)
        local terms "GF"
    }
    else {
        quietly xtreg `outcome' c.GF##c.GFP $controls i.Year ///
            `sampleif', fe vce(cluster city_id)
        local terms "GF GFP c.GF#c.GFP"
    }
    local N=e(N)
    local G=e(N_g)
    local R=e(r2_w)
    local df=e(df_r)
    quietly summarize Year if e(sample), meanonly
    local ymin=r(min)
    local ymax=r(max)
    foreach term of local terms {
        local b=_b[`term']
        local se=_se[`term']
        local p=2*ttail(`df',abs(`b'/`se'))
        local cv=invttail(`df',.025)
        local lb=`b'-`cv'*`se'
        local ub=`b'+`cv'*`se'
        local role "other"
        if "`term'"=="GF" local role "GF_main"
        if "`term'"=="GFP" local role "GFP_main"
        if "`term'"=="c.GF#c.GFP" local role "GFxGFP"
        post $RP ("`aset'") ("`method'") ("`outcome'") ("`equation'") ///
            ("`term'") ("`role'") ("`tier'") (`b') (`se') (`p') ///
            (`lb') (`ub') (`N') (`G') (`R') (`ymin') (`ymax')
    }
    if "`domarg'"=="Yes" {
        quietly summarize GFP if e(sample), detail
        local vals "0 `r(p75)' `r(p90)' `r(p95)'"
        local labs "GFP_0 GFP_P75 GFP_P90 GFP_P95"
        forvalues j=1/4 {
            local g: word `j' of `vals'
            local lab: word `j' of `labs'
            quietly lincom GF+(`g')*c.GF#c.GFP
            post $MP ("`method'") ("`outcome'") ("`lab'") (`g') ///
                (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) (`N') (`G')
        }
    }
end

foreach pair in "strict_tone st" "common_eps_extension ce" ///
    "carbon_slack_extension cb" {
    local m: word 1 of `pair'
    local c: word 2 of `pair'
    e3f_model "regular" "`m'" "lct_e3f_r_`c'_f1" "main" "Core" "No"
    e3f_model "regular" "`m'" "lct_e3f_r_`c'_f1" "moderation" "Core" "Yes"
    e3f_model "super_diagnostic" "super_`m'" "lct_e3f_s_`c'_f1" ///
        "main" "Diagnostic" "No"
    e3f_model "super_diagnostic" "super_`m'" "lct_e3f_s_`c'_f1" ///
        "moderation" "Diagnostic" "No"

    * 预设数据质量诊断：不进入主BH，也不替代完整时期结果。
    * Year=2016的因变量是2016→2017，故删去该基期即排除系统断点链接。
    e3f_model "exclude_break2016" "`m'" "lct_e3f_r_`c'_f1" ///
        "main" "DataQuality" "No"
    e3f_model "exclude_break2016" "`m'" "lct_e3f_r_`c'_f1" ///
        "moderation" "DataQuality" "No"
    * 断点后期只使用2017—2022基期，即2017→2018至2022→2023。
    e3f_model "postbreak2017_22" "`m'" "lct_e3f_r_`c'_f1" ///
        "main" "DataQuality" "No"
    e3f_model "postbreak2017_22" "`m'" "lct_e3f_r_`c'_f1" ///
        "moderation" "DataQuality" "No"
}
postclose `rp'
postclose `mp'
macro drop RP MP

/* 4. BH：三参数口径的GF、交互；边际效应同时给支持点内与12项全局BH */
use "$out/回归结果_完整精度.dta", clear
generate long result_id=_n
generate str24 bh_family=""
replace bh_family="regular_M3_GF" if analysis_set=="regular" & ///
    equation=="main" & role=="GF_main"
replace bh_family="regular_M3_GFxGFP" if analysis_set=="regular" & ///
    equation=="moderation" & role=="GFxGFP"
preserve
    keep if bh_family!=""
    sort bh_family p_value result_id
    by bh_family: generate int bh_rank=_n
    by bh_family: generate int bh_tests=_N
    generate double qraw=p_value*bh_tests/bh_rank
    gsort bh_family -bh_rank
    by bh_family: generate double q_value=qraw if _n==1
    by bh_family: replace q_value=min(qraw,q_value[_n-1]) if _n>1
    replace q_value=min(q_value,1)
    keep result_id bh_rank bh_tests q_value
    tempfile rb
    save `rb', replace
restore
merge 1:1 result_id using `rb', nogen
assert q_value+1e-12>=p_value if !missing(q_value)
sort analysis_set method equation term
save "$out/回归结果_完整精度.dta", replace
preserve
    keep if analysis_set=="regular" & ///
        ((equation=="main" & role=="GF_main") | ///
         (equation=="moderation" & role=="GFxGFP"))
    sort equation method
    save "$out/核心回归结果_完整精度.dta", replace
    format coefficient std_error p_value q_value ci_low ci_high r2_within %12.4f
    format N cities year_min year_max %12.0f
    export delimited using "$out/核心回归结果_四位小数.csv", replace datafmt
restore
preserve
    format coefficient std_error p_value q_value ci_low ci_high r2_within %12.4f
    format N cities year_min year_max %12.0f
    export delimited using "$out/回归结果_四位小数.csv", replace datafmt
restore

use "$out/调节边际效应_完整精度.dta", clear
generate long result_id=_n
preserve
    sort support_point p_value result_id
    by support_point: generate int bh_support_rank=_n
    by support_point: generate int bh_support_tests=_N
    generate double qraw=p_value*bh_support_tests/bh_support_rank
    gsort support_point -bh_support_rank
    by support_point: generate double q_support=qraw if _n==1
    by support_point: replace q_support=min(qraw,q_support[_n-1]) if _n>1
    replace q_support=min(q_support,1)
    keep result_id bh_support_rank bh_support_tests q_support
    tempfile mb1
    save `mb1', replace
restore
merge 1:1 result_id using `mb1', nogen
preserve
    sort p_value result_id
    generate int bh_global_rank=_n
    generate int bh_global_tests=_N
    generate double qraw=p_value*bh_global_tests/bh_global_rank
    gsort -bh_global_rank
    generate double q_global=qraw if _n==1
    replace q_global=min(qraw,q_global[_n-1]) if _n>1
    replace q_global=min(q_global,1)
    keep result_id bh_global_rank bh_global_tests q_global
    tempfile mb2
    save `mb2', replace
restore
merge 1:1 result_id using `mb2', nogen
assert q_support+1e-12>=p_value
assert q_global+1e-12>=p_value
sort support_point method
save "$out/调节边际效应_完整精度.dta", replace
format GFP_value marginal_effect std_error p_value ci_low ci_high ///
    q_support q_global %12.4f
format N cities %12.0f
export delimited using "$out/调节边际效应_四位小数.csv", replace datafmt

/* 5. 样本/支持区间质量表 */
use "$out/实证面板_3E_FULL_EBM_GML_GF_GFP.dta", clear
quietly count if common_regular & GFP==0
scalar GFP_ZERO_N=r(N)
scalar GFP_ZERO_SHARE=r(N)/REG_N
quietly summarize GFP if common_regular, detail
scalar GFP_MIN=r(min)
scalar GFP_P75=r(p75)
scalar GFP_P90=r(p90)
scalar GFP_P95=r(p95)
scalar GFP_MAX=r(max)
tempname qp
postfile `qp' str48 check double value str110 note ///
    using "$out/数据与样本核验_完整精度.dta", replace
post `qp' ("Measurement_rows") (MEASURE_N) ("3E_FULL 271城x12年")
post `qp' ("Measurement_cities") (MEASURE_CITIES) ("Provname-Cityname")
post `qp' ("Measurement_year_min") (2012) ("测度起点")
post `qp' ("Measurement_year_max") (2023) ("测度终点")
post `qp' ("Regular_forward_links_each") (2981) ("271城x11条t到t+1链接")
post `qp' ("Super_forward_links_each") (2980) ("深圳2023不可行使一条前向链接缺失")
post `qp' ("Super_infeasible_each_spec") (1) ("广东-深圳市-2023")
post `qp' ("Cleaned_rows") (CLEANED_N) ("GF/GFP与控制变量主数据")
post `qp' ("Cleaned_cities") (CLEANED_CITIES) ("Cleaned城市数")
post `qp' ("Merge_matched") (MERGE_MATCHED) ("Cleaned与3E_FULL匹配")
post `qp' ("Merge_master_only") (MERGE_MASTER_ONLY) ("Cleaned有而3E无")
post `qp' ("Merge_using_only") (MERGE_USING_ONLY) ("3E有而Cleaned无")
post `qp' ("Regular_fullcontrol_N") (REG_N) ("三个regular口径共同样本")
post `qp' ("Regular_fullcontrol_cities") (REG_CITIES) ("共同样本城市数")
post `qp' ("Super_fullcontrol_N") (SUPER_N) ("super可行链接共同样本")
post `qp' ("GF_merge_nonmutation_maxdiff") (GF_MAXDIFF) ("GF只读Cleaned")
post `qp' ("GFP_merge_nonmutation_maxdiff") (GFP_MAXDIFF) ("GFP只读Cleaned")
post `qp' ("GFP_zero_N_regular") (GFP_ZERO_N) ("regular样本GFP零值")
post `qp' ("GFP_zero_share_regular") (GFP_ZERO_SHARE) ("regular样本零值比例")
post `qp' ("GFP_min_regular") (GFP_MIN) ("支持区间")
post `qp' ("GFP_p75_regular") (GFP_P75) ("支持点")
post `qp' ("GFP_p90_regular") (GFP_P90) ("支持点")
post `qp' ("GFP_p95_regular") (GFP_P95) ("支持点")
post `qp' ("GFP_max_regular") (GFP_MAX) ("支持区间")
post `qp' ("Significance_based_filtering") (0) ("未按符号或p值筛选")
postclose `qp'
use "$out/数据与样本核验_完整精度.dta", clear
format value %16.4f
export delimited using "$out/数据与样本核验_四位小数.csv", replace datafmt

display as result "3E_FULL_STATA_COMPLETE; run=`run_label'"
display as text "regular基期回归：2012—2022；super仅诊断。"
display as text "输出目录：$out"
log close e3f
