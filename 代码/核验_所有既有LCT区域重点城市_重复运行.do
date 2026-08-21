version 18.0
clear all
set more off

global project "/Users/feiyang/Desktop/实证研究"
global out "$project/所有既有LCT_区域与重点城市异质性结果"

do "$project/代码/运行A_所有既有LCT区域重点城市.do"
do "$project/代码/运行B_所有既有LCT区域重点城市.do"

* run仅为运行标签，A/B必然不同；核验时明确排除该非统计字段。
capture program drop compare_ab
program define compare_ab
    syntax, STEM(string)
    tempfile a_without_tag
    use "$out/`stem'_A.dta", clear
    capture drop run
    sort _all
    save `a_without_tag', replace
    use "$out/`stem'_B.dta", clear
    capture drop run
    sort _all
    cf _all using `a_without_tag', all
    display as result "A_B_CF_PASS: `stem'"
end

compare_ab, stem("分组子样本结果_完整精度")
compare_ab, stem("正式组间斜率差_完整精度")
compare_ab, stem("分组条件边际效应_完整精度")
compare_ab, stem("分组样本覆盖_完整精度")
compare_ab, stem("城市分组映射_完整精度")
compare_ab, stem("运行与映射核验_完整精度")

display as result "REGIONAL_ALL_LCT_REPEATABILITY_VERIFICATION_COMPLETED"
exit, clear
