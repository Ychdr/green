/*=============================================================================
  探索性BoD低碳状态变化：GF主效应与GF×GFP调节效应

  测度借鉴 Gao, Zhou and Wen (2025) 的 modified BoD adjacent
  Fisher-Malmquist 架构，但只使用结果导向三指标，并明确降级为探索性：
    1) 实际碳生产率；2) 倒数人均CO2；3) 建成区绿化覆盖率。

  主函数形式：100*ln(BoD_AM)，即相邻期低碳状态的对数百分比变化。
  同时报告：AM水平、两组贡献界限、反向lexicographic权重顺序。

  估计：城市FE + 基期年份FE；城市层面聚类稳健标准误；完整八项控制。
  时序：GF_t/GFP_t解释t到t+1的探索性状态变化，基期2012-2021。
  冻结：不得按符号或p值选择指标、贡献界限、样本或权重tie-break。
=============================================================================*/

version 18.0
clear
set more off
set linesize 255
set maxvar 10000

global project "/Users/feiyang/Desktop/实证研究"
global cleaned "$project/整合完成数据_Cleaned.xlsx"
global measure "$project/LCT探索性BoD相邻Malmquist结果/探索性BoD相邻Malmquist_Stata合并.csv"
global out     "$project/LCT探索性BoD相邻Malmquist结果"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

* 可由外层wrapper设置global run_tag=A/B；直接运行时生成正式主文件。
local run_tag "$run_tag"
local suffix ""
if `"`run_tag'"' != "" local suffix "_`run_tag'"

capture mkdir "$out"
capture log close _all
log using "$out/实证_探索性BoD相邻Malmquist_GF_GFP`suffix'.log", replace text

confirm file "$cleaned"
confirm file "$measure"
which xtreg
which esttab

/*-------------------------- 1. 测度文件核验 --------------------------*/
import delimited using "$measure", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble

isid Provname Cityname Year
assert inrange(Year, 2012, 2021)
assert EndYear == Year + 1
quietly count
assert r(N) == 2070
egen byte __ctag = tag(Provname Cityname)
quietly count if __ctag
assert r(N) == 207
drop __ctag

foreach y in LCT_BoD_AM_explore LCT_BoD_AM_logpct_explore ///
    LCT_BoD_AM_sens1 LCT_BoD_AM_logpct_sens1 ///
    LCT_BoD_AM_sens2 LCT_BoD_AM_logpct_sens2 ///
    BoD_AM_reverse_lex LCT_BoD_AM_reverse_logpct {
    confirm numeric variable `y'
    assert !missing(`y')
}
assert LCT_BoD_AM_explore > 0
assert LCT_BoD_AM_sens1 > 0
assert LCT_BoD_AM_sens2 > 0
assert BoD_AM_reverse_lex > 0
assert abs(LCT_BoD_AM_logpct_explore - 100*ln(LCT_BoD_AM_explore)) < 1e-10
assert abs(LCT_BoD_AM_reverse_logpct - 100*ln(BoD_AM_reverse_lex)) < 1e-10

tempfile measured
save `measured', replace

/*----------------------- 2. 合并冻结GF/GFP面板 -----------------------*/
import excel "$cleaned", sheet("Sheet1") firstrow clear
isid Provname Cityname Year
foreach v in GF GFP $controls {
    confirm numeric variable `v'
}
merge 1:1 Provname Cityname Year using `measured', keep(match) nogen
quietly count
assert r(N) == 2070

egen long city_id = group(Provname Cityname), label
isid city_id Year
xtset city_id Year

label variable LCT_BoD_AM_logpct_explore "探索性BoD状态变化：100×ln(AM)"
label variable LCT_BoD_AM_explore "探索性BoD状态变化：AM水平"
label variable LCT_BoD_AM_logpct_sens1 "BoD-AM贡献带宽敏感性1"
label variable LCT_BoD_AM_logpct_sens2 "BoD-AM贡献带宽敏感性2"
label variable LCT_BoD_AM_reverse_logpct "BoD-AM反向lex权重顺序"

* 权重非唯一性影响的样本计数。
tempname qh
postfile `qh' str40 item double value using "$out/权重非唯一性样本审计`suffix'.dta", replace
quietly count if abs_main_reverse_diff > 1e-4
post `qh' ("abs_main_reverse_diff_gt_1e-4_N") (r(N))
quietly count if abs_main_reverse_diff > 1e-3
post `qh' ("abs_main_reverse_diff_gt_1e-3_N") (r(N))
quietly count if abs_main_reverse_diff > 1e-2
post `qh' ("abs_main_reverse_diff_gt_1e-2_N") (r(N))
quietly summarize abs_main_reverse_diff, meanonly
post `qh' ("abs_main_reverse_diff_mean") (r(mean))
post `qh' ("abs_main_reverse_diff_max") (r(max))
postclose `qh'

/*------------------------- 3. 固定规格回归 ---------------------------*/
global outcomes "LCT_BoD_AM_logpct_explore LCT_BoD_AM_explore LCT_BoD_AM_logpct_sens1 LCT_BoD_AM_logpct_sens2 LCT_BoD_AM_reverse_logpct"

