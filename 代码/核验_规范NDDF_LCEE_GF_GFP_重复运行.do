/* 规范NDDF LCEE实证：两次独立Stata进程逐值核验。 */
version 18.0
clear all
set more off
set linesize 255

global project "/Users/feiyang/Desktop/实证研究"
global out "$project/规范NDDF_LCEE_GF_GFP_独立实证结果"

capture log close _all
log using "$out/规范NDDF_LCEE_GF_GFP_重复运行一致性核验.log", replace text name(verify)

display as result "===== 逐值核验：全部模型 ====="
use "$out/__run1_全部模型.dta", clear
cf _all using "$out/__run2_全部模型.dta", all verbose
display as result "PASS_MODELS"

display as result "===== 逐值核验：边际效应 ====="
use "$out/__run1_边际效应.dta", clear
cf _all using "$out/__run2_边际效应.dta", all verbose
display as result "PASS_MARGINS"

display as result "===== 逐值核验：指标审计 ====="
use "$out/__run1_指标审计.dta", clear
cf _all using "$out/__run2_指标审计.dta", all verbose
display as result "PASS_AUDIT"

display as result "===== 逐值核验：分析面板 ====="
use "$out/__run1_分析面板.dta", clear
cf _all using "$out/__run2_分析面板.dta", all verbose
display as result "PASS_PANEL"

display as result "NORM_NDDF_LCEE_REPEATABILITY_VERIFICATION_COMPLETED"
log close verify

