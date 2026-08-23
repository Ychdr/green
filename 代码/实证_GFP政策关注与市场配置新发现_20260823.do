/*=============================================================================
  GFP政策关注与市场配置新发现（2026-08-23）

  动态结果层级：DDF-GML、NDDF-GML为双主指标，CP-3为核心辅助指标。
  GFP为窄口径TF-IDF政策关注度，不解释为政策执行强度。

  预设检验：
    1. GFP直接关联；
    2. 零值较多条件下，区分政策关注有无与正值后的关注强度；
    3. GF×GFP协同的初始碳约束差异；
    4. GF×GFP协同的沿海—内陆差异；
    5. GF×GFP协同的预设阶段差异；
    6. 初始碳约束和沿海差异的四个GF epsilon完整敏感性。

  所有模型固定八项控制、城市固定效应、年份固定效应和城市聚类SE。
  不按符号或p值筛选结果。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255

args run_tag
if `"`run_tag'"'=="" local run_tag "A"

global WORKTREE "/Users/feiyang/.codex/worktrees/7f46/实证研究"
global PANEL "$WORKTREE/outputs/DDF_NDDF双主指标扩展_20260823/DDF_NDDF扩展分析面板.dta"
global MAP "$WORKTREE/outputs/所有既有LCT_区域与重点城市异质性结果/城市分组映射_完整精度_A.dta"
global OUT "$WORKTREE/outputs/GFP政策关注与市场配置新发现_20260823"
global RUNDIR "$OUT/run`run_tag'"
global CTRL "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

capture mkdir "$OUT"
capture mkdir "$RUNDIR"
capture log close _all
log using "$RUNDIR/实证_GFP政策关注与市场配置新发现_20260823.log", replace text

confirm file "$PANEL"
confirm file "$MAP"

use "$PANEL", clear
isid Provname Cityname Year
merge m:1 Provname Cityname using "$MAP", assert(3) nogen ///
    keepusing(coastal11 center19 pilot10 envkey113)
xtset city_id Year

foreach v in LCT_DDF_GML LCT_NDDF_GML LCT_CP3 GF GFP ///
    GF_eps0 GF_eps0001 GF_eps001 GF_eps01 high_CI_initial coastal11 $CTRL {
    confirm numeric variable `v'
}
assert abs(GF-GF_eps001)<1e-12

/* GFP零值与正值强度：正值中位数在完整动态基期范围内冻结。 */
quietly summarize GFP if GFP>0 & inrange(Year,2012,2022), detail
scalar GFP_POS_MEDIAN=r(p50)
scalar GFP_POS_MEAN=r(mean)
scalar GFP_POS_P90=r(p90)
generate byte GFP_any=(GFP>0)
generate double GFP_pos_center=0
replace GFP_pos_center=GFP-GFP_POS_MEDIAN if GFP_any==1
generate double GFxGFP_any=GF*GFP_any
generate double GFxGFP_poscenter=GF*GFP_pos_center

quietly count if inrange(Year,2012,2022)
scalar GFP_BASE_N=r(N)
quietly count if GFP==0 & inrange(Year,2012,2022)
scalar GFP_ZERO_N=r(N)
scalar GFP_ZERO_SHARE=GFP_ZERO_N/GFP_BASE_N

assert inrange(stage_frontier,1,4) if inrange(Year,2012,2022)
assert inlist(high_CI_initial,0,1)
assert inlist(coastal11,0,1)

sort city_id Year
compress
save "$RUNDIR/GFP政策关注扩展分析面板.dta", replace

/*----------------------------- 结果辅助程序 -----------------------------*/
tempname rh
global RH `rh'
postfile `rh' str60 section str32 outcome str80 dimension str60 rowtype ///
    str120 contrast str32 gf_version double b se t p ci_low ci_high ///
    N cities r2_within year_min year_max using "$RUNDIR/GFP政策关注新发现_raw.dta", replace