tempname rh mh
postfile `rh' str32 outcome str16 outcome_role str16 model str20 term ///
    double coef se pvalue ci_low ci_high N cities r2_within year_min year_max df_r ///
    using "$out/探索性BoD回归结果_完整精度`suffix'.dta", replace
postfile `mh' str32 outcome str12 support double GFP_value marginal_effect se ///
    pvalue ci_low ci_high N cities year_min year_max ///
    using "$out/探索性BoD调节边际效应_完整精度`suffix'.dta", replace

eststo clear
local k = 0
foreach y of global outcomes {
    local ++k
    local role "logpct_main"
    if "`y'" == "LCT_BoD_AM_explore" local role "level_main"
    if "`y'" == "LCT_BoD_AM_logpct_sens1" local role "band_sens1"
    if "`y'" == "LCT_BoD_AM_logpct_sens2" local role "band_sens2"
    if "`y'" == "LCT_BoD_AM_reverse_logpct" local role "reverse_lex"

    * GF主效应：不额外加入GFP，避免改变原GF主回归含义。
    quietly xtreg `y' GF $controls i.Year, fe vce(cluster city_id)
    eststo G`k'
    local b  = _b[GF]
    local se = _se[GF]
    local df = e(df_r)
    local pv = 2*ttail(`df', abs(`b'/`se'))
    local cv = invttail(`df', .025)
    local lo = `b' - `cv'*`se'
    local hi = `b' + `cv'*`se'
    local n  = e(N)
    local ng = e(N_g)
    local r2 = e(r2_w)
    quietly summarize Year if e(sample), meanonly
    local ymin = r(min)
    local ymax = r(max)
    post `rh' ("`y'") ("`role'") ("GF_main_full") ("GF") ///
        (`b') (`se') (`pv') (`lo') (`hi') (`n') (`ng') (`r2') (`ymin') (`ymax') (`df')

    * 调节效应：原始尺度GF×GFP，同时纳入两个主项。
    quietly xtreg `y' c.GF##c.GFP $controls i.Year, fe vce(cluster city_id)
    eststo I`k'
    local n  = e(N)
    local ng = e(N_g)
    local r2 = e(r2_w)
    local df = e(df_r)
    quietly summarize Year if e(sample), meanonly
    local ymin = r(min)
    local ymax = r(max)
    foreach term in GF GFP c.GF#c.GFP {
        local b  = _b[`term']
        local se = _se[`term']
        local pv = 2*ttail(`df', abs(`b'/`se'))
        local cv = invttail(`df', .025)
        local lo = `b' - `cv'*`se'
        local hi = `b' + `cv'*`se'
        post `rh' ("`y'") ("`role'") ("GFxGFP_full") ("`term'") ///
            (`b') (`se') (`pv') (`lo') (`hi') (`n') (`ng') (`r2') (`ymin') (`ymax') (`df')
    }

    * 仅在实际估计样本支持内计算GFP=0/P75/P90/P95的GF边际效应。
    quietly summarize GFP if e(sample), detail
    local q0  = 0
    local q75 = r(p75)
    local q90 = r(p90)
    local q95 = r(p95)
    matrix __V = e(V)
    local pg = colnumb(__V, "GF")
    local pi = colnumb(__V, "c.GF#c.GFP")
    foreach s in q0 q75 q90 q95 {
        local q = ``s''
        local me = _b[GF] + `q'*_b[c.GF#c.GFP]
        local mse = sqrt(__V[`pg',`pg'] + `q'^2*__V[`pi',`pi'] + 2*`q'*__V[`pg',`pi'])
        local mp = 2*ttail(`df', abs(`me'/`mse'))
        local cv = invttail(`df', .025)
        local ml = `me' - `cv'*`mse'
        local mu = `me' + `cv'*`mse'
        post `mh' ("`y'") (upper("`s'")) (`q') (`me') (`mse') (`mp') (`ml') (`mu') ///
            (`n') (`ng') (`ymin') (`ymax')
    }
}

