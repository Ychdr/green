/*=============================================================================
  规范NDDF LCEE：试验区承载城市代理的独立实证

  输入：
    1. 规范NDDF完整源面板（290城×2012—2023）；
    2. 整合完成数据_Cleaned.xlsx（冻结四指标GF、GFP、原八项控制）。

  结果：
    - cap1、yfree两版静态LCEE；
    - 两版原始LCEE的未来三年复合年化增长率：
      100*{[LCEE(t+3)/LCEE(t)]^(1/3)-1}。

  名单边界：10城只能称“国家级绿色金融改革创新试验区承载城市的
  城市级代理”，不是官方统一公布的“绿色金融重点城市”名单。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

global project  "/Users/feiyang/Desktop/实证研究"
global cleaned  "$project/整合完成数据_Cleaned.xlsx"
global nddf_csv "/Users/feiyang/Desktop/数据低碳转型/LCEE_NDDF规范重测/结果/LCEE_NDDF规范重测_城市年.csv"
global out      "$project/规范NDDF_LCEE_重点城市代理结果"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"
global outcomes "LCEE_UEI_cap1 LCEE_UEI_yfree LCT_UEI_cap1_CAGR3 LCT_UEI_yfree_CAGR3"

capture mkdir "$out"
capture log close _all
log using "$out/实证_规范NDDF_LCEE_重点城市代理.log", replace text

confirm file "$cleaned"
confirm file "$nddf_csv"
which xtreg
capture which boottest
global has_boottest = (_rc == 0)
assert $has_boottest == 1

/*---------------- 1. 完整源面板先构造三年CAGR ----------------------*/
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
egen byte __source_tag = tag(__source_city)
quietly count if __source_tag
assert r(N) == 290
drop __source_tag

foreach v in LCEE_UEI_cap1 LCEE_UEI_yfree {
    confirm numeric variable `v'
    assert `v' > 0 & `v' < .
}

generate double LCT_UEI_cap1_CAGR3 = ///
    100*((F3.LCEE_UEI_cap1/LCEE_UEI_cap1)^(1/3)-1) ///
    if LCEE_UEI_cap1 > 0 & F3.LCEE_UEI_cap1 > 0
generate double LCT_UEI_yfree_CAGR3 = ///
    100*((F3.LCEE_UEI_yfree/LCEE_UEI_yfree)^(1/3)-1) ///
    if LCEE_UEI_yfree > 0 & F3.LCEE_UEI_yfree > 0

