/*=============================================================================
  多口径经济低碳转型：绿色金融改革创新试验区承载城市验证

  目的：
    1. 严格沿用既有论文代码中可复现的“试验区承载城市（城市级代理）”
       口径，分别报告承载城市与非承载城市的GF主效应和GF×GFP调节项；
    2. 在全样本中用交互项正式检验两组GF斜率及GF×GFP斜率的差异；
    3. 对7个预先指定的LCT口径使用同一套完整控制变量、城市固定效应、
       年份固定效应和城市层面聚类稳健标准误。

  重要边界：
    - 该10城口径是“国家级绿色金融改革创新试验区承载城市的城市级
      代理”，不是官方发布的“绿色金融重点城市”名单。
    - 赣江新区、贵安新区、兰州新区和广州花都区均存在新区/区县向
      地级市映射，结果只能解释为异质性条件相关，不能解释为DID。
    - 承载城市只有10个城市，常规聚类渐近推断可能偏乐观，因此在
      boottest可用时同步报告wild cluster bootstrap p值。

  既有映射来源与原始实现：
    /Users/feiyang/Desktop/实证研究/代码/
      异质性_LCT_绿色金融试验区承载城市.do

  本文件不覆盖旧do或旧结果，所有可读CSV和RTF保留4位小数。
=============================================================================*/

version 18.0
clear all
args run_mode
set more off
set linesize 255
set maxvar 20000

global project "/Users/feiyang/Desktop/实证研究"
global data "$project/LCT多口径重构与回归结果/实证面板_多口径LCT_GF_GFP.dta"
global out  "$project/LCT_GML_GF质量与重点城市验证"
capture mkdir "$out"

capture log close _all
log using "$out/验证_多口径LCT_绿色金融试验区承载城市.log", replace text

global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"
global outcomes "LCT_state LCT_progress1 LCT_progress3 LCT_progress5 LCT_GML_f1 LCT_SBM_f1 LCT_CEP_state"