* 数据质量诊断：仅对主log变化，排除绿化覆盖率相邻变化绝对值>10个百分点的83期。
* 该规格不是稳健性主结果，也不得据其显著性取舍指标。
quietly count if abs(Greening_change_t_to_t1) > 10
assert r(N) == 83
local y "LCT_BoD_AM_logpct_explore"
quietly xtreg `y' GF $controls i.Year if abs(Greening_change_t_to_t1) <= 10, ///
    fe vce(cluster city_id)
local b  = _b[GF]
local se = _se[GF]
local df = e(df_r)
local pv = 2*ttail(`df', abs(`b'/`se'))
local cv = invttail(`df', .025)
local lo = `b' - `cv'*`se'
local hi = `b' + `cv'*`se'
local n  = e(N)
local ng = e(N_g)
local r2 = e(r2_w)
quietly summarize Year if e(sample), meanonly
local ymin = r(min)
local ymax = r(max)
post `rh' ("`y'") ("quality_diag") ("GF_nojump10") ("GF") ///
    (`b') (`se') (`pv') (`lo') (`hi') (`n') (`ng') (`r2') (`ymin') (`ymax') (`df')

quietly xtreg `y' c.GF##c.GFP $controls i.Year ///
    if abs(Greening_change_t_to_t1) <= 10, fe vce(cluster city_id)
local n  = e(N)
local ng = e(N_g)
local r2 = e(r2_w)
local df = e(df_r)
quietly summarize Year if e(sample), meanonly
local ymin = r(min)
local ymax = r(max)
foreach term in GF GFP c.GF#c.GFP {
    local b  = _b[`term']
    local se = _se[`term']
    local pv = 2*ttail(`df', abs(`b'/`se'))
    local cv = invttail(`df', .025)
    local lo = `b' - `cv'*`se'
    local hi = `b' + `cv'*`se'
    post `rh' ("`y'") ("quality_diag") ("GFxGFP_nojump10") ("`term'") ///
        (`b') (`se') (`pv') (`lo') (`hi') (`n') (`ng') (`r2') (`ymin') (`ymax') (`df')
}
quietly summarize GFP if e(sample), detail
local q0  = 0
local q75 = r(p75)
local q90 = r(p90)
local q95 = r(p95)
matrix __V = e(V)
local pg = colnumb(__V, "GF")
local pi = colnumb(__V, "c.GF#c.GFP")
foreach s in q0 q75 q90 q95 {
    local q = ``s''
    local me = _b[GF] + `q'*_b[c.GF#c.GFP]
    local mse = sqrt(__V[`pg',`pg'] + `q'^2*__V[`pi',`pi'] + 2*`q'*__V[`pg',`pi'])
    local mp = 2*ttail(`df', abs(`me'/`mse'))
    local cv = invttail(`df', .025)
    local ml = `me' - `cv'*`mse'
    local mu = `me' + `cv'*`mse'
    post `mh' ("LCT_BoD_quality_nojump10") (upper("`s'")) (`q') (`me') (`mse') (`mp') (`ml') (`mu') ///
        (`n') (`ng') (`ymin') (`ymax')
}
postclose `rh'
postclose `mh'

/*---------------------- 4. 输出完整精度与四位表 ----------------------*/
use "$out/探索性BoD回归结果_完整精度`suffix'.dta", clear
sort outcome model term
export delimited using "$out/探索性BoD回归结果_完整精度`suffix'.csv", replace
format coef se pvalue ci_low ci_high r2_within %12.4f
format N cities year_min year_max df_r %12.0f
export delimited using "$out/探索性BoD回归结果_四位小数`suffix'.csv", replace datafmt

use "$out/探索性BoD调节边际效应_完整精度`suffix'.dta", clear
sort outcome GFP_value
export delimited using "$out/探索性BoD调节边际效应_完整精度`suffix'.csv", replace
format GFP_value marginal_effect se pvalue ci_low ci_high %12.4f
format N cities year_min year_max %12.0f
export delimited using "$out/探索性BoD调节边际效应_四位小数`suffix'.csv", replace datafmt

use "$out/权重非唯一性样本审计`suffix'.dta", clear
export delimited using "$out/权重非唯一性样本审计_完整精度`suffix'.csv", replace
format value %12.4f
export delimited using "$out/权重非唯一性样本审计_四位小数`suffix'.csv", replace datafmt

* 正式主运行额外输出论文可读RTF；重复运行A/B不重复生成。
if `"`run_tag'"' == "" {
    esttab G1 G2 G3 G4 G5 using "$out/探索性BoD_GF主效应.rtf", replace ///
        b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
        keep(GF) stats(N r2_w, fmt(%9.0f %9.4f) labels("观测值" "R2(within)")) ///
        mtitles("主log变化" "主AM水平" "贡献带1" "贡献带2" "反向lex") ///
        title("GF与探索性BoD低碳状态变化") ///
        addnotes("完整八项控制；城市和基期年份固定效应；城市聚类标准误" ///
                 "探索性结果，不替代主LCT；*** p<0.01, ** p<0.05, * p<0.1") compress nogaps

    esttab I1 I2 I3 I4 I5 using "$out/探索性BoD_GF_GFP调节效应.rtf", replace ///
        b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
        keep(GF GFP c.GF#c.GFP) ///
        stats(N r2_w, fmt(%9.0f %9.4f) labels("观测值" "R2(within)")) ///
        mtitles("主log变化" "主AM水平" "贡献带1" "贡献带2" "反向lex") ///
        title("GFP对GF与探索性BoD低碳状态变化关系的调节") ///
        addnotes("完整八项控制；城市和基期年份固定效应；城市聚类标准误" ///
                 "探索性结果，不替代主LCT；*** p<0.01, ** p<0.05, * p<0.1") compress nogaps
}

display as result "EXPLORATORY_BOD_AM_REGRESSION_COMPLETED run_tag=`run_tag'"
log close
