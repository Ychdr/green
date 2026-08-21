/*=============================================================================
  实际碳生产率1/3/5年年化转型速度与GF/GFP

  指标定义（记录在基期t）：
      CP_it      = RGDP_it / CO2_it
      LCT_CPh_it = 100/h * [ln(CP_i,t+h) - ln(CP_it)], h=1,3,5

  RGDP直接取“地级市实际GDP数据.xlsx”的实际GDP字段。该字段以2012年
  名义GDP为基期，并按各年GDP指数链式推算；本程序逐条核验链式恒等式。
  同时生成CAGR：100*[(CP_i,t+h/CP_it)^(1/h)-1]，仅作公式审计。

  回归：完整八项控制、城市固定效应、年份固定效应、城市聚类标准误。
  1/3/5年使用各自可用样本，并补充三者共同样本；5年另用2012、2017
  两个互不重叠的基期窗口。GF主效应与GF×GFP交互项分别对三个预设
  窗口进行BH校正；不按符号或显著性筛选口径。

  本程序完整构造与估计两次，并用cf核验源面板、分析面板、模型结果、
  边际效应逐值一致。所有可读表保留四位小数，完整精度另存DTA。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

global project  "/Users/feiyang/Desktop/实证研究"
global cleaned  "$project/整合完成数据_Cleaned.xlsx"
global rgdpfile "/Users/feiyang/Desktop/数据低碳转型/地级市实际GDP数据.xlsx"
global co2file  "/Users/feiyang/Desktop/数据低碳转型/各地级市CO2总排放量.xlsx"
global oldmulti "$project/LCT多口径重构与回归结果/多口径LCT_完整282城面板.csv"
global out      "$project/实际碳生产率1_3_5年年化转型速度_实证结果"

global controls8 "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

capture mkdir "$out"
capture log close _all
log using "$out/实证_实际碳生产率1_3_5年年化转型速度_GF_GFP.log", ///
    replace text name(mainlog)

display as result "===== 0. 输入文件与Stata环境 ====="
confirm file "$cleaned"
confirm file "$rgdpfile"
confirm file "$co2file"
confirm file "$oldmulti"
which xtreg
which esttab

/*-------------------- 1. 完整构造程序 -------------------------------*/
capture program drop build_cp_panel
program define build_cp_panel
    args runid

    tempfile rgdp

    display as result "===== 构造运行`runid'：实际GDP源表 ====="
    import excel "$rgdpfile", sheet("Sheet1") firstrow clear
    keep if inrange(Year, 2012, 2023)
    isid Provname Cityname Year
    quietly count
    assert r(N) == 3552
    egen long __rgdp_city = group(Provname Cityname)
    bysort __rgdp_city: assert _N == 12
    quietly egen byte __rgdp_tag = tag(__rgdp_city)
    quietly count if __rgdp_tag
    assert r(N) == 296
    drop __rgdp_tag

    confirm numeric variable 实际GDP
    confirm numeric variable 名义GDP
    confirm numeric variable GDP指数
    assert !missing(实际GDP, GDP指数)
    assert 实际GDP > 0 & GDP指数 > 0
    assert 名义GDP > 0 if !missing(名义GDP)
    * 2023年有32条名义GDP缺失，但固定价实际GDP和GDP指数均完整；
    * 名义GDP只用于核验2012基期，不参与CP或增长率计算。
    assert !missing(名义GDP) if Year==2012

    xtset __rgdp_city Year
    generate double RGDP_base_relerr = ///
        abs(实际GDP-名义GDP)/max(abs(实际GDP),1e-15) if Year==2012
    quietly summarize RGDP_base_relerr, meanonly
    assert r(max) < 1e-12

    generate double RGDP_chain_relerr = ///
        abs(实际GDP-L.实际GDP*GDP指数/100)/max(abs(实际GDP),1e-15) ///
        if Year>2012
    quietly summarize RGDP_chain_relerr, meanonly
    scalar RGDP_CHAIN_MAX_RELERR = r(max)
    * 源表只保留约6位小数，故容许由显示精度导致的2e-6相对误差。
    assert RGDP_CHAIN_MAX_RELERR < 2e-6

    rename 实际GDP RGDP
    rename GDP指数 GDP_index
    keep Provname Cityname Year RGDP GDP_index ///
        RGDP_base_relerr RGDP_chain_relerr
    save `rgdp', replace

    display as result "===== 构造运行`runid'：CO2源表与碳生产率 ====="
    import excel "$co2file", sheet("Sheet1") firstrow clear
    keep if inrange(Year, 2012, 2023)
    isid Provname Cityname Year
    quietly count
    assert r(N) == 3552
    egen long __co2_city = group(Provname Cityname)
    bysort __co2_city: assert _N == 12
    quietly egen byte __co2_tag = tag(__co2_city)
    quietly count if __co2_tag
    assert r(N) == 296
    drop __co2_tag
    confirm numeric variable CO2排放量_吨
    assert !missing(CO2排放量_吨)
    assert CO2排放量_吨 > 0
    rename CO2排放量_吨 CO2
    keep Provname Cityname Year CO2

    merge 1:1 Provname Cityname Year using `rgdp'
    assert _merge == 3
    drop _merge

    egen long source_city_id = group(Provname Cityname), label
    isid source_city_id Year
    xtset source_city_id Year

    generate double CP = RGDP/CO2
    assert CP > 0 & !missing(CP)
    generate double CP_identity_relerr = ///
        abs(CP-RGDP/CO2)/max(abs(CP),1e-15)
    quietly summarize CP_identity_relerr, meanonly
    scalar CP_IDENTITY_MAX_RELERR = r(max)
    assert CP_IDENTITY_MAX_RELERR < 1e-12

    foreach h in 1 3 5 {
        generate double LCT_CP`h' = ///
            (100/`h')*(ln(F`h'.CP)-ln(CP)) ///
            if CP>0 & F`h'.CP>0
        label variable LCT_CP`h' ///
            "`h'年年化实际碳生产率对数增长(%)"

        generate double LCT_CP`h'_CAGR = ///
            100*((F`h'.CP/CP)^(1/`h')-1) ///
            if CP>0 & F`h'.CP>0
        label variable LCT_CP`h'_CAGR ///
            "`h'年实际碳生产率复合年化增长(%)"

        assert missing(LCT_CP`h') if Year>2023-`h'
        assert !missing(LCT_CP`h') if Year<=2023-`h'
        quietly count if !missing(LCT_CP`h')
        assert r(N) == 296*(12-`h')

        generate double __log_cagr_err`h' = ///
            abs(LCT_CP`h'_CAGR - 100*(exp(LCT_CP`h'/100)-1)) ///
            if !missing(LCT_CP`h')
        quietly summarize __log_cagr_err`h', meanonly
        assert r(max) < 1e-10
        drop __log_cagr_err`h'
    }

    sort Provname Cityname Year
    compress
    save "$out/__run`runid'_实际碳生产率源面板.dta", replace

    display as result "===== 构造运行`runid'：合并Cleaned ====="
    import excel "$cleaned", sheet("Sheet1") firstrow clear
    isid Provname Cityname Year
    assert inrange(Year, 2012, 2023)
    quietly count
    assert r(N) == 3325
    quietly egen byte __clean_tag = tag(Provname Cityname)
    quietly count if __clean_tag
    assert r(N) == 282
    drop __clean_tag

    foreach v in GF GFP $controls8 {
        confirm numeric variable `v'
        assert !missing(`v')
    }

    merge 1:1 Provname Cityname Year using ///
        "$out/__run`runid'_实际碳生产率源面板.dta"
    assert _merge != 1
    drop if _merge == 2
    assert _merge == 3
    drop _merge

    egen long city_id = group(Provname Cityname), label
    isid city_id Year
    xtset city_id Year
    generate double GFxGFP = GF*GFP
    label variable GFxGFP "GF×GFP"

    foreach h in 1 3 5 {
        egen byte __miss`h' = ///
            rowmiss(LCT_CP`h' GF GFP $controls8)
        generate byte sample`h' = (__miss`h'==0)
        drop __miss`h'
    }
    quietly count if sample1
    assert r(N) == 3044
    quietly count if sample3
    assert r(N) == 2481
    quietly count if sample5
    assert r(N) == 1917
    generate byte sample_common123 = sample1 & sample3 & sample5

    * 5年非重叠窗口：2012→2017、2017→2022；仅保留两期均存在的城市。
    generate byte __eligible5non = sample5 & inlist(Year,2012,2017)
    bysort city_id: egen byte __n5non = total(__eligible5non)
    generate byte sample5_nonoverlap = __eligible5non & (__n5non==2)
    drop __eligible5non __n5non

    order Provname Cityname Year city_id RGDP CO2 CP ///
        LCT_CP1 LCT_CP3 LCT_CP5 ///
        LCT_CP1_CAGR LCT_CP3_CAGR LCT_CP5_CAGR ///
        GF GFP GFxGFP sample1 sample3 sample5 ///
        sample_common123 sample5_nonoverlap
    sort city_id Year
    compress
    save "$out/__run`runid'_分析面板.dta", replace
end

/*-------------------- 2. 完整估计程序 -------------------------------*/
capture program drop fit_cp_suite
program define fit_cp_suite
    args runid

    use "$out/__run`runid'_分析面板.dta", clear
    xtset city_id Year

    tempname resh margh
    postfile `resh' str4 run str16 sample int horizon ///
        str12 model str12 effect str3 city_fe str3 year_fe ///
        double b se t p ci_low ci_high N cities r2_within ///
        year_min year_max using "$out/__run`runid'_全部模型.dta", replace

    postfile `margh' str4 run str16 sample int horizon ///
        str4 support double GFP_value marginal_b se p ci_low ci_high ///
        N cities r2_within using "$out/__run`runid'_边际效应.dta", replace

    foreach h in 1 3 5 {
        local y LCT_CP`h'

        foreach s in own common123 {
            if "`s'" == "own" local cond sample`h'==1
            if "`s'" == "common123" local cond sample_common123==1

            quietly xtreg `y' GF $controls8 i.Year if `cond', ///
                fe vce(cluster city_id)
            local b  = _b[GF]
            local se = _se[GF]
            local t  = `b'/`se'
            local p  = 2*ttail(e(df_r),abs(`t'))
            local cv = invttail(e(df_r),0.025)
            quietly summarize Year if e(sample), meanonly
            post `resh' ("run`runid'") ("`s'") (`h') ///
                ("main") ("GF") ("Yes") ("Yes") ///
                (`b') (`se') (`t') (`p') ///
                (`b'-`cv'*`se') (`b'+`cv'*`se') ///
                (e(N)) (e(N_g)) (e(r2_w)) (r(min)) (r(max))

            if "`runid'" == "1" {
                estadd local city_fe "Yes"
                estadd local year_fe "Yes"
                estimates store cp`h'_main_`s'
            }

            quietly xtreg `y' GF GFP GFxGFP $controls8 i.Year ///
                if `cond', fe vce(cluster city_id)
            local modN = e(N)
            local modcities = e(N_g)
            local modr2 = e(r2_w)
            foreach x in GF GFP GFxGFP {
                local b  = _b[`x']
                local se = _se[`x']
                local t  = `b'/`se'
                local p  = 2*ttail(e(df_r),abs(`t'))
                local cv = invttail(e(df_r),0.025)
                quietly summarize Year if e(sample), meanonly
                post `resh' ("run`runid'") ("`s'") (`h') ///
                    ("moderation") ("`x'") ("Yes") ("Yes") ///
                    (`b') (`se') (`t') (`p') ///
                    (`b'-`cv'*`se') (`b'+`cv'*`se') ///
                    (e(N)) (e(N_g)) (e(r2_w)) (r(min)) (r(max))
            }

            if "`runid'" == "1" {
                estadd local city_fe "Yes"
                estadd local year_fe "Yes"
                estimates store cp`h'_mod_`s'
            }

            quietly summarize GFP if e(sample), detail
            local zP0  = 0
            local zP75 = r(p75)
            local zP90 = r(p90)
            local zP95 = r(p95)
            foreach q in P0 P75 P90 P95 {
                local z = `z`q''
                quietly lincom GF + `z'*GFxGFP
                post `margh' ("run`runid'") ("`s'") (`h') ("`q'") ///
                    (`z') (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) ///
                    (`modN') (`modcities') (`modr2')
            }
        }
    }

    * 5年非重叠窗口单列，避免滚动区间重叠造成表面精度偏高。
    quietly xtreg LCT_CP5 GF $controls8 i.Year ///
        if sample5_nonoverlap==1, fe vce(cluster city_id)
    local b  = _b[GF]
    local se = _se[GF]
    local t  = `b'/`se'
    local p  = 2*ttail(e(df_r),abs(`t'))
    local cv = invttail(e(df_r),0.025)
    quietly summarize Year if e(sample), meanonly
    post `resh' ("run`runid'") ("nonoverlap5") (5) ///
        ("main") ("GF") ("Yes") ("Yes") ///
        (`b') (`se') (`t') (`p') ///
        (`b'-`cv'*`se') (`b'+`cv'*`se') ///
        (e(N)) (e(N_g)) (e(r2_w)) (r(min)) (r(max))
    if "`runid'" == "1" {
        estadd local city_fe "Yes"
        estadd local year_fe "Yes"
        estimates store cp5_main_nonoverlap
    }

    quietly xtreg LCT_CP5 GF GFP GFxGFP $controls8 i.Year ///
        if sample5_nonoverlap==1, fe vce(cluster city_id)
    local modN = e(N)
    local modcities = e(N_g)
    local modr2 = e(r2_w)
    foreach x in GF GFP GFxGFP {
        local b  = _b[`x']
        local se = _se[`x']
        local t  = `b'/`se'
        local p  = 2*ttail(e(df_r),abs(`t'))
        local cv = invttail(e(df_r),0.025)
        quietly summarize Year if e(sample), meanonly
        post `resh' ("run`runid'") ("nonoverlap5") (5) ///
            ("moderation") ("`x'") ("Yes") ("Yes") ///
            (`b') (`se') (`t') (`p') ///
            (`b'-`cv'*`se') (`b'+`cv'*`se') ///
            (e(N)) (e(N_g)) (e(r2_w)) (r(min)) (r(max))
    }
    if "`runid'" == "1" {
        estadd local city_fe "Yes"
        estadd local year_fe "Yes"
        estimates store cp5_mod_nonoverlap
    }

    quietly summarize GFP if e(sample), detail
    local zP0  = 0
    local zP75 = r(p75)
    local zP90 = r(p90)
    local zP95 = r(p95)
    foreach q in P0 P75 P90 P95 {
        local z = `z`q''
        quietly lincom GF + `z'*GFxGFP
        post `margh' ("run`runid'") ("nonoverlap5") (5) ("`q'") ///
            (`z') (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) ///
            (`modN') (`modcities') (`modr2')
    }

    postclose `resh'
    postclose `margh'

    use "$out/__run`runid'_全部模型.dta", clear
    sort sample horizon model effect
    save "$out/__run`runid'_全部模型.dta", replace
    use "$out/__run`runid'_边际效应.dta", clear
    sort sample horizon support
    save "$out/__run`runid'_边际效应.dta", replace
end

/*-------------------- 3. 两次完整重跑与cf核验 -----------------------*/
estimates clear
build_cp_panel 1
fit_cp_suite 1
build_cp_panel 2
fit_cp_suite 2

capture log close verifylog
log using "$out/重复运行一致性核验.log", replace text name(verifylog)
display as result "===== 源面板cf ====="
use "$out/__run1_实际碳生产率源面板.dta", clear
sort Provname Cityname Year
cf _all using "$out/__run2_实际碳生产率源面板.dta", all
display as result "SOURCE_PANEL_CF_PASSED"

display as result "===== 分析面板cf ====="
use "$out/__run1_分析面板.dta", clear
sort Provname Cityname Year
cf _all using "$out/__run2_分析面板.dta", all
display as result "ANALYSIS_PANEL_CF_PASSED"

display as result "===== 模型结果cf ====="
use "$out/__run1_全部模型.dta", clear
ds run, not
local model_cfvars `r(varlist)'
cf `model_cfvars' using "$out/__run2_全部模型.dta", all
display as result "MODEL_RESULTS_CF_PASSED"

display as result "===== 边际效应cf ====="
use "$out/__run1_边际效应.dta", clear
ds run, not
local margin_cfvars `r(varlist)'
cf `margin_cfvars' using "$out/__run2_边际效应.dta", all
display as result "MARGINAL_EFFECTS_CF_PASSED"
display as result "DOUBLE_RUN_CF_ALL_PASSED"
log close verifylog

/*-------------------- 4. 冻结最终分析数据与完整精度结果 -------------*/
use "$out/__run1_实际碳生产率源面板.dta", clear
save "$out/实际碳生产率1_3_5年年化转型速度_源面板.dta", replace

use "$out/__run1_分析面板.dta", clear
save "$out/实际碳生产率1_3_5年年化转型速度_分析面板.dta", replace
export delimited using ///
    "$out/实际碳生产率1_3_5年年化转型速度_分析面板.csv", replace

use "$out/__run1_全部模型.dta", clear
drop run
save "$out/实际碳生产率1_3_5年年化转型速度_全部模型_完整精度.dta", replace

/*-------------------- 5. 三个预设窗口的BH校正 -----------------------*/
preserve
keep if sample=="own" & ///
    ((model=="main" & effect=="GF") | ///
     (model=="moderation" & effect=="GFxGFP"))
generate str16 family = cond(model=="main", "GF_main", "GFxGFP_mod")
bysort family (p): generate int rank = _n
by family: generate int tests = _N
generate double q_raw = p*tests/rank
gsort family -rank
by family: generate double q_bh = q_raw
by family: replace q_bh = min(q_bh,q_bh[_n-1]) if _n>1
replace q_bh = min(q_bh,1)
sort family horizon
keep family horizon b p rank tests q_bh
save "$out/实际碳生产率1_3_5年_BH校正_完整精度.dta", replace
foreach v in b p q_bh {
    tostring `v', replace force format(%12.4f)
}
export delimited using ///
    "$out/实际碳生产率1_3_5年_BH校正_四位小数.csv", replace
restore

/*-------------------- 6. 四位小数CSV -------------------------------*/
preserve
foreach v in b se t p ci_low ci_high r2_within {
    tostring `v', replace force format(%12.4f)
}
export delimited using ///
    "$out/实际碳生产率1_3_5年年化转型速度_全部模型_四位小数.csv", replace
restore

use "$out/__run1_边际效应.dta", clear
drop run
save "$out/实际碳生产率1_3_5年年化转型速度_边际效应_完整精度.dta", replace
preserve
foreach v in GFP_value marginal_b se p ci_low ci_high r2_within {
    tostring `v', replace force format(%12.4f)
}
export delimited using ///
    "$out/实际碳生产率1_3_5年年化转型速度_边际效应_四位小数.csv", replace
restore

/*-------------------- 7. RTF回归表 ---------------------------------*/
esttab cp1_main_own cp3_main_own cp5_main_own using ///
    "$out/实际碳生产率1_3_5年年化转型速度_GF主效应.rtf", replace ///
    keep(GF) b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N N_g r2_w city_fe year_fe, ///
        fmt(%9.0f %9.0f %9.4f %s %s) ///
        labels("观测值" "城市数" "R-squared(within)" ///
               "城市固定效应" "年份固定效应")) ///
    mtitles("1年" "3年" "5年") ///
    title("GF与实际碳生产率年化转型速度：主效应") ///
    addnotes("LCT=100/h×[ln(CP(t+h))-ln(CP(t))]，记录在基期t" ///
             "各列使用自身可用样本；完整八项控制" ///
             "括号内为城市层面聚类稳健标准误") compress nogaps

esttab cp1_mod_own cp3_mod_own cp5_mod_own using ///
    "$out/实际碳生产率1_3_5年年化转型速度_GF_GFP调节效应.rtf", replace ///
    keep(GF GFP GFxGFP) b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N N_g r2_w city_fe year_fe, ///
        fmt(%9.0f %9.0f %9.4f %s %s) ///
        labels("观测值" "城市数" "R-squared(within)" ///
               "城市固定效应" "年份固定效应")) ///
    mtitles("1年" "3年" "5年") ///
    title("GF、GFP与实际碳生产率年化转型速度：调节效应") ///
    addnotes("交互模型同时纳入GF、GFP及GF×GFP；各列自身样本" ///
             "完整八项控制；括号内为城市聚类稳健标准误" ///
             "交互项须结合支持区间内GF边际效应解释") compress nogaps

esttab cp1_main_common123 cp3_main_common123 cp5_main_common123 ///
       cp1_mod_common123 cp3_mod_common123 cp5_mod_common123 using ///
    "$out/实际碳生产率1_3_5年年化转型速度_共同样本对照.rtf", replace ///
    keep(GF GFP GFxGFP) b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N N_g r2_w city_fe year_fe, ///
        fmt(%9.0f %9.0f %9.4f %s %s) ///
        labels("观测值" "城市数" "R-squared(within)" ///
               "城市固定效应" "年份固定效应")) ///
    mtitles("1年主" "3年主" "5年主" "1年调节" "3年调节" "5年调节") ///
    title("实际碳生产率年化转型速度：1/3/5年共同样本") ///
    addnotes("共同样本要求三个LCT及GF、GFP、八项控制同时非缺失" ///
             "括号内为城市层面聚类稳健标准误") compress nogaps

esttab cp5_main_nonoverlap cp5_mod_nonoverlap using ///
    "$out/实际碳生产率5年年化转型速度_非重叠窗口.rtf", replace ///
    keep(GF GFP GFxGFP) b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N N_g r2_w city_fe year_fe, ///
        fmt(%9.0f %9.0f %9.4f %s %s) ///
        labels("观测值" "城市数" "R-squared(within)" ///
               "城市固定效应" "年份固定效应")) ///
    mtitles("主效应" "调节效应") ///
    title("5年年化转型速度：非重叠窗口") ///
    addnotes("仅使用2012→2017与2017→2022两个非重叠窗口" ///
             "仅保留两个基期均存在的城市；完整八项控制" ///
             "括号内为城市聚类稳健标准误") compress nogaps

/*-------------------- 8. 指标与数据质量报告 ------------------------*/
use "$out/实际碳生产率1_3_5年年化转型速度_源面板.dta", clear
quietly summarize RGDP_chain_relerr, meanonly
scalar QC_CHAIN_ERR = r(max)
quietly summarize CP_identity_relerr, meanonly
scalar QC_CP_ERR = r(max)

tempname qch
postfile `qch' int horizon double source_N source_cities merged_N ///
    merged_cities mean sd min p50 max positive_share ///
    log_cagr_max_error using "$out/指标审计_完整精度.dta", replace

foreach h in 1 3 5 {
    quietly count if !missing(LCT_CP`h')
    local sourceN = r(N)
    quietly egen byte __tagh = tag(source_city_id) if !missing(LCT_CP`h')
    quietly count if __tagh
    local sourceC = r(N)
    drop __tagh
    generate double __errh = ///
        abs(LCT_CP`h'_CAGR-100*(exp(LCT_CP`h'/100)-1)) ///
        if !missing(LCT_CP`h')
    quietly summarize __errh, meanonly
    local ferr = r(max)
    drop __errh

    preserve
    use "$out/实际碳生产率1_3_5年年化转型速度_分析面板.dta", clear
    quietly count if !missing(LCT_CP`h')
    local mergedN = r(N)
    quietly egen byte __tagm = tag(city_id) if !missing(LCT_CP`h')
    quietly count if __tagm
    local mergedC = r(N)
    quietly summarize LCT_CP`h', detail
    local mean = r(mean)
    local sd = r(sd)
    local min = r(min)
    local p50 = r(p50)
    local max = r(max)
    quietly count if LCT_CP`h'>0 & !missing(LCT_CP`h')
    local pshare = r(N)/`mergedN'
    restore

    post `qch' (`h') (`sourceN') (`sourceC') (`mergedN') (`mergedC') ///
        (`mean') (`sd') (`min') (`p50') (`max') (`pshare') (`ferr')
}
postclose `qch'

use "$out/指标审计_完整精度.dta", clear
sort horizon
save "$out/指标审计_完整精度.dta", replace
preserve
foreach v in mean sd min p50 max positive_share log_cagr_max_error {
    tostring `v', replace force format(%12.4f)
}
export delimited using "$out/指标审计_四位小数.csv", replace
restore

/* 与此前多口径文件的“旧GDP版”关系：此前GDP_real_old=本轮RGDP×10000，
   CP_oldGDP=本轮CP×10000；常数尺度不影响增长率。此前的年均因子
   LCT_progressh_oldGDP满足：本轮LCT_CPh=100*ln(该因子)。 */
import delimited using "$oldmulti", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble bindquote(strict) maxquotedrows(unlimited)
keep Provname Cityname Year GDP_real_old CP_oldGDP ///
    LCT_progress1_oldGDP LCT_progress3_oldGDP LCT_progress5_oldGDP
isid Provname Cityname Year
merge 1:1 Provname Cityname Year using ///
    "$out/实际碳生产率1_3_5年年化转型速度_源面板.dta", ///
    keepusing(RGDP CP LCT_CP1 LCT_CP3 LCT_CP5)
assert _merge != 1
keep if _merge==3
drop _merge
generate double __gdp_scale_err = ///
    abs(GDP_real_old-RGDP*10000)/max(abs(GDP_real_old),1e-15)
generate double __cp_scale_err = ///
    abs(CP_oldGDP-CP*10000)/max(abs(CP_oldGDP),1e-15)
quietly summarize __gdp_scale_err, meanonly
scalar OLDGDP_SCALE_MAXERR = r(max)
quietly summarize __cp_scale_err, meanonly
scalar OLDCP_SCALE_MAXERR = r(max)
assert OLDGDP_SCALE_MAXERR < 1e-12
assert OLDCP_SCALE_MAXERR < 1e-12

tempname oldh
postfile `oldh' int horizon double N max_loggrowth_error ///
    using "$out/旧GDP版命名关系核验_完整精度.dta", replace
foreach h in 1 3 5 {
    generate double __olderr`h' = ///
        abs(LCT_CP`h'-100*ln(LCT_progress`h'_oldGDP)) ///
        if !missing(LCT_CP`h',LCT_progress`h'_oldGDP)
    quietly summarize __olderr`h', meanonly
    assert r(max) < 1e-10
    post `oldh' (`h') (r(N)) (r(max))
    drop __olderr`h'
}
postclose `oldh'
use "$out/旧GDP版命名关系核验_完整精度.dta", clear
save "$out/旧GDP版命名关系核验_完整精度.dta", replace
preserve
tostring max_loggrowth_error, replace force format(%12.4f)
export delimited using "$out/旧GDP版命名关系核验_四位小数.csv", replace
restore

file open qctxt using "$out/数据质量报告.txt", write replace text
file write qctxt "实际碳生产率1/3/5年年化转型速度：数据质量报告" _n
file write qctxt "生成日期：`c(current_date)' `c(current_time)'" _n
file write qctxt "实际GDP源表：$rgdpfile" _n
file write qctxt "CO2源表：$co2file" _n
file write qctxt "Cleaned：$cleaned" _n
file write qctxt "源表范围：296城×2012—2023年=3552条，键唯一。" _n
file write qctxt "实际GDP口径：2012年为名义GDP基期，后续按GDP指数链式推算。" _n
file write qctxt "2023年名义GDP有32条缺失，但实际GDP与GDP指数完整；名义GDP不参与LCT计算。" _n
file write qctxt "GDP链式恒等式最大相对误差：" ///
    %12.4e (QC_CHAIN_ERR) _n
file write qctxt "CP=RGDP/CO2最大相对误差：" ///
    %12.4e (QC_CP_ERR) _n
file write qctxt "所有RGDP、CO2、CP均为正；1/3/5年指标严格在完整源面板先计算。" _n
file write qctxt "Cleaned为3325条、282城，所有键均能匹配源面板。" _n
file write qctxt "Cleaned有效LCT观测：1年3044、3年2481、5年1917。" _n
file write qctxt "旧GDP版关系：GDP_real_old=RGDP×10000；CP_oldGDP=CP×10000；" _n
file write qctxt "本轮LCT_CPh=100×ln(LCT_progressh_oldGDP)，最大误差低于1e-10。" _n
file write qctxt "回归均含八项控制、城市FE、年份FE，并按城市聚类。" _n
file write qctxt "1/3/5窗口预先设定；GF与交互项BH校正分家族执行。" _n
file write qctxt "两次完整构造及估计均通过cf逐值核验。" _n
file close qctxt

display as result _n "===== 最终验收摘要 ====="
display as result "实际GDP链式最大相对误差 = " %12.4e QC_CHAIN_ERR
display as result "CP恒等式最大相对误差 = " %12.4e QC_CP_ERR
display as result "DOUBLE_RUN_CF_ALL_PASSED"
display as result "CP_1_3_5_STATA_RUN_COMPLETED"
display as result "输出目录：$out"

log close mainlog
