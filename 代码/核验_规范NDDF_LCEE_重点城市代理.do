/* 第二次干净运行后的逐变量、逐观测一致性核验 */
version 18.0
clear all
set more off

global out "/Users/feiyang/Desktop/实证研究/规范NDDF_LCEE_重点城市代理结果"
capture log close _all
log using "$out/重复运行逐值核验.log", replace text

use "$out/规范NDDF_重点城市子样本结果_完整精度.dta", clear
cf _all using "$out/重复运行A_规范NDDF_重点城市子样本结果_完整精度.dta", all
display as result "PASS：10城子样本结果逐变量逐观测完全一致"

use "$out/规范NDDF_重点城市正式差异_完整精度.dta", clear
cf _all using "$out/重复运行A_规范NDDF_重点城市正式差异_完整精度.dta", all
display as result "PASS：正式组间差异逐变量逐观测完全一致"

use "$out/规范NDDF_重点城市样本审计_完整精度.dta", clear
cf _all using "$out/重复运行A_规范NDDF_重点城市样本审计_完整精度.dta", all
display as result "PASS：样本审计逐变量逐观测完全一致"

display as result "全部重复运行核验通过。"
log close
