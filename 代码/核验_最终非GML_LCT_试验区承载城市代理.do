/*=============================================================================
  最终非GML LCT重点城市代理：第二次干净运行后的逐值一致性核验

  使用方法：
    1. 先从干净Stata会话运行“实证_最终非GML_LCT_试验区承载城市代理.do”；
    2. 再运行本文件，将当前结果与已冻结的成功运行A逐变量、逐观测比较。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255

global out "/Users/feiyang/Desktop/实证研究/非GML动态LCT_重点城市代理结果"

capture log close _all
log using "$out/重复运行逐值核验.log", replace text

use "$out/重点城市分组回归_完整精度.dta", clear
cf _all using "$out/重复运行A_重点城市分组回归_完整精度.dta", all
display as result "PASS：分组回归逐变量逐观测完全一致"

use "$out/重点城市正式组间检验_完整精度.dta", clear
cf _all using "$out/重复运行A_重点城市正式组间检验_完整精度.dta", all
display as result "PASS：正式组间检验逐变量逐观测完全一致"

use "$out/重点城市样本窗口核验_完整精度.dta", clear
cf _all using "$out/重复运行A_重点城市样本窗口核验_完整精度.dta", all
display as result "PASS：样本窗口核验逐变量逐观测完全一致"

display as result "全部重复运行逐值核验通过。"
log close
