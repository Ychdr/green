version 18.0
clear all
set more off

global out "/Users/feiyang/Desktop/实证研究/LCT多口径重构与回归结果"

capture log close _all
log using "$out/重复运行_完整精度一致性核验.log", text replace

use "$out/回归结果_完整精度_重复运行A.dta", clear
isid analysis_set family outcome timing model term
assert _N == 308

cf _all using "$out/回归结果_完整精度_重复运行B.dta", all
display as result "FORMAL_RUN_DTA_IDENTICAL=1"

log close
exit, clear
