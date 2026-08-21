/*=============================================================================
  规范NDDF LCEE：cap1 / yfree 的1、3、5年复合年化增长率及主回归

  指标：LCT_h(t)=100*[(LCEE(t+h)/LCEE(t))^(1/h)-1]，h=1,3,5

  回归口径：
    (1) GF主效应：LCT_h = GF + Controls8 + CityFE + YearFE
    (2) 调节效应：LCT_h = GF + GFP + GF×GFP + Controls8 + CityFE + YearFE
  标准误均在城市层面聚类。

  注意：
    - 增长率先在规范NDDF的290城、2012—2023完整面板中计算；
    - 再按基期城市—年份合并Cleaned；不使用末端补值；
    - GF结果取独立主效应模型；GF×GFP结果取完整调节模型；
    - 使用原始尺度GF×GFP，以复现此前规范NDDF回归口径；中心化不改变交互项系数。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

global project   "/Users/feiyang/Desktop/实证研究"
global cleaned   "$project/整合完成数据_Cleaned.xlsx"
global nddf_csv  "/Users/feiyang/Desktop/数据低碳转型/LCEE_NDDF规范重测/结果/LCEE_NDDF规范重测_城市年.csv"
global out       "$project/规范NDDF_cap1_yfree_1_3_5年CAGR回归结果"
global controls8 "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

capture mkdir "$out"
capture log close _all
log using "$out/实证_规范NDDF_cap1_yfree_1_3_5年CAGR.log", replace text

display as result "===== 0. 输入验收 ====="
confirm file "$cleaned"
confirm file "$nddf_csv"
which xtreg
which esttab

/*-------------------- 1. 完整源面板生成动态指标 --------------------*/
display as result "===== 1. 在完整规范NDDF面板构造1/3/5年CAGR ====="
import delimited using "$nddf_csv", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble bindquote(strict) maxquotedrows(unlimited)

foreach v in Provname Cityname Year LCEE_UEI_cap1 LCEE_UEI_yfree {
    confirm variable `v'
}
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
quietly count
assert r(N) == 3480

egen long __source_city = group(Provname Cityname)
xtset __source_city Year
by __source_city: assert _N == 12
quietly egen byte __citytag = tag(__source_city)
quietly count if __citytag
assert r(N) == 290
drop __citytag

foreach v in LCEE_UEI_cap1 LCEE_UEI_yfree {
    confirm numeric variable `v'
    assert `v' > 0 & `v' < .
}

