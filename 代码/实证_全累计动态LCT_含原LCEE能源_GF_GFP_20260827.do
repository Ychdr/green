/*=============================================================================
  全部2012—2023累计动态LCT的GF主效应与GF×GFP调节效应

  指标：FEC/NLSUM/3E/NLMEAN能源下的DDF-GML、NDDF-GML，以及累计CP。
  规格：城市FE、年份FE、城市聚类标准误、原论文八项控制变量。
  GF：含GreenInvest的四指标全局熵值法epsilon=0.001冻结版。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

args run_tag
if `"`run_tag'"'=="" local run_tag "A"

global W "/Users/feiyang/.codex/worktrees/7f46/实证研究"
global OUT "$W/outputs/原LCEE能源累计动态LCT与全指数回归相关性_20260827"
global COMBINED "$OUT/run`run_tag'/combined"
global REG "$OUT/run`run_tag'/regression"
global PANEL "$COMBINED/全累计动态LCT测度面板.csv"
global COMMON "$COMBINED/严格共同样本城市.csv"
global CLEANED "/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx"
global GFSOURCE "/Users/feiyang/Desktop/实证研究/LCT_GML_GF质量与重点城市验证/GF四指标_epsilon敏感性面板.csv"
global CTRL "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

capture mkdir "$OUT"
capture mkdir "$OUT/run`run_tag'"
capture mkdir "$REG"
capture log close _all
log using "$REG/全累计动态LCT_GF_GFP_`run_tag'_20260827.log", replace text

foreach f in "$PANEL" "$COMMON" "$CLEANED" "$GFSOURCE" {
    confirm file `"`f'"'
}

/*------------------------ 1. 冻结GF并合并面板 ---------------------------*/
import excel using "$CLEANED", sheet("Sheet1") firstrow clear
isid Provname Cityname Year
rename GF GF_clean_eps01
tempfile cleaned gfsource master common
save `cleaned', replace

import delimited using "$GFSOURCE", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble bindquote(strict) maxquotedrows(unlimited)
isid Provname Cityname Year
keep Provname Cityname Year GF_eps001 GF_eps01 GF_frozen
save `gfsource', replace

use `cleaned', clear
merge 1:1 Provname Cityname Year using `gfsource'
assert _merge!=1
drop if _merge==2
drop _merge
assert abs(GF_eps001-GF_frozen)<1e-12
assert abs(GF_clean_eps01-GF_eps01)<1e-12
generate double GF=GF_eps001
save `master', replace

import delimited using "$COMMON", clear varnames(1) encoding("utf-8") ///
    case(preserve) bindquote(strict) maxquotedrows(unlimited)
isid Provname Cityname
generate byte strict_common=1
save `common', replace

import delimited using "$PANEL", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble bindquote(strict) maxquotedrows(unlimited)
isid method energy sample sample_role source_period Provname Cityname Year
assert inrange(Year,2012,2023)
assert CumM>0 if !missing(CumM)
assert abs(LnCumM-100*ln(CumM))<1e-8 if !missing(LnCumM,CumM)
merge m:1 Provname Cityname Year using `master'
keep if _merge==3
drop _merge
merge m:1 Provname Cityname using `common'
replace strict_common=0 if missing(strict_common)
drop _merge
egen long city_id=group(Provname Cityname)
egen long spec_id=group(method energy sample sample_role source_period), label
compress
save "$REG/全累计动态LCT_GF_GFP_合并面板.dta", replace
export delimited using "$REG/全累计动态LCT_GF_GFP_合并面板.csv", replace

/*------------------------ 2. 结果容器 ----------------------------------*/
tempname rh
global RH `rh'
postfile `rh' str12 method str8 energy str28 sample str28 sample_role ///
    str18 sample_scope str12 source_period str16 model str24 term ///
    double b se t p ci_low ci_high N cities r2_within year_min year_max ///
    double GF_mean GFP_mean using "$REG/回归结果_raw.dta", replace

