version 18.0
clear all
set more off

global project "/Users/feiyang/Desktop/实证研究"
global code    "$project/代码"
global out     "$project/非GML动态LCT实证结果"

confirm file "$out/非GML动态LCT_全部模型_完整精度.dta"
confirm file "$out/非GML动态LCT_调节边际效应_完整精度.dta"
confirm file "$out/非GML动态LCT_测算与实证面板.dta"

copy "$out/非GML动态LCT_全部模型_完整精度.dta" ///
    "$out/__repeatA_models.dta", replace
copy "$out/非GML动态LCT_调节边际效应_完整精度.dta" ///
    "$out/__repeatA_margins.dta", replace
copy "$out/非GML动态LCT_测算与实证面板.dta" ///
    "$out/__repeatA_panel.dta", replace

do "$code/实证_非GML动态LCT_GF_GFP.do"

capture log close _all
log using "$out/非GML动态LCT_重复运行一致性核验.log", replace text

use "$out/__repeatA_models.dta", clear
cf _all using "$out/非GML动态LCT_全部模型_完整精度.dta", all
display as result "全部模型重复运行逐值一致：PASS"

use "$out/__repeatA_margins.dta", clear
cf _all using "$out/非GML动态LCT_调节边际效应_完整精度.dta", all
display as result "边际效应重复运行逐值一致：PASS"

use "$out/__repeatA_panel.dta", clear
cf _all using "$out/非GML动态LCT_测算与实证面板.dta", all
display as result "测算与实证面板重复运行逐值一致：PASS"

erase "$out/__repeatA_models.dta"
erase "$out/__repeatA_margins.dta"
erase "$out/__repeatA_panel.dta"

log close
