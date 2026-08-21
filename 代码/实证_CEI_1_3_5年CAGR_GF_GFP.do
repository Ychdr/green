/*=============================================================================
  碳排放强度倒数（CEI）：1、3、5年复合年化增长率及GF/GFP回归

  定义：CEI = 1 / 碳排放强度 = GDP / CO2
        LCT_CEI_h(t)=100*[(CEI(t+h)/CEI(t))^(1/h)-1]，h=1,3,5

  回归：
    (1) GF主效应：LCT_CEI_h = GF + Controls8 + CityFE + YearFE
    (2) 调节效应：LCT_CEI_h = GF + GFP + GF×GFP
                                  + Controls8 + CityFE + YearFE
  标准误在城市层面聚类。

  数据边界：只使用2012—2023年CEI；不使用源文件中的2024年数据，
            不对2023年以后结果作外推或补值。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

global project   "/Users/feiyang/Desktop/实证研究"
global cleaned   "$project/整合完成数据_Cleaned.xlsx"
global cei_xlsx  "/Users/feiyang/Desktop/数据低碳转型/2000-2024年地级市碳排放强度.xlsx"
global out       "$project/CEI_1_3_5年CAGR回归结果"
global controls8 "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

capture mkdir "$out"
capture log close _all
log using "$out/实证_CEI_1_3_5年CAGR_GF_GFP.log", replace text

display as result "===== 0. 输入验收 ====="
confirm file "$cleaned"
confirm file "$cei_xlsx"
which xtreg
which esttab

/*-------------------- 1. 完整CEI源面板生成增长率 -------------------*/
display as result "===== 1. 在完整CEI源面板构造1/3/5年CAGR ====="
* 源Sheet存在延伸至Excel末行的空白格式；有效数据严格位于A1:G3849。
import excel "$cei_xlsx", sheet("12-24") cellrange(A1:G3849) firstrow clear

