/*=============================================================================
  DDF-GML / NDDF-GML 双主指标扩展实证（2026-08-23）

  目的：在冻结的四指标 GF 与八项控制变量下，补充有边界的动态检验：
    1. 同期主效应与 GF×GFP 调节效应；
    2. GF 平移因子 epsilon=0/0.0001/0.001/0.01 的完整敏感性；
    3. 一期滞后 GF/GFP；
    4. 预设政策阶段；
    5. 2012 年初始碳强度高低组。

  所有模型均为城市固定效应、年份固定效应、城市聚类稳健标准误，
  控制变量固定为原论文八项控制。不按符号或显著性筛选结果。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255

args run_tag
if `"`run_tag'"'=="" local run_tag "A"

global WORKTREE "/Users/feiyang/.codex/worktrees/7f46/实证研究"
global PANEL "$WORKTREE/outputs/动态LCT_GF_GFP_20260821/动态LCT_分析面板_完整精度.dta"
global GFSOURCE "/Users/feiyang/Desktop/实证研究/LCT_GML_GF质量与重点城市验证/GF四指标_epsilon敏感性面板.csv"
global OUT "$WORKTREE/outputs/DDF_NDDF双主指标扩展_20260823"
global RUNDIR "$OUT/run`run_tag'"
global CTRL "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

capture mkdir "$OUT"
capture mkdir "$RUNDIR"
capture log close _all
log using "$RUNDIR/实证_DDF_NDDF双主指标扩展_20260823.log", replace text

confirm file "$PANEL"
confirm file "$GFSOURCE"

/*--------------------------- 1. 数据与口径核验 ---------------------------*/
use "$PANEL", clear
isid city_id Year
xtset city_id Year
foreach v in LCT_DDF_GML LCT_NDDF_GML GF GF_eps01 GFP $CTRL {
    confirm numeric variable `v'
}
tempfile master gfversions
save `master', replace

import delimited using "$GFSOURCE", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble bindquote(strict) maxquotedrows(unlimited)
isid Provname Cityname Year
keep Provname Cityname Year GF_eps0 GF_eps0001 GF_eps001 GF_eps01 GF_frozen
rename GF_eps01 GF_eps01_source
save `gfversions', replace

use `master', clear
merge 1:1 Provname Cityname Year using `gfversions'
assert _merge!=1
drop if _merge==2
drop _merge
assert abs(GF-GF_eps001)<1e-12
assert abs(GF-GF_frozen)<1e-12
assert abs(GF_eps01-GF_eps01_source)<1e-12
drop GF_eps01_source GF_frozen

xtset city_id Year
foreach v in GF_eps0xGFP GF_eps0001xGFP GF_eps001xGFP GF_eps01xGFP {
    capture drop `v'
}
generate double GF_eps0xGFP=GF_eps0*GFP
generate double GF_eps0001xGFP=GF_eps0001*GFP
generate double GF_eps001xGFP=GF_eps001*GFP
generate double GF_eps01xGFP=GF_eps01*GFP

generate double L1_GF=L.GF
generate double L1_GFP=L.GFP
generate double L1_GFxGFP=L1_GF*L1_GFP

generate byte stage_frontier=.
replace stage_frontier=1 if inrange(Year,2012,2015)
replace stage_frontier=2 if Year==2016
replace stage_frontier=3 if inrange(Year,2017,2018)
replace stage_frontier=4 if inrange(Year,2019,2022)
label define stage_frontier_lbl 1 "政策前完整窗口" 2 "2017过渡窗口" ///
    3 "试验区后疫情前" 4 "疫情及恢复期"
label values stage_frontier stage_frontier_lbl

assert inrange(stage_frontier,1,4) if !missing(LCT_DDF_GML) | !missing(LCT_NDDF_GML)
assert inlist(high_CI_initial,0,1) if !missing(LCT_DDF_GML) | !missing(LCT_NDDF_GML)

sort city_id Year
compress
save "$RUNDIR/DDF_NDDF扩展分析面板.dta", replace

/*--------------------------- 2. 结果辅助程序 -----------------------------*/
tempname rh hh
global RH `rh'
global HH `hh'

postfile `rh' str60 section str32 outcome str60 model str32 gf_version ///
    str40 term double b se t p ci_low ci_high N cities r2_within ///
    year_min year_max using "$RUNDIR/DDF_NDDF扩展回归_raw.dta", replace

postfile `hh' str60 section str32 outcome str80 dimension str60 rowtype ///
    str120 contrast double b se t p ci_low ci_high N cities r2_within ///
    year_min year_max using "$RUNDIR/DDF_NDDF阶段初始条件_raw.dta", replace

capture program drop post_reg
program define post_reg
    syntax, SECTION(string) OUTCOME(string) MODEL(string) GFVERSION(string) ///
        TERM(string) EXPR(string asis)
    quietly lincom `expr'
    local b=r(estimate)
    local se=r(se)
    local t=`b'/`se'
    local p=r(p)
    local lo=r(lb)
    local hi=r(ub)
    quietly summarize Year if e(sample), meanonly
    post $RH ("`section'") ("`outcome'") ("`model'") ("`gfversion'") ///
        ("`term'") (`b') (`se') (`t') (`p') (`lo') (`hi') ///
        (e(N)) (e(N_g)) (e(r2_w)) (r(min)) (r(max))
end

capture program drop post_het
program define post_het
    syntax, SECTION(string) OUTCOME(string) DIMENSION(string) ///
        ROWTYPE(string) CONTRAST(string) EXPR(string asis)
    quietly lincom `expr'
    local b=r(estimate)
    local se=r(se)
    local t=`b'/`se'
    local p=r(p)
    local lo=r(lb)
    local hi=r(ub)
    quietly summarize Year if e(sample), meanonly
    post $HH ("`section'") ("`outcome'") ("`dimension'") ///
        ("`rowtype'") ("`contrast'") (`b') (`se') (`t') (`p') ///
        (`lo') (`hi') (e(N)) (e(N_g)) (e(r2_w)) (r(min)) (r(max))