foreach y in LCT_UEI_cap1_CAGR3 LCT_UEI_yfree_CAGR3 {
    assert missing(`y') if Year > 2020
    quietly count if !missing(`y')
    assert r(N) == 2610
    quietly summarize Year if !missing(`y'), meanonly
    assert r(min) == 2012 & r(max) == 2020
}

drop __source_city
keep Provname Cityname Year LCEE_UEI_cap1 LCEE_UEI_yfree ///
    LCT_UEI_cap1_CAGR3 LCT_UEI_yfree_CAGR3
tempfile nddfdata
save `nddfdata', replace

/*---------------- 2. 合并Cleaned并冻结10城代理 --------------------*/
import excel "$cleaned", sheet("Sheet1") firstrow clear
isid Provname Cityname Year
quietly count
assert r(N) == 3325
egen byte __clean_tag = tag(Provname Cityname)
quietly count if __clean_tag
assert r(N) == 282
drop __clean_tag

foreach v in GF GFP $controls {
    confirm numeric variable `v'
    assert !missing(`v')
}

merge 1:1 Provname Cityname Year using `nddfdata'
assert _merge != 1
drop if _merge == 2
assert _merge == 3
drop _merge

egen long city_id = group(Provname Cityname), label
isid city_id Year
xtset city_id Year
generate double GFxGFP = GF*GFP

generate byte pilot_carrier = 0
replace pilot_carrier = 1 if Provname == "浙江" & inlist(Cityname, "湖州市", "衢州市")
replace pilot_carrier = 1 if Provname == "广东" & Cityname == "广州市"
replace pilot_carrier = 1 if Provname == "新疆" & Cityname == "克拉玛依市"
replace pilot_carrier = 1 if Provname == "江西" & inlist(Cityname, "南昌市", "九江市")
replace pilot_carrier = 1 if Provname == "贵州" & inlist(Cityname, "贵阳市", "安顺市")
replace pilot_carrier = 1 if Provname == "甘肃" & Cityname == "兰州市"
replace pilot_carrier = 1 if Provname == "重庆" & Cityname == "重庆市"

egen byte __citytag = tag(city_id)
quietly count if __citytag & pilot_carrier
assert r(N) == 10
quietly count if __citytag & !pilot_carrier
assert r(N) == 272
drop __citytag

preserve
    keep if pilot_carrier
    keep Provname Cityname city_id
    duplicates drop
    sort Provname Cityname
    export delimited using "$out/规范NDDF_10城承载城市代理名单.csv", replace datafmt
restore

sort city_id Year
compress
save "$out/规范NDDF_LCEE_重点城市分析面板.dta", replace

/*---------------- 3. 组内与正式差异程序 ----------------------------*/
capture program drop outcome_meta
program define outcome_meta, rclass
    args y
    local type "static"
    local label "规范NDDF静态LCEE"
    if strpos("`y'", "CAGR3") {
        local type "cagr3"
        local label "规范NDDF LCEE三年复合年化增长率(%)"
    }
    local variant "cap1"
    if strpos("`y'", "yfree") local variant "yfree"
    return local type "`type'"
    return local label "`label'"
    return local variant "`variant'"
end

capture program drop subgroup_fit
program define subgroup_fit, rclass
    args y model
    if "`model'" == "M3" {
        quietly xtreg `y' GF $controls i.Year if pilot_carrier == 1, ///
            fe vce(cluster city_id)
        local target "GF"
    }
    else {
        quietly xtreg `y' c.GF##c.GFP $controls i.Year ///
            if pilot_carrier == 1, fe vce(cluster city_id)
        local target "c.GF#c.GFP"
    }
    local b = _b[`target']
    local se = _se[`target']
    local p = 2*ttail(e(df_r),abs(`b'/`se'))
    local tc = invttail(e(df_r),.025)
    local lo = `b'-`tc'*`se'
    local hi = `b'+`tc'*`se'
    local N = e(N)
    local C = e(N_g)
    local R = e(r2_w)
    quietly summarize Year if e(sample), meanonly
    local ymin = r(min)
    local ymax = r(max)
    local wp = .
    capture noisily boottest `target', cluster(city_id) reps(2000) ///
        seed(20260812) weighttype(rademacher) nograph noci
    if _rc == 0 local wp = r(p)
    return scalar b=`b'
    return scalar se=`se'
    return scalar p=`p'
    return scalar lo=`lo'
    return scalar hi=`hi'
    return scalar N=`N'
    return scalar C=`C'
    return scalar R=`R'
    return scalar wp=`wp'
    return scalar ymin=`ymin'
    return scalar ymax=`ymax'
end

tempname subpost formpost audpost
postfile `subpost' str28 outcome str8 outcome_type str8 variant str8 model ///
    str12 term str40 controls_spec double coefficient std_error p_value ///
    ci_low ci_high p_wild_exact N cities r2_within year_min year_max ///
    using "$out/规范NDDF_重点城市子样本结果_完整精度.dta", replace

postfile `formpost' str28 outcome str8 outcome_type str8 variant str8 model ///
    str12 term str32 estimand str40 controls_spec double coefficient ///
    std_error p_value ci_low ci_high p_wild_webb N cities r2_within ///
    year_min year_max using "$out/规范NDDF_重点城市正式差异_完整精度.dta", replace

postfile `audpost' str28 outcome str8 outcome_type str8 variant byte group_code ///
    double N cities year_min year_max mean sd min p50 max ///
    using "$out/规范NDDF_重点城市样本审计_完整精度.dta", replace

/*---------------- 4. 四结果×主效应/调节效应 ------------------------*/
foreach y of global outcomes {
    quietly outcome_meta `y'
    local otype "`r(type)'"
    local variant "`r(variant)'"

    foreach g in 0 1 {
        generate byte __use = pilot_carrier == `g' & !missing(`y',GF,GFP)
        markout __use $controls
        quietly count if __use
        local n = r(N)
        egen byte __tag = tag(city_id) if __use
        quietly count if __tag
        local c = r(N)
        drop __tag
        quietly summarize Year if __use, meanonly
        local ymin=r(min)
        local ymax=r(max)
        quietly summarize `y' if __use, detail
        post `audpost' ("`y'") ("`otype'") ("`variant'") (`g') ///
            (`n') (`c') (`ymin') (`ymax') (r(mean)) (r(sd)) ///
            (r(min)) (r(p50)) (r(max))
        drop __use
    }

    foreach model in M3 MOD3 {
        quietly subgroup_fit `y' `model'
        local sb=r(b)
        local sse=r(se)
        local sp=r(p)
        local slo=r(lo)
        local shi=r(hi)
        local swp=r(wp)
        local sn=r(N)
        local sc=r(C)
        local sr=r(R)
        local symin=r(ymin)
        local symax=r(ymax)
        local term = cond("`model'"=="M3","GF","GFxGFP")
        post `subpost' ("`y'") ("`otype'") ("`variant'") ("`model'") ///
            ("`term'") ("full 8 controls") (`sb') (`sse') (`sp') ///
            (`slo') (`shi') (`swp') (`sn') (`sc') (`sr') ///
            (`symin') (`symax')

        if "`model'" == "M3" {
            quietly xtreg `y' c.GF##ib0.pilot_carrier $controls i.Year ///
                ib0.pilot_carrier#i.Year ///
                ib0.pilot_carrier#c.($controls), ///
                fe vce(cluster city_id)
            local nonexpr "GF"
            local carexpr "GF + 1.pilot_carrier#c.GF"
            local diffexpr "1.pilot_carrier#c.GF"
        }
        else {
            quietly xtreg `y' ib0.pilot_carrier##c.GF##c.GFP ///
                $controls i.Year ib0.pilot_carrier#i.Year ///
                ib0.pilot_carrier#c.($controls), ///
                fe vce(cluster city_id)
            local nonexpr "c.GF#c.GFP"
            local carexpr "c.GF#c.GFP + 1.pilot_carrier#c.GF#c.GFP"
            local diffexpr "1.pilot_carrier#c.GF#c.GFP"
        }
        local fn=e(N)
        local fc=e(N_g)
        local fr=e(r2_w)
        quietly summarize Year if e(sample), meanonly
        local fymin=r(min)
        local fymax=r(max)

        foreach est in non carrier diff {
            local expr "`nonexpr'"
            local label "非承载城市斜率"
            if "`est'"=="carrier" {
                local expr "`carexpr'"
                local label "承载城市代理斜率"
            }
            if "`est'"=="diff" {
                local expr "`diffexpr'"
                local label "承载-非承载斜率差"
            }
            quietly lincom `expr'
            local b=r(estimate)
            local se=r(se)
            local p=r(p)
            local lo=r(lb)
            local hi=r(ub)
            local wp=.
            if "`est'"!="non" {
                capture noisily boottest `expr'=0, cluster(city_id) ///
                    reps(9999) seed(20260812) weighttype(webb) nograph noci
                if _rc==0 local wp=r(p)
            }
            post `formpost' ("`y'") ("`otype'") ("`variant'") ///
                ("`model'") ("`term'") ("`label'") ("full 8 controls") ///
                (`b') (`se') (`p') (`lo') (`hi') (`wp') (`fn') (`fc') ///
                (`fr') (`fymin') (`fymax')
        }
    }
}
postclose `subpost'
postclose `formpost'
postclose `audpost'

/*---------------- 5. 验收与四位输出 -------------------------------*/
use "$out/规范NDDF_重点城市子样本结果_完整精度.dta", clear
assert _N==8
assert cities==10
assert !missing(p_wild_exact)
format coefficient std_error p_value ci_low ci_high p_wild_exact r2_within %12.4f
format N cities year_min year_max %12.0f
sort outcome model
export delimited using "$out/规范NDDF_重点城市子样本结果_四位小数.csv", replace datafmt

use "$out/规范NDDF_重点城市正式差异_完整精度.dta", clear
assert _N==24
assert cities==282
assert !missing(p_wild_webb) if estimand!="非承载城市斜率"
format coefficient std_error p_value ci_low ci_high p_wild_webb r2_within %12.4f
format N cities year_min year_max %12.0f
sort outcome model estimand
export delimited using "$out/规范NDDF_重点城市正式差异_四位小数.csv", replace datafmt

use "$out/规范NDDF_重点城市样本审计_完整精度.dta", clear
assert _N==8
format N cities year_min year_max %12.0f
format mean sd min p50 max %12.4f
sort outcome group_code
export delimited using "$out/规范NDDF_重点城市样本审计_四位小数.csv", replace datafmt

display as result "完成：规范NDDF两版静态LCEE及三年CAGR重点城市代理分析。"
display as text "10城仅为试验区承载城市的城市级代理；小簇常规p仅作描述。"
log close