foreach v in Provname Cityname Year CEI {
    confirm variable `v'
}
isid Provname Cityname Year
assert inrange(Year, 2012, 2024)
quietly count
assert r(N) == 3848

keep if inrange(Year, 2012, 2023)
quietly count
assert r(N) == 3552
assert CEI > 0 & CEI < .

egen long __source_city = group(Provname Cityname)
xtset __source_city Year
by __source_city: assert _N == 12
quietly egen byte __citytag = tag(__source_city)
quietly count if __citytag
assert r(N) == 296
drop __citytag

foreach h in 1 3 5 {
    generate double LCT_CEI_CAGR`h' = ///
        100*((F`h'.CEI/CEI)^(1/`h')-1) if CEI > 0 & F`h'.CEI > 0
    label variable LCT_CEI_CAGR`h' ///
        "CEI的`h'年复合年化增长率(%)"
    assert missing(LCT_CEI_CAGR`h') if Year > 2023-`h'
}

quietly count if !missing(LCT_CEI_CAGR1)
assert r(N) == 3256
quietly count if !missing(LCT_CEI_CAGR3)
assert r(N) == 2664
quietly count if !missing(LCT_CEI_CAGR5)
assert r(N) == 2072

rename CEI CEI_source
drop __source_city
keep Provname Cityname Year CEI_source LCT_CEI_CAGR1 ///
    LCT_CEI_CAGR3 LCT_CEI_CAGR5
tempfile cei_dynamic
save `cei_dynamic', replace

/*-------------------- 2. 合并Cleaned冻结回归变量 -------------------*/
display as result "===== 2. 合并Cleaned中的GF、GFP和八项控制 ====="
import excel "$cleaned", sheet("Sheet1") firstrow clear
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
quietly count
assert r(N) == 3325

foreach v in CEI GF GFP $controls8 {
    confirm numeric variable `v'
    assert !missing(`v')
}

merge 1:1 Provname Cityname Year using `cei_dynamic'
assert _merge != 1
drop if _merge == 2
assert _merge == 3
drop _merge

* Cleaned中的CEI必须与完整源表逐值一致。
generate double __cei_diff = abs(CEI-CEI_source)
quietly summarize __cei_diff, meanonly
assert r(max) < 1e-12
drop __cei_diff CEI_source

egen long city_id = group(Provname Cityname), label
isid city_id Year
xtset city_id Year
generate double GFxGFP = GF*GFP
label variable GFxGFP "GF×GFP"

order Provname Cityname Year city_id CEI LCT_CEI_CAGR1 ///
    LCT_CEI_CAGR3 LCT_CEI_CAGR5 GF GFP GFxGFP
sort city_id Year
compress
save "$out/CEI_1_3_5年CAGR_分析面板.dta", replace

/*-------------------- 3. 回归与完整精度结果 ------------------------*/
display as result "===== 3. 运行GF主效应及GF×GFP调节效应 ====="

tempname resh
postfile `resh' int horizon str20 outcome str12 model str10 effect ///
    double b se t p ci_low ci_high N cities r2_within year_min year_max ///
    using "$out/CEI_1_3_5年CAGR_全部结果_完整精度.dta", replace

eststo clear
foreach h in 1 3 5 {
    local y "LCT_CEI_CAGR`h'"

    quietly xtreg `y' GF $controls8 i.Year, fe vce(cluster city_id)
    eststo cei`h'_main
    estadd local city_fe "Yes"
    estadd local year_fe "Yes"

    local b  = _b[GF]
    local se = _se[GF]
    local t  = `b'/`se'
    local p  = 2*ttail(e(df_r),abs(`t'))
    local cv = invttail(e(df_r),.025)
    quietly summarize Year if e(sample), meanonly
    post `resh' (`h') ("`y'") ("main") ("GF") ///
        (`b') (`se') (`t') (`p') (`b'-`cv'*`se') (`b'+`cv'*`se') ///
        (e(N)) (e(N_g)) (e(r2_w)) (r(min)) (r(max))

    quietly xtreg `y' GF GFP GFxGFP $controls8 i.Year, ///
        fe vce(cluster city_id)
    eststo cei`h'_mod
    estadd local city_fe "Yes"
    estadd local year_fe "Yes"

    foreach x in GF GFP GFxGFP {
        local b  = _b[`x']
        local se = _se[`x']
        local t  = `b'/`se'
        local p  = 2*ttail(e(df_r),abs(`t'))
        local cv = invttail(e(df_r),.025)
        quietly summarize Year if e(sample), meanonly
        post `resh' (`h') ("`y'") ("moderation") ("`x'") ///
            (`b') (`se') (`t') (`p') (`b'-`cv'*`se') (`b'+`cv'*`se') ///
            (e(N)) (e(N_g)) (e(r2_w)) (r(min)) (r(max))
    }
}
postclose `resh'

/*-------------------- 4. 样本核验和汇总 ----------------------------*/
use "$out/CEI_1_3_5年CAGR_全部结果_完整精度.dta", clear
sort horizon model effect

quietly count if horizon==1 & model=="main" & effect=="GF" & ///
    N==3044 & cities==282 & year_min==2012 & year_max==2022
assert r(N)==1
quietly count if horizon==3 & model=="main" & effect=="GF" & ///
    N==2481 & cities==282 & year_min==2012 & year_max==2020
assert r(N)==1
quietly count if horizon==5 & model=="main" & effect=="GF" & ///
    N==1917 & cities==282 & year_min==2012 & year_max==2018
assert r(N)==1

save "$out/CEI_1_3_5年CAGR_全部结果_完整精度.dta", replace

preserve
keep if model=="main" & effect=="GF"
keep horizon outcome b se p N cities r2_within year_min year_max
rename (b se p N cities r2_within year_min year_max) ///
       (GF_b GF_se GF_p GF_N GF_cities GF_r2 GF_year_min GF_year_max)
tempfile gfmain
save `gfmain', replace
restore

keep if model=="moderation" & effect=="GFxGFP"
keep horizon b se p N cities r2_within year_min year_max
rename (b se p N cities r2_within year_min year_max) ///
       (GFxGFP_b GFxGFP_se GFxGFP_p MOD_N MOD_cities MOD_r2 ///
        MOD_year_min MOD_year_max)
merge 1:1 horizon using `gfmain', assert(3) nogen
order horizon GF_b GF_se GF_p GFxGFP_b GFxGFP_se GFxGFP_p ///
    GF_N GF_cities GF_year_min GF_year_max
sort horizon
save "$out/CEI_1_3_5年CAGR_GF与交互项汇总_完整精度.dta", replace
export delimited using "$out/CEI_1_3_5年CAGR_GF与交互项汇总_完整精度.csv", replace

preserve
foreach v in GF_b GF_se GF_p GFxGFP_b GFxGFP_se GFxGFP_p GF_r2 MOD_r2 {
    tostring `v', generate(__`v') format(%12.4f) force
    drop `v'
    rename __`v' `v'
}
export delimited using "$out/CEI_1_3_5年CAGR_GF与交互项汇总_四位小数.csv", replace
restore

/*-------------------- 5. RTF输出 -----------------------------------*/
esttab cei1_main cei3_main cei5_main using ///
    "$out/CEI_1_3_5年CAGR_GF主效应.rtf", replace ///
    keep(GF) b(%9.4f) se(%9.4f) star(* .10 ** .05 *** .01) ///
    stats(N N_g r2_w city_fe year_fe, fmt(%9.0f %9.0f %9.4f %s %s) ///
        labels("观测值" "城市数" "R²(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("CEI-1年" "CEI-3年" "CEI-5年") ///
    title("CEI 1/3/5年复合年化增长率：GF主效应") ///
    addnotes("八项控制；城市与年份固定效应；城市聚类稳健标准误") ///
    compress nogaps

esttab cei1_mod cei3_mod cei5_mod using ///
    "$out/CEI_1_3_5年CAGR_GF_GFP调节效应.rtf", replace ///
    keep(GF GFP GFxGFP) b(%9.4f) se(%9.4f) ///
    star(* .10 ** .05 *** .01) ///
    stats(N N_g r2_w city_fe year_fe, fmt(%9.0f %9.0f %9.4f %s %s) ///
        labels("观测值" "城市数" "R²(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("CEI-1年" "CEI-3年" "CEI-5年") ///
    title("CEI 1/3/5年复合年化增长率：GF与GFP调节效应") ///
    addnotes("交互模型同时纳入GF、GFP和GF×GFP" ///
             "八项控制；城市与年份固定效应；城市聚类稳健标准误") ///
    compress nogaps

display as result "CEI_CAGR135_STATA_COMPLETED"
log close