capture program drop post_result
program define post_result
    syntax, SECTION(string) OUTCOME(string) DIMENSION(string) ROWTYPE(string) ///
        CONTRAST(string) GFVERSION(string) EXPR(string asis)
    quietly lincom `expr'
    local b=r(estimate)
    local se=r(se)
    local t=`b'/`se'
    local p=r(p)
    local lo=r(lb)
    local hi=r(ub)
    quietly summarize Year if e(sample), meanonly
    post $RH ("`section'") ("`outcome'") ("`dimension'") ///
        ("`rowtype'") ("`contrast'") ("`gfversion'") ///
        (`b') (`se') (`t') (`p') (`lo') (`hi') ///
        (e(N)) (e(N_g)) (e(r2_w)) (r(min)) (r(max))
end

local outcomes "LCT_DDF_GML LCT_NDDF_GML LCT_CP3"

/*----------------------------- 1. GFP直接关联 ---------------------------*/
foreach y of local outcomes {
    quietly xtreg `y' GFP $CTRL i.Year if !missing(`y'), fe vce(cluster city_id)
    post_result, section("GFP直接关联") outcome("`y'") ///
        dimension("只纳入GFP") rowtype("系数") contrast("GFP") ///
        gfversion("eps001_frozen") expr("GFP")

    quietly xtreg `y' GF GFP $CTRL i.Year if !missing(`y'), fe vce(cluster city_id)
    post_result, section("GFP直接关联") outcome("`y'") ///
        dimension("同时控制GF") rowtype("系数") contrast("GFP") ///
        gfversion("eps001_frozen") expr("GFP")
}

/*------------------------- 2. 政策有无与正值强度 -----------------------*/
foreach y of local outcomes {
    quietly xtreg `y' GF GFP_any GFP_pos_center GFxGFP_any ///
        GFxGFP_poscenter $CTRL i.Year if !missing(`y'), fe vce(cluster city_id)

    post_result, section("政策有无与强度") outcome("`y'") ///
        dimension("两部式GFP") rowtype("GF斜率") contrast("GFP=0") ///
        gfversion("eps001_frozen") expr("GF")
    post_result, section("政策有无与强度") outcome("`y'") ///
        dimension("两部式GFP") rowtype("GF斜率") contrast("GFP正值中位数") ///
        gfversion("eps001_frozen") expr("GF+GFxGFP_any")
    post_result, section("政策有无与强度") outcome("`y'") ///
        dimension("两部式GFP") rowtype("政策出现差异") ///
        contrast("正值中位数-零值") gfversion("eps001_frozen") ///
        expr("GFxGFP_any")
    post_result, section("政策有无与强度") outcome("`y'") ///
        dimension("两部式GFP") rowtype("正值强度调节") ///
        contrast("GF×正值关注强度") gfversion("eps001_frozen") ///
        expr("GFxGFP_poscenter")
}

/*------------------------- 3. 初始碳约束三重交互 -----------------------*/
foreach y of local outcomes {
    quietly xtreg `y' ib0.high_CI_initial##c.GF##c.GFP $CTRL i.Year ///
        if !missing(`y'), fe vce(cluster city_id)
    post_result, section("初始碳约束协同") outcome("`y'") ///
        dimension("2012碳强度中位数") rowtype("GFxGFP斜率") ///
        contrast("低初始碳强度") gfversion("eps001_frozen") ///
        expr("c.GF#c.GFP")
    post_result, section("初始碳约束协同") outcome("`y'") ///
        dimension("2012碳强度中位数") rowtype("GFxGFP斜率") ///
        contrast("高初始碳强度") gfversion("eps001_frozen") ///
        expr("c.GF#c.GFP+1.high_CI_initial#c.GF#c.GFP")
    post_result, section("初始碳约束协同") outcome("`y'") ///
        dimension("2012碳强度中位数") rowtype("协同差异") ///
        contrast("高-低") gfversion("eps001_frozen") ///
        expr("1.high_CI_initial#c.GF#c.GFP")
}

/*------------------------- 4. 沿海—内陆三重交互 -----------------------*/
foreach y of local outcomes {
    quietly xtreg `y' ib0.coastal11##c.GF##c.GFP $CTRL i.Year ///
        ib0.coastal11#i.Year if !missing(`y'), fe vce(cluster city_id)
    post_result, section("沿海政策市场协同") outcome("`y'") ///
        dimension("沿海省级行政区代理") rowtype("GFxGFP斜率") ///
        contrast("内陆") gfversion("eps001_frozen") expr("c.GF#c.GFP")
    post_result, section("沿海政策市场协同") outcome("`y'") ///
        dimension("沿海省级行政区代理") rowtype("GFxGFP斜率") ///
        contrast("沿海") gfversion("eps001_frozen") ///
        expr("c.GF#c.GFP+1.coastal11#c.GF#c.GFP")
    post_result, section("沿海政策市场协同") outcome("`y'") ///
        dimension("沿海省级行政区代理") rowtype("协同差异") ///
        contrast("沿海-内陆") gfversion("eps001_frozen") ///
        expr("1.coastal11#c.GF#c.GFP")
}

