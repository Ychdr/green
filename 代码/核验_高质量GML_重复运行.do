/* 比较实证_高质量GML_GF_GFP.do两次独立Stata运行的完整精度结果。 */
version 18.0
clear all
set more off
set linesize 255

global out "/Users/feiyang/Desktop/实证研究/LCT高质量GML_GF_GFP结果"

capture log close _all
log using "$out/rerun_cf_verification.log", replace text name(cfhq)

local stems ///
    "回归结果_完整精度 调节边际效应_完整精度 BH核心检验_完整精度 指标描述与变异分解_完整精度 数据与样本核验_完整精度"

foreach stem of local stems {
    display as result "===== cf: `stem' ====="
    confirm file "$out/`stem'_重复运行A.dta"
    confirm file "$out/`stem'.dta"
    use "$out/`stem'.dta", clear
    cf _all using "$out/`stem'_重复运行A.dta", all
    save "$out/`stem'_重复运行B.dta", replace
}

display as result "===== INDEPENDENT RERUN CF ALL VARIABLES PASSED ====="
log close cfhq
exit, clear
