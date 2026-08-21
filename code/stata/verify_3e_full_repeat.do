/* runA与runB的DTA产物逐变量、逐值cf\n   调用：do "verify_3e_full_repeat.do" /path/to/3E-output-root */
version 18.0
clear all
set more off
args out_root
if "`out_root'"=="" local out_root "`c(pwd)'/3E_FULL_EBM_GML_LCT_GF_GFP结果"
capture mkdir "`out_root'/核验"
capture log close _all
log using "`out_root'/核验/重复运行逐值核验.log", replace text name(v)
local files ///
    实证面板_3E_FULL_EBM_GML_GF_GFP.dta ///
    测度与Cleaned未匹配键_完整精度.dta ///
    回归结果_完整精度.dta ///
    核心回归结果_完整精度.dta ///
    调节边际效应_完整精度.dta ///
    数据与样本核验_完整精度.dta
foreach f of local files {
    display as result "===== cf: `f' ====="
    use "`out_root'/runA/`f'", clear
    sort _all, stable
    tempfile a
    save `a', replace
    use "`out_root'/runB/`f'", clear
    sort _all, stable
    cf _all using `a', all
}
display as result "3E_FULL_REPEAT_CF_PASS"
log close v