display as result "===== 1. 导入、城市映射与样本核验 ====="
confirm file "$data"
use "$data", clear
isid Provname Cityname Year
foreach v in GF GFP $controls $outcomes {
    confirm numeric variable `v'
}
assert GF >= 0 & GF <= 1 if !missing(GF)
assert GFP >= 0 if !missing(GFP)

capture drop city_id
capture label drop city_id
egen long city_id = group(Provname Cityname), label
xtset city_id Year

* 严格沿用既有10个承载城市的省份—城市配对，不自行扩充名单。
generate byte pilot_carrier = 0
replace pilot_carrier = 1 if Provname == "浙江" & inlist(Cityname, "湖州市", "衢州市")
replace pilot_carrier = 1 if Provname == "广东" & Cityname == "广州市"
replace pilot_carrier = 1 if Provname == "新疆" & Cityname == "克拉玛依市"
replace pilot_carrier = 1 if Provname == "重庆" & Cityname == "重庆市"
replace pilot_carrier = 1 if Provname == "江西" & inlist(Cityname, "南昌市", "九江市")
replace pilot_carrier = 1 if Provname == "贵州" & inlist(Cityname, "贵阳市", "安顺市")
replace pilot_carrier = 1 if Provname == "甘肃" & Cityname == "兰州市"
label define carrier_lbl 0 "非承载城市" 1 "试验区承载城市"
label values pilot_carrier carrier_lbl
label variable pilot_carrier "绿色金融改革创新试验区承载城市（城市级代理）"

egen byte __citytag = tag(city_id)
quietly count if __citytag == 1
assert r(N) == 282
quietly count if __citytag == 1 & pilot_carrier == 1
assert r(N) == 10
drop __citytag

display as result "承载城市（10城）："
levelsof Cityname if pilot_carrier == 1, clean
tab pilot_carrier

preserve
    keep Provname Cityname city_id pilot_carrier
    duplicates drop
    sort pilot_carrier Provname Cityname
    export delimited using "$out/试验区承载城市映射_四位小数.csv", replace datafmt
restore

capture which boottest
global has_boottest = (_rc == 0)
if lower("`run_mode'") == "quick" global has_boottest = 0
display as text "boottest可用 = " $has_boottest

/*-------------------------- 2. 分组回归 ------------------------------*/
display as result _n "===== 2. 承载/非承载城市分组回归 ====="

tempname corepost
postfile `corepost' str32 outcome byte pilot_carrier str20 group ///
    double GF_M3_b GF_M3_se GF_M3_p GF_M3_low GF_M3_high GF_M3_wild_p ///
    GF_M3_N GF_M3_cities GF_M3_r2w ///
    GF_MOD_b GF_MOD_se GF_MOD_p ///
    GFxGFP_b GFxGFP_se GFxGFP_p GFxGFP_low GFxGFP_high ///
    GFxGFP_wild_p MOD_N MOD_cities MOD_r2w ///
    using "$out/重点城市分组核心结果_完整精度.dta", replace

eststo clear
foreach y of global outcomes {
    foreach g in 0 1 {
        local glabel = cond(`g' == 1, "承载城市", "非承载城市")

        quietly xtreg `y' GF $controls i.Year if pilot_carrier == `g', ///
            fe vce(cluster city_id)
        estimates store M3_`y'_g`g'
        local b_gf = _b[GF]
        local se_gf = _se[GF]
        local df_gf = e(df_r)
        local p_gf = 2 * ttail(`df_gf', abs(`b_gf' / `se_gf'))
        local tc_gf = invttail(`df_gf', .025)
        local lo_gf = `b_gf' - `tc_gf' * `se_gf'
        local hi_gf = `b_gf' + `tc_gf' * `se_gf'
        local n_gf = e(N)
        local c_gf = e(N_g)
        local r2_gf = e(r2_w)
        local wp_gf = .
        if `g' == 1 & $has_boottest {
            capture noisily boottest GF, cluster(city_id) reps(9999) ///
                seed(20260809) nograph
            if _rc == 0 local wp_gf = r(p)
        }

        quietly xtreg `y' c.GF##c.GFP $controls i.Year ///
            if pilot_carrier == `g', fe vce(cluster city_id)
        estimates store MOD_`y'_g`g'
        local b_modgf = _b[GF]
        local se_modgf = _se[GF]
        local df_mod = e(df_r)
        local p_modgf = 2 * ttail(`df_mod', abs(`b_modgf' / `se_modgf'))
        local b_int = _b[c.GF#c.GFP]
        local se_int = _se[c.GF#c.GFP]
        local p_int = 2 * ttail(`df_mod', abs(`b_int' / `se_int'))
        local tc_int = invttail(`df_mod', .025)
        local lo_int = `b_int' - `tc_int' * `se_int'
        local hi_int = `b_int' + `tc_int' * `se_int'
        local n_mod = e(N)
        local c_mod = e(N_g)
        local r2_mod = e(r2_w)
        local wp_int = .
        if `g' == 1 & $has_boottest {
            capture noisily boottest c.GF#c.GFP, cluster(city_id) reps(9999) ///
                seed(20260809) nograph
            if _rc == 0 local wp_int = r(p)
        }

        post `corepost' ("`y'") (`g') ("`glabel'") ///
            (`b_gf') (`se_gf') (`p_gf') (`lo_gf') (`hi_gf') (`wp_gf') ///
            (`n_gf') (`c_gf') (`r2_gf') ///
            (`b_modgf') (`se_modgf') (`p_modgf') ///
            (`b_int') (`se_int') (`p_int') (`lo_int') (`hi_int') ///
            (`wp_int') (`n_mod') (`c_mod') (`r2_mod')
    }
}
postclose `corepost'

/*-------------------------- 3. 正式组间差异 --------------------------*/
display as result _n "===== 3. 全样本正式组间斜率差异 ====="
display as text "正式差异模型允许承载组拥有不同的年份效应。"

tempname diffpost
postfile `diffpost' str32 outcome ///
    double GF_noncarrier_b GF_noncarrier_se GF_noncarrier_p ///
    GF_carrier_b GF_carrier_se GF_carrier_p ///
    GF_difference_b GF_difference_se GF_difference_p GF_difference_wild_p ///
    GF_diff_N GF_diff_cities GF_diff_r2w ///
    GFxGFP_noncarrier_b GFxGFP_noncarrier_se GFxGFP_noncarrier_p ///
    GFxGFP_carrier_b GFxGFP_carrier_se GFxGFP_carrier_p ///
    GFxGFP_difference_b GFxGFP_difference_se GFxGFP_difference_p ///
    GFxGFP_difference_wild_p MOD_diff_N MOD_diff_cities MOD_diff_r2w ///
    using "$out/重点城市正式组间差异_完整精度.dta", replace

foreach y of global outcomes {
    * GF主效应斜率差异；组别×年份FE使检验与分组回归年份冲击口径一致。
    quietly xtreg `y' c.GF##ib0.pilot_carrier $controls i.Year ///
        ib0.pilot_carrier#i.Year, fe vce(cluster city_id)
    estimates store DIFFGF_`y'

    quietly lincom GF
    local ng_b = r(estimate)
    local ng_se = r(se)
    local ng_p = r(p)
    quietly lincom GF + 1.pilot_carrier#c.GF
    local cg_b = r(estimate)
    local cg_se = r(se)
    local cg_p = r(p)
    quietly lincom 1.pilot_carrier#c.GF
    local dg_b = r(estimate)
    local dg_se = r(se)
    local dg_p = r(p)
    local dg_n = e(N)
    local dg_c = e(N_g)
    local dg_r2 = e(r2_w)
    local dg_wp = .
    if $has_boottest {
        capture noisily boottest 1.pilot_carrier#c.GF, cluster(city_id) ///
            reps(9999) seed(20260809) nograph
        if _rc == 0 local dg_wp = r(p)
    }

    * 三重交互检验两组GF×GFP调节斜率是否正式不同。
    quietly xtreg `y' ib0.pilot_carrier##c.GF##c.GFP $controls i.Year ///
        ib0.pilot_carrier#i.Year, fe vce(cluster city_id)
    estimates store DIFFMOD_`y'

    quietly lincom c.GF#c.GFP
    local ni_b = r(estimate)
    local ni_se = r(se)
    local ni_p = r(p)
    quietly lincom c.GF#c.GFP + 1.pilot_carrier#c.GF#c.GFP
    local ci_b = r(estimate)
    local ci_se = r(se)
    local ci_p = r(p)
    quietly lincom 1.pilot_carrier#c.GF#c.GFP
    local di_b = r(estimate)
    local di_se = r(se)
    local di_p = r(p)
    local di_n = e(N)
    local di_c = e(N_g)
    local di_r2 = e(r2_w)
    local di_wp = .
    if $has_boottest {
        capture noisily boottest 1.pilot_carrier#c.GF#c.GFP, ///
            cluster(city_id) reps(9999) seed(20260809) nograph
        if _rc == 0 local di_wp = r(p)
    }

    post `diffpost' ("`y'") ///
        (`ng_b') (`ng_se') (`ng_p') (`cg_b') (`cg_se') (`cg_p') ///
        (`dg_b') (`dg_se') (`dg_p') (`dg_wp') (`dg_n') (`dg_c') (`dg_r2') ///
        (`ni_b') (`ni_se') (`ni_p') (`ci_b') (`ci_se') (`ci_p') ///
        (`di_b') (`di_se') (`di_p') (`di_wp') (`di_n') (`di_c') (`di_r2')
}
postclose `diffpost'

/*-------------------------- 4. 四位小数输出 --------------------------*/
display as result _n "===== 4. 导出四位小数结果 ====="

use "$out/重点城市分组核心结果_完整精度.dta", clear
format GF_M3_b GF_M3_se GF_M3_p GF_M3_low GF_M3_high GF_M3_wild_p ///
    GF_M3_r2w GF_MOD_b GF_MOD_se GF_MOD_p GFxGFP_b GFxGFP_se GFxGFP_p ///
    GFxGFP_low GFxGFP_high GFxGFP_wild_p MOD_r2w %12.4f
format GF_M3_N GF_M3_cities MOD_N MOD_cities %12.0f
sort outcome pilot_carrier
export delimited using "$out/重点城市分组核心结果_四位小数.csv", replace datafmt

use "$out/重点城市正式组间差异_完整精度.dta", clear
format GF_noncarrier_b GF_noncarrier_se GF_noncarrier_p ///
    GF_carrier_b GF_carrier_se GF_carrier_p ///
    GF_difference_b GF_difference_se GF_difference_p GF_difference_wild_p ///
    GF_diff_r2w GFxGFP_noncarrier_b GFxGFP_noncarrier_se GFxGFP_noncarrier_p ///
    GFxGFP_carrier_b GFxGFP_carrier_se GFxGFP_carrier_p ///
    GFxGFP_difference_b GFxGFP_difference_se GFxGFP_difference_p ///
    GFxGFP_difference_wild_p MOD_diff_r2w %12.4f
format GF_diff_N GF_diff_cities MOD_diff_N MOD_diff_cities %12.0f
sort outcome
export delimited using "$out/重点城市正式组间差异_四位小数.csv", replace datafmt

/*-------------------------- 5. 论文可读RTF ---------------------------*/
* 每个LCT口径分别输出两组M3/MOD3，避免14列宽表难以阅读。
use "$data", clear
capture drop city_id
capture label drop city_id
egen long city_id = group(Provname Cityname), label
xtset city_id Year
generate byte pilot_carrier = 0
replace pilot_carrier = 1 if Provname == "浙江" & inlist(Cityname, "湖州市", "衢州市")
replace pilot_carrier = 1 if Provname == "广东" & Cityname == "广州市"
replace pilot_carrier = 1 if Provname == "新疆" & Cityname == "克拉玛依市"
replace pilot_carrier = 1 if Provname == "重庆" & Cityname == "重庆市"
replace pilot_carrier = 1 if Provname == "江西" & inlist(Cityname, "南昌市", "九江市")
replace pilot_carrier = 1 if Provname == "贵州" & inlist(Cityname, "贵阳市", "安顺市")
replace pilot_carrier = 1 if Provname == "甘肃" & Cityname == "兰州市"

foreach y of global outcomes {
    eststo clear
    quietly xtreg `y' GF $controls i.Year if pilot_carrier == 0, ///
        fe vce(cluster city_id)
    eststo Non_M3
    quietly xtreg `y' GF $controls i.Year if pilot_carrier == 1, ///
        fe vce(cluster city_id)
    eststo Carrier_M3
    quietly xtreg `y' c.GF##c.GFP $controls i.Year if pilot_carrier == 0, ///
        fe vce(cluster city_id)
    eststo Non_MOD
    quietly xtreg `y' c.GF##c.GFP $controls i.Year if pilot_carrier == 1, ///
        fe vce(cluster city_id)
    eststo Carrier_MOD
    esttab Non_M3 Carrier_M3 Non_MOD Carrier_MOD ///
        using "$out/重点城市分组_`y'.rtf", replace ///
        cells("b(star fmt(4)) se(par fmt(4)) p(fmt(4))") ///
        star(* 0.10 ** 0.05 *** 0.01) ///
        keep(GF GFP c.GF#c.GFP) compress nogaps ///
        stats(N N_g r2_w, fmt(0 0 4) ///
            labels("Observations" "Cities" "Within R2")) ///
        mtitles("Non-carrier M3" "Carrier M3" "Non-carrier MOD3" "Carrier MOD3") ///
        title("GF、GF×GFP与`y'：试验区承载城市异质性") ///
        addnotes("完整八项控制；城市与年份固定效应；城市聚类稳健标准误" ///
                 "承载城市仅10城，常规p值需结合CSV中的wild bootstrap p值" ///
                 "承载城市为城市级代理，不是官方重点城市名单")
}

/*------------------- 6. GF平移因子epsilon敏感性 ----------------------*/
display as result _n "===== 6. GML/SBM对GF平移因子epsilon的敏感性 ====="
display as text "预先完整报告epsilon=0/.0001/.001/.01，不按显著性筛选。"

tempfile gf_epsilon
preserve
    import delimited ///
        "$out/GF四指标_epsilon敏感性面板.csv", ///
        varnames(1) encoding(UTF-8) case(preserve) asdouble clear
    isid Provname Cityname Year
    keep Provname Cityname Year GF_eps0 GF_eps0001 GF_eps001 GF_eps01 GF_frozen
    save `gf_epsilon', replace
restore

merge 1:1 Provname Cityname Year using `gf_epsilon', keep(master match) nogen
assert !missing(GF_eps0, GF_eps0001, GF_eps001, GF_eps01)
assert abs(GF_eps001 - GF) < 1e-12
assert abs(GF_frozen - GF) < 1e-12 if !missing(GF_frozen)

tempname epspost
postfile `epspost' str16 outcome str16 GF_version ///
    double full_GF_b full_GF_se full_GF_p full_GF_N full_GF_cities ///
    carrier_GF_b carrier_GF_se carrier_GF_p carrier_GF_wild_p ///
    carrier_GF_N carrier_GF_cities ///
    difference_GF_b difference_GF_se difference_GF_p difference_GF_wild_p ///
    full_GFxGFP_b full_GFxGFP_se full_GFxGFP_p ///
    carrier_GFxGFP_b carrier_GFxGFP_se carrier_GFxGFP_p ///
    carrier_GFxGFP_wild_p ///
    difference_GFxGFP_b difference_GFxGFP_se difference_GFxGFP_p ///
    difference_GFxGFP_wild_p ///
    using "$out/GF平移因子_GML_SBM重点城市验证_完整精度.dta", replace

foreach y in LCT_GML_f1 LCT_SBM_f1 {
    foreach x in GF_eps0 GF_eps0001 GF_eps001 GF_eps01 {
        * 全样本GF主效应。
        quietly xtreg `y' `x' $controls i.Year, fe vce(cluster city_id)
        local fb = _b[`x']
        local fse = _se[`x']
        local fdf = e(df_r)
        local fp = 2 * ttail(`fdf', abs(`fb' / `fse'))
        local fn = e(N)
        local fc = e(N_g)

        * 10个承载城市GF主效应与wild cluster p值。
        quietly xtreg `y' `x' $controls i.Year if pilot_carrier == 1, ///
            fe vce(cluster city_id)
        local cb = _b[`x']
        local cse = _se[`x']
        local cdf = e(df_r)
        local cp = 2 * ttail(`cdf', abs(`cb' / `cse'))
        local cn = e(N)
        local cc = e(N_g)
        local cwp = .
        if $has_boottest {
            capture noisily boottest `x', cluster(city_id) reps(9999) ///
                seed(20260809) nograph
            if _rc == 0 local cwp = r(p)
        }

        * GF斜率正式组间差异，允许组别特定年份效应。
        quietly xtreg `y' c.`x'##ib0.pilot_carrier $controls i.Year ///
            ib0.pilot_carrier#i.Year, fe vce(cluster city_id)
        quietly lincom 1.pilot_carrier#c.`x'
        local db = r(estimate)
        local dse = r(se)
        local dp = r(p)
        local dwp = .
        if $has_boottest {
            capture noisily boottest 1.pilot_carrier#c.`x', ///
                cluster(city_id) reps(9999) seed(20260809) nograph
            if _rc == 0 local dwp = r(p)
        }

        * 全样本GF×GFP。
        quietly xtreg `y' c.`x'##c.GFP $controls i.Year, ///
            fe vce(cluster city_id)
        local fib = _b[c.`x'#c.GFP]
        local fise = _se[c.`x'#c.GFP]
        local fidf = e(df_r)
        local fip = 2 * ttail(`fidf', abs(`fib' / `fise'))

        * 10个承载城市GF×GFP及wild cluster p值。
        quietly xtreg `y' c.`x'##c.GFP $controls i.Year ///
            if pilot_carrier == 1, fe vce(cluster city_id)
        local cib = _b[c.`x'#c.GFP]
        local cise = _se[c.`x'#c.GFP]
        local cidf = e(df_r)
        local cip = 2 * ttail(`cidf', abs(`cib' / `cise'))
        local ciwp = .
        if $has_boottest {
            capture noisily boottest c.`x'#c.GFP, cluster(city_id) ///
                reps(9999) seed(20260809) nograph
            if _rc == 0 local ciwp = r(p)
        }

        * GF×GFP斜率正式组间差异（三重交互）。
        quietly xtreg `y' ib0.pilot_carrier##c.`x'##c.GFP $controls i.Year ///
            ib0.pilot_carrier#i.Year, fe vce(cluster city_id)
        quietly lincom 1.pilot_carrier#c.`x'#c.GFP
        local dib = r(estimate)
        local dise = r(se)
        local dip = r(p)
        local diwp = .
        if $has_boottest {
            capture noisily boottest 1.pilot_carrier#c.`x'#c.GFP, ///
                cluster(city_id) reps(9999) seed(20260809) nograph
            if _rc == 0 local diwp = r(p)
        }

        post `epspost' ("`y'") ("`x'") ///
            (`fb') (`fse') (`fp') (`fn') (`fc') ///
            (`cb') (`cse') (`cp') (`cwp') (`cn') (`cc') ///
            (`db') (`dse') (`dp') (`dwp') ///
            (`fib') (`fise') (`fip') ///
            (`cib') (`cise') (`cip') (`ciwp') ///
            (`dib') (`dise') (`dip') (`diwp')
    }
}
postclose `epspost'

use "$out/GF平移因子_GML_SBM重点城市验证_完整精度.dta", clear
format full_GF_b full_GF_se full_GF_p ///
    carrier_GF_b carrier_GF_se carrier_GF_p carrier_GF_wild_p ///
    difference_GF_b difference_GF_se difference_GF_p difference_GF_wild_p ///
    full_GFxGFP_b full_GFxGFP_se full_GFxGFP_p ///
    carrier_GFxGFP_b carrier_GFxGFP_se carrier_GFxGFP_p ///
    carrier_GFxGFP_wild_p difference_GFxGFP_b difference_GFxGFP_se ///
    difference_GFxGFP_p difference_GFxGFP_wild_p %12.4f
format full_GF_N full_GF_cities carrier_GF_N carrier_GF_cities %12.0f
sort outcome GF_version
export delimited using ///
    "$out/GF平移因子_GML_SBM重点城市验证_四位小数.csv", replace datafmt

/*------------------- 7. 事前数据质量与异常值诊断 ---------------------*/
display as result _n "===== 7. GML/SBM与GF的数据质量诊断 ====="

use "$data", clear
capture drop city_id
capture label drop city_id
egen long city_id = group(Provname Cityname), label
xtset city_id Year
merge 1:1 Provname Cityname Year using `gf_epsilon', keep(master match) nogen
assert abs(GF_eps001 - GF) < 1e-12

tempname diagpost
postfile `diagpost' str24 variable double N cities year_min year_max mean sd ///
    p1 p25 median p75 p99 min max between_sd within_sd within_between_ratio ///
    using "$out/GML_SBM_GF数据质量诊断_完整精度.dta", replace

foreach v in LCT_GML_f1 LCT_SBM_f1 GF GF_eps0 GF_eps0001 GF_eps001 GF_eps01 {
    quietly summarize `v', detail
    local vn = r(N)
    local vm = r(mean)
    local vs = r(sd)
    local vp1 = r(p1)
    local vp25 = r(p25)
    local vp50 = r(p50)
    local vp75 = r(p75)
    local vp99 = r(p99)
    local vmin = r(min)
    local vmax = r(max)
    quietly summarize Year if !missing(`v'), meanonly
    local vy0 = r(min)
    local vy1 = r(max)
    egen byte __tag_`v' = tag(city_id) if !missing(`v')
    quietly count if __tag_`v' == 1
    local vc = r(N)
    drop __tag_`v'
    bysort city_id: egen double __mean_`v' = mean(`v')
    generate double __dev_`v' = `v' - __mean_`v'
    quietly summarize __dev_`v'
    local vw = r(sd)
    drop __mean_`v' __dev_`v'
    preserve
        keep city_id `v'
        collapse (mean) `v', by(city_id)
        quietly summarize `v'
        local vb = r(sd)
    restore
    local vr = cond(`vb' > 0, `vw' / `vb', .)
    post `diagpost' ("`v'") (`vn') (`vc') (`vy0') (`vy1') (`vm') (`vs') ///
        (`vp1') (`vp25') (`vp50') (`vp75') (`vp99') (`vmin') (`vmax') ///
        (`vb') (`vw') (`vr')
}
postclose `diagpost'

use "$out/GML_SBM_GF数据质量诊断_完整精度.dta", clear
format mean sd p1 p25 median p75 p99 min max between_sd within_sd ///
    within_between_ratio %12.4f
format N cities year_min year_max %12.0f
export delimited using "$out/GML_SBM_GF数据质量诊断_四位小数.csv", ///
    replace datafmt

* GML上下1%处理仅用于判断负系数是否由尾部值驱动，不作为优选规格。
use "$data", clear
capture drop city_id
capture label drop city_id
egen long city_id = group(Provname Cityname), label
xtset city_id Year
quietly summarize LCT_GML_f1, detail
local gml_p1 = r(p1)
local gml_p99 = r(p99)
generate double LCT_GML_winsor1_99 = LCT_GML_f1
replace LCT_GML_winsor1_99 = `gml_p1' if LCT_GML_winsor1_99 < `gml_p1' ///
    & !missing(LCT_GML_winsor1_99)
replace LCT_GML_winsor1_99 = `gml_p99' if LCT_GML_winsor1_99 > `gml_p99' ///
    & !missing(LCT_GML_winsor1_99)
generate double LCT_GML_trim1_99 = LCT_GML_f1 if ///
    inrange(LCT_GML_f1, `gml_p1', `gml_p99')

tempname tailpost
postfile `tailpost' str32 outcome_variant str4 model double coefficient ///
    std_error p_value ci_low ci_high N cities r2_within ///
    using "$out/GML尾部值诊断_完整精度.dta", replace
foreach y in LCT_GML_f1 LCT_GML_winsor1_99 LCT_GML_trim1_99 {
    foreach m in M1 M3 {
        local rhs "GF"
        if "`m'" == "M3" local rhs "GF $controls"
        quietly xtreg `y' `rhs' i.Year, fe vce(cluster city_id)
        local b = _b[GF]
        local se = _se[GF]
        local df = e(df_r)
        local p = 2 * ttail(`df', abs(`b' / `se'))
        local tc = invttail(`df', .025)
        local lo = `b' - `tc' * `se'
        local hi = `b' + `tc' * `se'
        post `tailpost' ("`y'") ("`m'") (`b') (`se') (`p') (`lo') (`hi') ///
            (e(N)) (e(N_g)) (e(r2_w))
    }
}
postclose `tailpost'

use "$out/GML尾部值诊断_完整精度.dta", clear
format coefficient std_error p_value ci_low ci_high r2_within %12.4f
format N cities %12.0f
sort outcome_variant model
export delimited using "$out/GML尾部值诊断_四位小数.csv", replace datafmt

/*---------------- 8. 正式GML测度设定的同口径基期对齐诊断 ------------*/
display as result _n "===== 8. GML填补、方向、RTS与能源分配诊断 ====="
display as text "所有端点年LCT先向前移1年，与基期年GF严格对齐。"

tempfile strict273 robustlong
preserve
    import delimited ///
        "/Users/feiyang/Desktop/数据低碳转型/LCT_GML结果/LCT_主口径_273.csv", ///
        varnames(1) encoding(UTF-8) case(preserve) asdouble clear
    keep Provname Cityname Year LCT
    drop if missing(LCT)
    replace Year = Year - 1
    rename LCT LCT_GML_strict273_f1
    isid Provname Cityname Year
    save `strict273', replace
restore

preserve
    import delimited ///
        "/Users/feiyang/Desktop/数据低碳转型/LCT_GML结果/LCT_稳健性_long.csv", ///
        varnames(1) encoding(UTF-8) case(preserve) asdouble clear
    keep if inlist(spec, "imputed290", "input_output", "vrs", "mean_energy")
    keep Provname Cityname Year LCT spec
    drop if missing(LCT)
    replace Year = Year - 1
    generate double LCT_GML_imputed290_f1 = LCT if spec == "imputed290"
    generate double LCT_GML_input_output_f1 = LCT if spec == "input_output"
    generate double LCT_GML_VRS_f1 = LCT if spec == "vrs"
    generate double LCT_GML_mean_energy_f1 = LCT if spec == "mean_energy"
    collapse (max) LCT_GML_imputed290_f1 LCT_GML_input_output_f1 ///
        LCT_GML_VRS_f1 LCT_GML_mean_energy_f1, by(Provname Cityname Year)
    isid Provname Cityname Year
    save `robustlong', replace
restore

use "$data", clear
capture drop city_id
capture label drop city_id
egen long city_id = group(Provname Cityname), label
xtset city_id Year
generate byte pilot_carrier = 0
replace pilot_carrier = 1 if Provname == "浙江" & inlist(Cityname, "湖州市", "衢州市")
replace pilot_carrier = 1 if Provname == "广东" & Cityname == "广州市"
replace pilot_carrier = 1 if Provname == "新疆" & Cityname == "克拉玛依市"
replace pilot_carrier = 1 if Provname == "重庆" & Cityname == "重庆市"
replace pilot_carrier = 1 if Provname == "江西" & inlist(Cityname, "南昌市", "九江市")
replace pilot_carrier = 1 if Provname == "贵州" & inlist(Cityname, "贵阳市", "安顺市")
replace pilot_carrier = 1 if Provname == "甘肃" & Cityname == "兰州市"
merge 1:1 Provname Cityname Year using `strict273', keep(master match) nogen
merge 1:1 Provname Cityname Year using `robustlong', keep(master match) nogen

generate double __gml_matchdiff = abs(LCT_GML_f1 - LCT_GML_imputed290_f1)
quietly summarize __gml_matchdiff
assert r(max) < 1e-10
drop __gml_matchdiff

tempname specpost
postfile `specpost' str32 outcome str28 specification str28 scope ///
    double coefficient std_error p_value p_wild N cities r2_within ///
    using "$out/GML测度设定与重点城市诊断_完整精度.dta", replace

foreach y in LCT_GML_strict273_f1 LCT_GML_imputed290_f1 ///
    LCT_GML_input_output_f1 LCT_GML_VRS_f1 LCT_GML_mean_energy_f1 {
    quietly xtreg `y' GF $controls i.Year, fe vce(cluster city_id)
    local b = _b[GF]
    local se = _se[GF]
    local df = e(df_r)
    local p = 2 * ttail(`df', abs(`b' / `se'))
    post `specpost' ("`y'") ("`y'") ("全样本M3") ///
        (`b') (`se') (`p') (.) (e(N)) (e(N_g)) (e(r2_w))
}

* 重点城市只复核imputed290径向GML与SBM-GML，避免扩大检验集合。
foreach y in LCT_GML_imputed290_f1 LCT_SBM_f1 {
    quietly xtreg `y' GF $controls i.Year if pilot_carrier == 1, ///
        fe vce(cluster city_id)
    local cb = _b[GF]
    local cse = _se[GF]
    local cdf = e(df_r)
    local cp = 2 * ttail(`cdf', abs(`cb' / `cse'))
    local cwp = .
    local cn = e(N)
    local cc = e(N_g)
    local cr2 = e(r2_w)
    if $has_boottest {
        capture noisily boottest GF, cluster(city_id) reps(9999) ///
            seed(20260809) nograph
        if _rc == 0 local cwp = r(p)
    }
    post `specpost' ("`y'") ("`y'") ("承载10城M3") ///
        (`cb') (`cse') (`cp') (`cwp') (`cn') (`cc') (`cr2')

    quietly xtreg `y' c.GF##ib0.pilot_carrier $controls i.Year ///
        ib0.pilot_carrier#i.Year, fe vce(cluster city_id)
    quietly lincom GF
    post `specpost' ("`y'") ("`y'") ("正式非承载斜率") ///
        (r(estimate)) (r(se)) (r(p)) (.) (e(N)) (e(N_g)) (e(r2_w))
    quietly lincom GF + 1.pilot_carrier#c.GF
    post `specpost' ("`y'") ("`y'") ("正式承载斜率") ///
        (r(estimate)) (r(se)) (r(p)) (.) (e(N)) (e(N_g)) (e(r2_w))
    quietly lincom 1.pilot_carrier#c.GF
    local db = r(estimate)
    local dse = r(se)
    local dp = r(p)
    local dwp = .
    local dn = e(N)
    local dc = e(N_g)
    local dr2 = e(r2_w)
    if $has_boottest {
        capture noisily boottest 1.pilot_carrier#c.GF, cluster(city_id) ///
            reps(9999) seed(20260809) nograph
        if _rc == 0 local dwp = r(p)
    }
    post `specpost' ("`y'") ("`y'") ("承载-非承载差异") ///
        (`db') (`dse') (`dp') (`dwp') (`dn') (`dc') (`dr2')
}
postclose `specpost'

use "$out/GML测度设定与重点城市诊断_完整精度.dta", clear
format coefficient std_error p_value p_wild r2_within %12.4f
format N cities %12.0f
sort outcome scope
export delimited using "$out/GML测度设定与重点城市诊断_四位小数.csv", ///
    replace datafmt

/*--------------- 9. 剔除财政投入后的GF构念与epsilon ------------------*/
display as result _n "===== 9. 三指标noInvest GF的epsilon与重点城市验证 ====="
display as text "三指标仅含GreenCredit、GreenBond、Agrins；与四指标结果分开报告。"

tempfile gf_construct
preserve
    import delimited ///
        "$out/GF构念诊断_多口径面板.csv", ///
        varnames(1) encoding(UTF-8) case(preserve) asdouble clear
    isid Provname Cityname Year
    keep Provname Cityname Year GF_noInvest_eps0 GF_noInvest_eps0001 ///
        GF_noInvest_eps001 GF_noInvest_eps01 GF_frozen
    save `gf_construct', replace
restore

use "$data", clear
capture drop city_id
capture label drop city_id
egen long city_id = group(Provname Cityname), label
xtset city_id Year
generate byte pilot_carrier = 0
replace pilot_carrier = 1 if Provname == "浙江" & inlist(Cityname, "湖州市", "衢州市")
replace pilot_carrier = 1 if Provname == "广东" & Cityname == "广州市"
replace pilot_carrier = 1 if Provname == "新疆" & Cityname == "克拉玛依市"
replace pilot_carrier = 1 if Provname == "重庆" & Cityname == "重庆市"
replace pilot_carrier = 1 if Provname == "江西" & inlist(Cityname, "南昌市", "九江市")
replace pilot_carrier = 1 if Provname == "贵州" & inlist(Cityname, "贵阳市", "安顺市")
replace pilot_carrier = 1 if Provname == "甘肃" & Cityname == "兰州市"
merge 1:1 Provname Cityname Year using `gf_construct', keep(master match) nogen
assert !missing(GF_noInvest_eps0, GF_noInvest_eps0001, ///
    GF_noInvest_eps001, GF_noInvest_eps01)
assert abs(GF_frozen - GF) < 1e-12

tempname nipost
postfile `nipost' str16 outcome str24 GF_version ///
    double full_GF_b full_GF_se full_GF_p full_GF_N full_GF_cities ///
    carrier_GF_b carrier_GF_se carrier_GF_p carrier_GF_wild_p ///
    carrier_GF_N carrier_GF_cities ///
    difference_GF_b difference_GF_se difference_GF_p difference_GF_wild_p ///
    full_GFxGFP_b full_GFxGFP_se full_GFxGFP_p ///
    carrier_GFxGFP_b carrier_GFxGFP_se carrier_GFxGFP_p ///
    carrier_GFxGFP_wild_p ///
    difference_GFxGFP_b difference_GFxGFP_se difference_GFxGFP_p ///
    difference_GFxGFP_wild_p ///
    using "$out/GF去财政投入_GML_SBM重点城市验证_完整精度.dta", replace

foreach y in LCT_GML_f1 LCT_SBM_f1 {
    foreach x in GF_noInvest_eps0 GF_noInvest_eps0001 ///
        GF_noInvest_eps001 GF_noInvest_eps01 {
        quietly xtreg `y' `x' $controls i.Year, fe vce(cluster city_id)
        local fb = _b[`x']
        local fse = _se[`x']
        local fdf = e(df_r)
        local fp = 2 * ttail(`fdf', abs(`fb' / `fse'))
        local fn = e(N)
        local fc = e(N_g)

        quietly xtreg `y' `x' $controls i.Year if pilot_carrier == 1, ///
            fe vce(cluster city_id)
        local cb = _b[`x']
        local cse = _se[`x']
        local cdf = e(df_r)
        local cp = 2 * ttail(`cdf', abs(`cb' / `cse'))
        local cn = e(N)
        local cc = e(N_g)
        local cwp = .
        if $has_boottest {
            capture noisily boottest `x', cluster(city_id) reps(9999) ///
                seed(20260809) nograph
            if _rc == 0 local cwp = r(p)
        }

        quietly xtreg `y' c.`x'##ib0.pilot_carrier $controls i.Year ///
            ib0.pilot_carrier#i.Year, fe vce(cluster city_id)
        quietly lincom 1.pilot_carrier#c.`x'
        local db = r(estimate)
        local dse = r(se)
        local dp = r(p)
        local dwp = .
        if $has_boottest {
            capture noisily boottest 1.pilot_carrier#c.`x', ///
                cluster(city_id) reps(9999) seed(20260809) nograph
            if _rc == 0 local dwp = r(p)
        }

        quietly xtreg `y' c.`x'##c.GFP $controls i.Year, ///
            fe vce(cluster city_id)
        local fib = _b[c.`x'#c.GFP]
        local fise = _se[c.`x'#c.GFP]
        local fidf = e(df_r)
        local fip = 2 * ttail(`fidf', abs(`fib' / `fise'))

        quietly xtreg `y' c.`x'##c.GFP $controls i.Year ///
            if pilot_carrier == 1, fe vce(cluster city_id)
        local cib = _b[c.`x'#c.GFP]
        local cise = _se[c.`x'#c.GFP]
        local cidf = e(df_r)
        local cip = 2 * ttail(`cidf', abs(`cib' / `cise'))
        local ciwp = .
        if $has_boottest {
            capture noisily boottest c.`x'#c.GFP, cluster(city_id) ///
                reps(9999) seed(20260809) nograph
            if _rc == 0 local ciwp = r(p)
        }

        quietly xtreg `y' ib0.pilot_carrier##c.`x'##c.GFP $controls i.Year ///
            ib0.pilot_carrier#i.Year, fe vce(cluster city_id)
        quietly lincom 1.pilot_carrier#c.`x'#c.GFP
        local dib = r(estimate)
        local dise = r(se)
        local dip = r(p)
        local diwp = .
        if $has_boottest {
            capture noisily boottest 1.pilot_carrier#c.`x'#c.GFP, ///
                cluster(city_id) reps(9999) seed(20260809) nograph
            if _rc == 0 local diwp = r(p)
        }

        post `nipost' ("`y'") ("`x'") ///
            (`fb') (`fse') (`fp') (`fn') (`fc') ///
            (`cb') (`cse') (`cp') (`cwp') (`cn') (`cc') ///
            (`db') (`dse') (`dp') (`dwp') ///
            (`fib') (`fise') (`fip') ///
            (`cib') (`cise') (`cip') (`ciwp') ///
            (`dib') (`dise') (`dip') (`diwp')
    }
}
postclose `nipost'

use "$out/GF去财政投入_GML_SBM重点城市验证_完整精度.dta", clear
format full_GF_b full_GF_se full_GF_p ///
    carrier_GF_b carrier_GF_se carrier_GF_p carrier_GF_wild_p ///
    difference_GF_b difference_GF_se difference_GF_p difference_GF_wild_p ///
    full_GFxGFP_b full_GFxGFP_se full_GFxGFP_p ///
    carrier_GFxGFP_b carrier_GFxGFP_se carrier_GFxGFP_p ///
    carrier_GFxGFP_wild_p difference_GFxGFP_b difference_GFxGFP_se ///
    difference_GFxGFP_p difference_GFxGFP_wild_p %12.4f
format full_GF_N full_GF_cities carrier_GF_N carrier_GF_cities %12.0f
sort outcome GF_version
export delimited using ///
    "$out/GF去财政投入_GML_SBM重点城市验证_四位小数.csv", replace datafmt

/*---------------- 10. 剔除2022基期的端点跳变敏感性 -------------------*/
display as result _n "===== 10. GML剔除base Year=2022的10城端点敏感性 ====="
display as text "该检验只诊断2022→2023能耗/端点跳变，不作为结果筛选依据。"

use "$data", clear
capture drop city_id
capture label drop city_id
egen long city_id = group(Provname Cityname), label
xtset city_id Year
generate byte pilot_carrier = 0
replace pilot_carrier = 1 if Provname == "浙江" & inlist(Cityname, "湖州市", "衢州市")
replace pilot_carrier = 1 if Provname == "广东" & Cityname == "广州市"
replace pilot_carrier = 1 if Provname == "新疆" & Cityname == "克拉玛依市"
replace pilot_carrier = 1 if Provname == "重庆" & Cityname == "重庆市"
replace pilot_carrier = 1 if Provname == "江西" & inlist(Cityname, "南昌市", "九江市")
replace pilot_carrier = 1 if Provname == "贵州" & inlist(Cityname, "贵阳市", "安顺市")
replace pilot_carrier = 1 if Provname == "甘肃" & Cityname == "兰州市"
merge 1:1 Provname Cityname Year using `gf_construct', keep(master match) nogen

tempname endpointpost
postfile `endpointpost' str32 GF_version double GF_b GF_se GF_p GF_wild_p ///
    GFxGFP_b GFxGFP_se GFxGFP_p GFxGFP_wild_p N cities year_min year_max ///
    using "$out/GML重点城市_剔除2022基期诊断_完整精度.dta", replace

foreach x in GF GF_noInvest_eps0001 {
    quietly xtreg LCT_GML_f1 `x' $controls i.Year ///
        if pilot_carrier == 1 & Year != 2022, fe vce(cluster city_id)
    local b = _b[`x']
    local se = _se[`x']
    local df = e(df_r)
    local p = 2 * ttail(`df', abs(`b' / `se'))
    local wp = .
    if $has_boottest {
        capture noisily boottest `x', cluster(city_id) reps(9999) ///
            seed(20260809) nograph
        if _rc == 0 local wp = r(p)
    }

    quietly xtreg LCT_GML_f1 c.`x'##c.GFP $controls i.Year ///
        if pilot_carrier == 1 & Year != 2022, fe vce(cluster city_id)
    local ib = _b[c.`x'#c.GFP]
    local ise = _se[c.`x'#c.GFP]
    local idf = e(df_r)
    local ip = 2 * ttail(`idf', abs(`ib' / `ise'))
    local iwp = .
    local n = e(N)
    local c = e(N_g)
    quietly summarize Year if e(sample), meanonly
    local ymin = r(min)
    local ymax = r(max)
    if $has_boottest {
        capture noisily boottest c.`x'#c.GFP, cluster(city_id) reps(9999) ///
            seed(20260809) nograph
        if _rc == 0 local iwp = r(p)
    }
    post `endpointpost' ("`x'") (`b') (`se') (`p') (`wp') ///
        (`ib') (`ise') (`ip') (`iwp') (`n') (`c') (`ymin') (`ymax')
}
postclose `endpointpost'

use "$out/GML重点城市_剔除2022基期诊断_完整精度.dta", clear
format GF_b GF_se GF_p GF_wild_p GFxGFP_b GFxGFP_se GFxGFP_p ///
    GFxGFP_wild_p %12.4f
format N cities year_min year_max %12.0f
export delimited using "$out/GML重点城市_剔除2022基期诊断_四位小数.csv", ///
    replace datafmt

display as result _n "===== 多口径试验区承载城市验证完成 ====="
display as result "结果目录：$out"
log close
