/* 两次干净运行并逐变量cf：第一次写正式目录，第二次写隔离目录。 */
version 18.0
clear all
set more off

args project_override measure_override

local env_project : environment LCT_EMP_ROOT
if `"`project_override'"' == "" {
    if `"`env_project'"' != "" local project `"`env_project'"'
    else local project `"`c(pwd)'"'
}
else local project `"`project_override'"'

if `"`measure_override'"' == "" {
    local measure `"`project'/../数据低碳转型/LCT超效率EBM_GML重测/结果_2012_2023/NLSUM主候选/LCT_EBM_GML_2012_2023_Stata短名.csv"'
}
else local measure `"`measure_override'"'

local main_do `"`project'/代码/实证_超效率EBM_GML_GF_GFP.do"'
local out_a `"`project'/超效率EBM_GML_LCT_GF_GFP结果"'
local out_b `"`out_a'/复现核验B"'

confirm file `"`main_do'"'
confirm file `"`measure'"'
capture mkdir `"`out_a'"'
capture mkdir `"`out_b'"'

do `"`main_do'"' `"`project'"' `"`measure'"' `"`out_a'"'
do `"`main_do'"' `"`project'"' `"`measure'"' `"`out_b'"'

capture log close _all
log using `"`out_a'/复现核验.log"', replace text name(repro)

local files ///
    实证面板_超效率EBM_GML_GF_GFP.dta ///
    回归结果_完整精度.dta ///
    调节边际效应_完整精度.dta ///
    BH预设M3检验_完整精度.dta ///
    数据与样本核验_完整精度.dta ///
    边际效应曲线_strict_tone_完整精度.dta ///
    边际效应曲线_common_eps_完整精度.dta ///
    边际效应曲线_carbon_slack_完整精度.dta

foreach f of local files {
    confirm file "`out_a'/`f'"
    confirm file "`out_b'/`f'"
    use "`out_a'/`f'", clear
    cf _all using "`out_b'/`f'", all
    display as result "CF_PASS: `f'"
}

display as result "DOUBLE_CLEAN_RUN_CF_ALL_PASS"
log close repro