/*------------------------- 5. 预设阶段三重交互 -------------------------*/
foreach y of local outcomes {
    quietly xtreg `y' ib1.stage_frontier##c.GF##c.GFP $CTRL i.Year ///
        if !missing(`y'), fe vce(cluster city_id)
    forvalues g=1/4 {
        local lab: label stage_frontier_lbl `g'
        local ex "c.GF#c.GFP"
        if `g'>1 local ex "c.GF#c.GFP+`g'.stage_frontier#c.GF#c.GFP"
        post_result, section("阶段政策市场协同") outcome("`y'") ///
            dimension("预设政策阶段") rowtype("阶段GFxGFP斜率") ///
            contrast("`lab'") gfversion("eps001_frozen") expr("`ex'")
    }
    forvalues g=2/4 {
        local lab: label stage_frontier_lbl `g'
        post_result, section("阶段政策市场协同") outcome("`y'") ///
            dimension("预设政策阶段") rowtype("相对政策前差异") ///
            contrast("`lab'-政策前") gfversion("eps001_frozen") ///
            expr("`g'.stage_frontier#c.GF#c.GFP")
    }
    quietly testparm i.stage_frontier#c.GF#c.GFP
    local jp=r(p)
    quietly summarize Year if e(sample), meanonly
    post `rh' ("阶段政策市场协同") ("`y'") ("预设政策阶段") ///
        ("联合检验") ("各阶段GFxGFP斜率相等") ("eps001_frozen") ///
        (.) (.) (.) (`jp') (.) (.) (e(N)) (e(N_g)) (e(r2_w)) ///
        (r(min)) (r(max))
}

/*------------------------- 6. epsilon完整敏感性 ------------------------*/
foreach y of local outcomes {
    foreach ver in eps0 eps0001 eps001 eps01 {
        local gx GF_`ver'

        quietly xtreg `y' ib0.high_CI_initial##c.`gx'##c.GFP $CTRL i.Year ///
            if !missing(`y'), fe vce(cluster city_id)
        post_result, section("epsilon敏感性") outcome("`y'") ///
            dimension("初始碳约束协同差异") rowtype("协同差异") ///
            contrast("高-低") gfversion("`ver'") ///
            expr("1.high_CI_initial#c.`gx'#c.GFP")

        quietly xtreg `y' ib0.coastal11##c.`gx'##c.GFP $CTRL i.Year ///
            ib0.coastal11#i.Year if !missing(`y'), fe vce(cluster city_id)
        post_result, section("epsilon敏感性") outcome("`y'") ///
            dimension("沿海政策市场协同差异") rowtype("协同差异") ///
            contrast("沿海-内陆") gfversion("`ver'") ///
            expr("1.coastal11#c.`gx'#c.GFP")
    }
}

/*------------------------- 7. 政策出现的条件差异 ------------------------*/
foreach y of local outcomes {
    quietly xtreg `y' ib0.high_CI_initial##c.GF##ib0.GFP_any $CTRL i.Year ///
        if !missing(`y'), fe vce(cluster city_id)
    post_result, section("政策出现条件差异") outcome("`y'") ///
        dimension("初始碳约束") rowtype("GFx政策出现斜率") ///
        contrast("低初始碳强度") gfversion("eps001_frozen") ///
        expr("c.GF#1.GFP_any")
    post_result, section("政策出现条件差异") outcome("`y'") ///
        dimension("初始碳约束") rowtype("GFx政策出现斜率") ///
        contrast("高初始碳强度") gfversion("eps001_frozen") ///
        expr("c.GF#1.GFP_any+1.high_CI_initial#c.GF#1.GFP_any")
    post_result, section("政策出现条件差异") outcome("`y'") ///
        dimension("初始碳约束") rowtype("政策出现协同差异") ///
        contrast("高-低") gfversion("eps001_frozen") ///
        expr("1.high_CI_initial#c.GF#1.GFP_any")

    quietly xtreg `y' ib0.coastal11##c.GF##ib0.GFP_any $CTRL i.Year ///
        ib0.coastal11#i.Year if !missing(`y'), fe vce(cluster city_id)
    post_result, section("政策出现条件差异") outcome("`y'") ///
        dimension("沿海-内陆") rowtype("GFx政策出现斜率") ///
        contrast("内陆") gfversion("eps001_frozen") ///
        expr("c.GF#1.GFP_any")
    post_result, section("政策出现条件差异") outcome("`y'") ///
        dimension("沿海-内陆") rowtype("GFx政策出现斜率") ///
        contrast("沿海") gfversion("eps001_frozen") ///
        expr("c.GF#1.GFP_any+1.coastal11#c.GF#1.GFP_any")
    post_result, section("政策出现条件差异") outcome("`y'") ///
        dimension("沿海-内陆") rowtype("政策出现协同差异") ///
        contrast("沿海-内陆") gfversion("eps001_frozen") ///
        expr("1.coastal11#c.GF#1.GFP_any")
}

/* CP-1只用于检查CP-3阶段协同图形是否依赖三年窗口。 */
quietly xtreg LCT_CP1 ib1.stage_frontier##c.GF##c.GFP $CTRL i.Year ///
    if !missing(LCT_CP1), fe vce(cluster city_id)
forvalues g=1/4 {
    local lab: label stage_frontier_lbl `g'
    local ex "c.GF#c.GFP"
    if `g'>1 local ex "c.GF#c.GFP+`g'.stage_frontier#c.GF#c.GFP"
    post_result, section("阶段政策市场协同") outcome("LCT_CP1") ///
        dimension("CP1时间尺度敏感性") rowtype("阶段GFxGFP斜率") ///
        contrast("`lab'") gfversion("eps001_frozen") expr("`ex'")
}
forvalues g=2/4 {
    local lab: label stage_frontier_lbl `g'
    post_result, section("阶段政策市场协同") outcome("LCT_CP1") ///
        dimension("CP1时间尺度敏感性") rowtype("相对政策前差异") ///
        contrast("`lab'-政策前") gfversion("eps001_frozen") ///
        expr("`g'.stage_frontier#c.GF#c.GFP")
}
quietly testparm i.stage_frontier#c.GF#c.GFP
local jp=r(p)
quietly summarize Year if e(sample), meanonly
post `rh' ("阶段政策市场协同") ("LCT_CP1") ("CP1时间尺度敏感性") ///
    ("联合检验") ("各阶段GFxGFP斜率相等") ("eps001_frozen") ///
    (.) (.) (.) (`jp') (.) (.) (e(N)) (e(N_g)) (e(r2_w)) ///
    (r(min)) (r(max))

postclose `rh'

/*----------------------------- 7. 导出 ----------------------------------*/
use "$RUNDIR/GFP政策关注新发现_raw.dta", clear
sort section outcome dimension rowtype contrast gf_version
save "$RUNDIR/GFP政策关注新发现_完整精度.dta", replace
export delimited using "$RUNDIR/GFP政策关注新发现_完整精度.csv", replace
ds, has(type numeric)
local nums `r(varlist)'
foreach v of local nums {
    format `v' %12.4f
}
export delimited using "$RUNDIR/GFP政策关注新发现_四位小数.csv", replace datafmt

file open q using "$RUNDIR/GFP数据支持审计.txt", write replace text
file write q "GFP定义：窄口径TF-IDF政策关注度，不等同政策执行强度。" _n
file write q "2012-2022基期观测数=" %12.0f (GFP_BASE_N) _n
file write q "GFP零值观测数=" %12.0f (GFP_ZERO_N) _n
file write q "GFP零值比例=" %12.8f (GFP_ZERO_SHARE) _n
file write q "GFP正值中位数=" %12.8f (GFP_POS_MEDIAN) _n
file write q "GFP正值均值=" %12.8f (GFP_POS_MEAN) _n
file write q "GFP正值P90=" %12.8f (GFP_POS_P90) _n
file close q

log close
exit, clear