foreach variant in cap1 yfree {
    foreach h in 1 3 5 {
        generate double LCT_`variant'_CAGR`h' = ///
            100*((F`h'.LCEE_UEI_`variant'/LCEE_UEI_`variant')^(1/`h')-1) ///
            if LCEE_UEI_`variant' > 0 & F`h'.LCEE_UEI_`variant' > 0
        label variable LCT_`variant'_CAGR`h' ///
            "规范NDDF `variant'：`h'年复合年化LCEE增长率(%)"
        assert missing(LCT_`variant'_CAGR`h') if Year > 2023-`h'
    }
}

foreach variant in cap1 yfree {
    quietly count if !missing(LCT_`variant'_CAGR1)
    assert r(N) == 3190
    quietly count if !missing(LCT_`variant'_CAGR3)
    assert r(N) == 2610
    quietly count if !missing(LCT_`variant'_CAGR5)
    assert r(N) == 2030
}

drop __source_city
keep Provname Cityname Year LCEE_UEI_cap1 LCEE_UEI_yfree LCT_*
tempfile nddf_dynamic
save `nddf_dynamic', replace

/*-------------------- 2. 合并Cleaned冻结变量 -----------------------*/
display as result "===== 2. 合并Cleaned中的GF、GFP和八项控制 ====="
import excel "$cleaned", sheet("Sheet1") firstrow clear
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)
quietly count
assert r(N) == 3325

foreach v in GF GFP $controls8 {
    confirm numeric variable `v'
    assert !missing(`v')
}

merge 1:1 Provname Cityname Year using `nddf_dynamic'
assert _merge != 1
drop if _merge == 2
assert _merge == 3
drop _merge

egen long city_id = group(Provname Cityname), label
isid city_id Year
xtset city_id Year
generate double GFxGFP = GF*GFP
label variable GFxGFP "GF×GFP"

order Provname Cityname Year city_id LCEE_UEI_cap1 LCEE_UEI_yfree ///
    LCT_cap1_CAGR1 LCT_cap1_CAGR3 LCT_cap1_CAGR5 ///
    LCT_yfree_CAGR1 LCT_yfree_CAGR3 LCT_yfree_CAGR5 GF GFP GFxGFP
sort city_id Year
compress
save "$out/规范NDDF_cap1_yfree_1_3_5年CAGR_分析面板.dta", replace

/*-------------------- 3. 主回归和调节回归 --------------------------*/
display as result "===== 3. 运行六组GF主效应及GF×GFP调节效应 ====="

tempname resh
postfile `resh' str8 variant int horizon str24 outcome str12 model ///
    str10 effect double b se t p ci_low ci_high N cities r2_within ///
    year_min year_max using ///
    "$out/规范NDDF_1_3_5年CAGR_全部结果_完整精度.dta", replace

eststo clear

foreach variant in cap1 yfree {
    local short = cond("`variant'"=="cap1", "c", "y")
    foreach h in 1 3 5 {
        local y "LCT_`variant'_CAGR`h'"

        quietly xtreg `y' GF $controls8 i.Year, fe vce(cluster city_id)
        eststo `short'`h'_main
        estadd local city_fe "Yes"
        estadd local year_fe "Yes"

        local b  = _b[GF]
        local se = _se[GF]
        local t  = `b'/`se'
        local p  = 2*ttail(e(df_r),abs(`t'))
        local cv = invttail(e(df_r),.025)
        quietly summarize Year if e(sample), meanonly
        post `resh' ("`variant'") (`h') ("`y'") ("main") ("GF") ///
            (`b') (`se') (`t') (`p') (`b'-`cv'*`se') (`b'+`cv'*`se') ///
            (e(N)) (e(N_g)) (e(r2_w)) (r(min)) (r(max))

        quietly xtreg `y' GF GFP GFxGFP $controls8 i.Year, ///
            fe vce(cluster city_id)
        eststo `short'`h'_mod
        estadd local city_fe "Yes"
        estadd local year_fe "Yes"

        foreach x in GF GFP GFxGFP {
            local b  = _b[`x']
            local se = _se[`x']
            local t  = `b'/`se'
            local p  = 2*ttail(e(df_r),abs(`t'))
            local cv = invttail(e(df_r),.025)
            quietly summarize Year if e(sample), meanonly
            post `resh' ("`variant'") (`h') ("`y'") ("moderation") ///
                ("`x'") (`b') (`se') (`t') (`p') ///
                (`b'-`cv'*`se') (`b'+`cv'*`se') ///
                (e(N)) (e(N_g)) (e(r2_w)) (r(min)) (r(max))
        }
    }
}
postclose `resh'

/*-------------------- 4. 样本和结果完整性核验 ----------------------*/
use "$out/规范NDDF_1_3_5年CAGR_全部结果_完整精度.dta", clear
sort variant horizon model effect

foreach variant in cap1 yfree {
    quietly count if variant=="`variant'" & horizon==1 & model=="main" & ///
        effect=="GF" & N==3044 & cities==282 & year_min==2012 & year_max==2022
    assert r(N)==1
    quietly count if variant=="`variant'" & horizon==3 & model=="main" & ///
        effect=="GF" & N==2481 & cities==282 & year_min==2012 & year_max==2020
    assert r(N)==1
    quietly count if variant=="`variant'" & horizon==5 & model=="main" & ///
        effect=="GF" & N==1917 & cities==282 & year_min==2012 & year_max==2018
    assert r(N)==1
}

* 不再把某一历史GF版本下的系数写成阻断式断言。
* Cleaned中的GF口径或平移因子改变时，系数可以合理变化；程序只核验
* 预设模型均已生成、估计值完整、标准误为正且p值位于[0,1]。
quietly count
assert r(N) == 24
assert !missing(b, se, t, p, ci_low, ci_high, N, cities, r2_within)
assert se > 0
assert inrange(p, 0, 1)

foreach variant in cap1 yfree {
    quietly summarize b if variant=="`variant'" & horizon==3 & ///
        model=="main" & effect=="GF", meanonly
    display as result "CURRENT_`variant'_CAGR3_GF_B = " %12.8f r(mean)
    quietly summarize p if variant=="`variant'" & horizon==3 & ///
        model=="main" & effect=="GF", meanonly
    display as result "CURRENT_`variant'_CAGR3_GF_P = " %12.8f r(mean)
    quietly summarize b if variant=="`variant'" & horizon==3 & ///
        model=="moderation" & effect=="GFxGFP", meanonly
    display as result "CURRENT_`variant'_CAGR3_GFxGFP_B = " %12.8f r(mean)
    quietly summarize p if variant=="`variant'" & horizon==3 & ///
        model=="moderation" & effect=="GFxGFP", meanonly
    display as result "CURRENT_`variant'_CAGR3_GFxGFP_P = " %12.8f r(mean)
}

save "$out/规范NDDF_1_3_5年CAGR_全部结果_完整精度.dta", replace

/*-------------------- 5. 生成用户所需汇总表 ------------------------*/
preserve
keep if model=="main" & effect=="GF"
keep variant horizon outcome b se p N cities r2_within year_min year_max
rename (b se p N cities r2_within year_min year_max) ///
       (GF_b GF_se GF_p GF_N GF_cities GF_r2 GF_year_min GF_year_max)
tempfile gfmain
save `gfmain', replace
restore

keep if model=="moderation" & effect=="GFxGFP"
keep variant horizon b se p N cities r2_within year_min year_max
rename (b se p N cities r2_within year_min year_max) ///
       (GFxGFP_b GFxGFP_se GFxGFP_p MOD_N MOD_cities MOD_r2 MOD_year_min MOD_year_max)
merge 1:1 variant horizon using `gfmain', assert(3) nogen
order variant horizon GF_b GF_se GF_p GFxGFP_b GFxGFP_se GFxGFP_p ///
    GF_N GF_cities GF_year_min GF_year_max
sort variant horizon
save "$out/规范NDDF_1_3_5年CAGR_GF与交互项汇总_完整精度.dta", replace
export delimited using ///
    "$out/规范NDDF_1_3_5年CAGR_GF与交互项汇总_完整精度.csv", replace

preserve
foreach v in GF_b GF_se GF_p GFxGFP_b GFxGFP_se GFxGFP_p GF_r2 MOD_r2 {
    tostring `v', generate(__`v') format(%12.4f) force
    drop `v'
    rename __`v' `v'
}
export delimited using ///
    "$out/规范NDDF_1_3_5年CAGR_GF与交互项汇总_四位小数.csv", replace
restore

/*-------------------- 6. RTF表格 -----------------------------------*/
esttab c1_main c3_main c5_main y1_main y3_main y5_main using ///
    "$out/规范NDDF_1_3_5年CAGR_GF主效应.rtf", replace ///
    keep(GF) b(%9.4f) se(%9.4f) star(* .10 ** .05 *** .01) ///
    stats(N N_g r2_w city_fe year_fe, fmt(%9.0f %9.0f %9.4f %s %s) ///
        labels("观测值" "城市数" "R²(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("cap1-1年" "cap1-3年" "cap1-5年" ///
            "yfree-1年" "yfree-3年" "yfree-5年") ///
    title("规范NDDF LCEE 1/3/5年复合年化增长率：GF主效应") ///
    addnotes("八项控制；城市与年份固定效应；城市聚类稳健标准误") ///
    compress nogaps

esttab c1_mod c3_mod c5_mod y1_mod y3_mod y5_mod using ///
    "$out/规范NDDF_1_3_5年CAGR_GF_GFP调节效应.rtf", replace ///
    keep(GF GFP GFxGFP) b(%9.4f) se(%9.4f) ///
    star(* .10 ** .05 *** .01) ///
    stats(N N_g r2_w city_fe year_fe, fmt(%9.0f %9.0f %9.4f %s %s) ///
        labels("观测值" "城市数" "R²(within)" "城市固定效应" "年份固定效应")) ///
    mtitles("cap1-1年" "cap1-3年" "cap1-5年" ///
            "yfree-1年" "yfree-3年" "yfree-5年") ///
    title("规范NDDF LCEE 1/3/5年复合年化增长率：GF与GFP调节效应") ///
    addnotes("交互模型同时纳入GF、GFP和GF×GFP" ///
             "八项控制；城市与年份固定效应；城市聚类稳健标准误") ///
    compress nogaps

display as result "NORM_NDDF_CAGR135_STATA_COMPLETED"
log close
