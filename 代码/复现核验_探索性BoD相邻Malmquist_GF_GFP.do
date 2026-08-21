version 18.0
clear
set more off

global out "/Users/feiyang/Desktop/实证研究/LCT探索性BoD相邻Malmquist结果"
capture log close _all
log using "$out/双重复跑一致性核验.log", replace text

use "$out/探索性BoD回归结果_完整精度_A.dta", clear
cf _all using "$out/探索性BoD回归结果_完整精度_B.dta", all verbose
display as result "REGRESSION_A_B_CF_PASSED"

use "$out/探索性BoD调节边际效应_完整精度_A.dta", clear
cf _all using "$out/探索性BoD调节边际效应_完整精度_B.dta", all verbose
display as result "MARGINAL_EFFECT_A_B_CF_PASSED"

use "$out/权重非唯一性样本审计_A.dta", clear
cf _all using "$out/权重非唯一性样本审计_B.dta", all verbose
display as result "WEIGHT_AUDIT_A_B_CF_PASSED"

display as result "EXPLORATORY_BOD_AM_DOUBLE_RERUN_VERIFIED"
log close