capture program drop post_one
program define post_one
    syntax, METHOD(string) ENERGY(string) SAMPLE(string) ROLE(string) ///
        SCOPE(string) PERIOD(string) MODEL(string) TERM(string) EXPR(string asis) ///
        GFMEAN(real) GFPMEAN(real)
    capture quietly lincom `expr'
    if _rc {
        local bb=.
        local ss=.
        local tt=.
        local pp=.
        local ll=.
        local uu=.
    }
    else {
        local bb=r(estimate)
        local ss=r(se)
        local tt=`bb'/`ss'
        local pp=r(p)
        local ll=r(lb)
        local uu=r(ub)
    }
    local nn=e(N)
    local ng=e(N_g)
    local rw=e(r2_w)
    quietly summarize Year if e(sample), meanonly
    local ymin=r(min)
    local ymax=r(max)
    post $RH ("`method'") ("`energy'") ("`sample'") ("`role'") ///
        ("`scope'") ("`period'") ("`model'") ("`term'") ///
        (`bb') (`ss') (`tt') (`pp') (`ll') (`uu') (`nn') (`ng') (`rw') ///
        (`ymin') (`ymax') (`gfmean') (`gfpmean')
end

/*------------------------ 3. 逐指标回归 -------------------------------*/
levelsof spec_id, local(specs)
tempfile fullpanel specpanel
save `fullpanel', replace
foreach sid of local specs {
    use `fullpanel', clear
    keep if spec_id==`sid'
    quietly levelsof method, local(meth) clean
    quietly levelsof energy, local(ene) clean
    quietly levelsof sample, local(samp) clean
    quietly levelsof sample_role, local(role) clean
    quietly levelsof source_period, local(per) clean
    save `specpanel', replace
    local scopes "own_full"
    if `"`role'"'=="formal_core" local scopes "own_full strict_common"

    foreach sc of local scopes {
        use `specpanel', clear
        if `"`sc'"'=="strict_common" keep if strict_common==1
        egen byte coremiss=rowmiss(LnCumM GF GFP $CTRL)
        quietly count if coremiss==0
        if r(N)==0 {
            display as error "无完整回归样本: `meth'/`ene'/`samp'/`sc'"
            exit 459
        }
        quietly summarize GF if coremiss==0, meanonly
        local gfmean=r(mean)
        generate double GF_c=GF-`gfmean'
        quietly summarize GFP if coremiss==0, meanonly
        local gfpmean=r(mean)
        generate double GFP_c=GFP-`gfpmean'
        drop coremiss
        xtset city_id Year

        quietly xtreg LnCumM GF $CTRL i.Year, fe vce(cluster city_id)
        foreach v in GF $CTRL {
            post_one, method("`meth'") energy("`ene'") sample("`samp'") ///
                role("`role'") scope("`sc'") period("`per'") ///
                model("main") term("`v'") expr("`v'") ///
                gfmean(`gfmean') gfpmean(`gfpmean')
        }

        quietly xtreg LnCumM c.GF_c##c.GFP_c $CTRL i.Year, ///
            fe vce(cluster city_id)
        post_one, method("`meth'") energy("`ene'") sample("`samp'") ///
            role("`role'") scope("`sc'") period("`per'") ///
            model("moderation") term("GF_at_mean_GFP") expr("GF_c") ///
            gfmean(`gfmean') gfpmean(`gfpmean')
        post_one, method("`meth'") energy("`ene'") sample("`samp'") ///
            role("`role'") scope("`sc'") period("`per'") ///
            model("moderation") term("GFP_at_mean_GF") expr("GFP_c") ///
            gfmean(`gfmean') gfpmean(`gfpmean')
        post_one, method("`meth'") energy("`ene'") sample("`samp'") ///
            role("`role'") scope("`sc'") period("`per'") ///
            model("moderation") term("GFxGFP") expr("c.GF_c#c.GFP_c") ///
            gfmean(`gfmean') gfpmean(`gfpmean')
        foreach v in $CTRL {
            post_one, method("`meth'") energy("`ene'") sample("`samp'") ///
                role("`role'") scope("`sc'") period("`per'") ///
                model("moderation") term("`v'") expr("`v'") ///
                gfmean(`gfmean') gfpmean(`gfpmean')
        }
    }
}
postclose `rh'

/*------------------------ 4. 完整精度与四位小数 ------------------------*/
use "$REG/回归结果_raw.dta", clear
sort method energy sample sample_scope model term
generate byte city_FE=1
generate byte year_FE=1
generate byte city_clustered_SE=1
save "$REG/全累计动态LCT回归结果_完整精度.dta", replace
export delimited using "$REG/全累计动态LCT回归结果_完整精度.csv", replace

preserve
    keep if inlist(term,"GF","GF_at_mean_GFP","GFP_at_mean_GF","GFxGFP")
    export delimited using "$REG/全累计动态LCT核心回归结果_完整精度.csv", replace
restore

foreach v in b se t p ci_low ci_high r2_within GF_mean GFP_mean {
    generate str16 `v'_fmt=cond(missing(`v'),"",string(`v',"%12.4f"))
}
foreach v in N cities year_min year_max {
    generate str12 `v'_fmt=cond(missing(`v'),"",string(`v',"%12.0f"))
}
order method energy sample sample_role sample_scope source_period model term ///
    b_fmt se_fmt t_fmt p_fmt ci_low_fmt ci_high_fmt N_fmt cities_fmt ///
    r2_within_fmt year_min_fmt year_max_fmt GF_mean_fmt GFP_mean_fmt ///
    city_FE year_FE city_clustered_SE
export delimited using "$REG/全累计动态LCT回归结果_四位小数.csv", replace

keep if inlist(term,"GF","GF_at_mean_GFP","GFP_at_mean_GF","GFxGFP")
export delimited using "$REG/全累计动态LCT核心回归结果_四位小数.csv", replace

log close
exit, clear
