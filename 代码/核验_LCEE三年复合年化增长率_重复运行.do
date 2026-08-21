/* 两次独立Stata进程的逐变量、逐观测复现核验。 */
version 18.0
clear all
set more off
set linesize 255

global project "/Users/feiyang/Desktop/实证研究"
global out "$project/LCEE三年复合年化增长率_独立实证结果"

capture log close _all
log using "$out/LCEE三年复合年化增长率_重复运行一致性核验.log", replace text name(verify)

display as result "===== 逐值核验：回归模型 ====="
use "$out/__run1_全部模型.dta", clear
cf _all using "$out/__run2_全部模型.dta", all verbose
display as result "PASS_MODELS"

display as result "===== 逐值核验：边际效应 ====="
use "$out/__run1_边际效应.dta", clear
cf _all using "$out/__run2_边际效应.dta", all verbose
display as result "PASS_MARGINS"

display as result "===== 逐值核验：测算与分析面板 ====="
use "$out/__run1_分析面板.dta", clear
cf _all using "$out/__run2_分析面板.dta", all verbose
display as result "PASS_PANEL"

display as result "LCEE3_CAGR_REPEATABILITY_VERIFICATION_COMPLETED"
log close verify