end

/*--------------------------- 3. 同期与 epsilon ---------------------------*/
foreach y in LCT_DDF_GML LCT_NDDF_GML {
    quietly xtreg `y' GF $CTRL i.Year if !missing(`y'), fe vce(cluster city_id)
    post_reg, section("同期主规格") outcome("`y'") model("GF主效应") ///
        gfversion("eps001_frozen") term("GF") expr("GF")

    quietly xtreg `y' GF GFP GF_eps001xGFP $CTRL i.Year if !missing(`y'), ///
        fe vce(cluster city_id)
    foreach x in GF GFP GF_eps001xGFP {
        post_reg, section("同期主规格") outcome("`y'") model("GFxGFP调节") ///
            gfversion("eps001_frozen") term("`x'") expr("`x'")
    }

    foreach ver in eps0 eps0001 eps001 eps01 {
        local gx GF_`ver'
        local ix GF_`ver'xGFP
        quietly xtreg `y' `gx' $CTRL i.Year if !missing(`y'), ///
            fe vce(cluster city_id)
        post_reg, section("epsilon敏感性") outcome("`y'") model("GF主效应") ///
            gfversion("`ver'") term("`gx'") expr("`gx'")

        quietly xtreg `y' `gx' GFP `ix' $CTRL i.Year if !missing(`y'), ///
            fe vce(cluster city_id)
        post_reg, section("epsilon敏感性") outcome("`y'") model("GFxGFP调节") ///
            gfversion("`ver'") term("`ix'") expr("`ix'")
    }
}

/*--------------------------- 4. 一期滞后 --------------------------------*/
foreach y in LCT_DDF_GML LCT_NDDF_GML {
    quietly xtreg `y' L1_GF $CTRL i.Year if !missing(`y'), fe vce(cluster city_id)
    post_reg, section("一期滞后") outcome("`y'") model("滞后GF主效应") ///
        gfversion("eps001_frozen") term("L1_GF") expr("L1_GF")

    quietly xtreg `y' L1_GF L1_GFP L1_GFxGFP $CTRL i.Year if !missing(`y'), ///
        fe vce(cluster city_id)
    foreach x in L1_GF L1_GFP L1_GFxGFP {
        post_reg, section("一期滞后") outcome("`y'") model("滞后GFxGFP调节") ///
            gfversion("eps001_frozen") term("`x'") expr("`x'")
    }
}

/*--------------------------- 5. 预设阶段 --------------------------------*/
foreach y in LCT_DDF_GML LCT_NDDF_GML {
    quietly xtreg `y' c.GF##ib1.stage_frontier $CTRL i.Year if !missing(`y'), ///
        fe vce(cluster city_id)
    forvalues g=1/4 {
        local lab: label stage_frontier_lbl `g'
        local ex "GF"
        if `g'>1 local ex "GF+`g'.stage_frontier#c.GF"
        post_het, section("时间异质性") outcome("`y'") dimension("预设政策阶段") ///
            rowtype("阶段斜率") contrast("`lab'") expr("`ex'")
    }
    forvalues g=2/4 {
        local lab: label stage_frontier_lbl `g'
        post_het, section("时间异质性") outcome("`y'") dimension("预设政策阶段") ///
            rowtype("相对政策前差异") contrast("`lab'-政策前") ///
            expr("`g'.stage_frontier#c.GF")
    }
    quietly testparm i.stage_frontier#c.GF
    local jp=r(p)
    quietly summarize Year if e(sample), meanonly
    post $HH ("时间异质性") ("`y'") ("预设政策阶段") ///
        ("联合检验") ("各阶段GF斜率相等") (.) (.) (.) (`jp') ///
        (.) (.) (e(N)) (e(N_g)) (e(r2_w)) (r(min)) (r(max))
}

/*--------------------------- 6. 初始碳约束 ------------------------------*/
foreach y in LCT_DDF_GML LCT_NDDF_GML {
    quietly xtreg `y' c.GF##ib0.high_CI_initial $CTRL i.Year if !missing(`y'), ///
        fe vce(cluster city_id)
    post_het, section("初始条件异质性") outcome("`y'") ///
        dimension("2012碳强度中位数") rowtype("组别斜率") ///
        contrast("低初始碳强度") expr("GF")
    post_het, section("初始条件异质性") outcome("`y'") ///
        dimension("2012碳强度中位数") rowtype("斜率差异") ///
        contrast("高-低") expr("1.high_CI_initial#c.GF")
    post_het, section("初始条件异质性") outcome("`y'") ///
        dimension("2012碳强度中位数") rowtype("组别斜率") ///
        contrast("高初始碳强度") expr("GF+1.high_CI_initial#c.GF")
}

postclose `rh'
postclose `hh'

/*--------------------------- 7. 导出 ------------------------------------*/
foreach f in DDF_NDDF扩展回归 DDF_NDDF阶段初始条件 {
    use "$RUNDIR/`f'_raw.dta", clear
    if "`f'"=="DDF_NDDF扩展回归" sort section outcome model gf_version term
    else sort section outcome dimension rowtype contrast
    save "$RUNDIR/`f'_完整精度.dta", replace
    export delimited using "$RUNDIR/`f'_完整精度.csv", replace
    ds, has(type numeric)
    local nums `r(varlist)'
    foreach v of local nums {
        format `v' %12.4f
    }
    export delimited using "$RUNDIR/`f'_四位小数.csv", replace datafmt
}

log close
exit, clear
