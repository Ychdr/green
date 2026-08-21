/*=============================================================================
  最终非GML动态LCT：绿色金融改革创新试验区承载城市代理实证

  输入只使用全样本测算do生成的最终DTA；本文件不重新计算任何LCT公式。

  主结果变量（事前固定）：
    - LCEE未来1/3/5年年化对数增长；
    - 实值碳生产率未来1/3年年化对数增长；
    - CO2未来1/3年年化绝对减排速度。
  其余最终面板中的LCEE绝对变化/CAGR、CP增长率、脱钩等完整保留为敏感性。

  组别口径：
    1. 10城“试验区承载城市代理”为主：湖州、衢州、广州、克拉玛依、
       南昌、九江、贵阳、安顺、兰州、重庆；
    2. 5个政策文件直接点名城市仅作映射敏感性：湖州、衢州、广州、
       克拉玛依、重庆。5簇精确wild检验的p值分辨率极低，不作主推断。

  回归口径：
    - 冻结四指标GF为主，GF×GFP同时包含两个主项；
    - 城市固定效应、基期年份固定效应、城市聚类稳健标准误；
    - LCEE与CO2结果使用原八项控制；CP结果剔除GDP_growth，避免因变量
      已含实际GDP变化时机械控制GDP增长；
    - 正式差异模型加入组别×年份FE和组别×全部适用控制变量斜率，
      使正式模型的两组系数与分组回归在控制结构上可比；
    - 10城子样本补充全部2^10个Rademacher符号组合，正式差异补充Webb
      权重wild cluster bootstrap；常规与wild p不作为两个独立假设计数。

  解释边界：
    - 该组不是官方统一公布的“绿色金融重点城市”名单；
    - 新区到地级市的映射有空间错配，不能解释为试验区政策DID；
    - 单组显著不等于组间差异显著，不按结果修改名单或时间窗口。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

global project "/Users/feiyang/Desktop/实证研究"
global data "$project/非GML动态LCT实证结果/非GML动态LCT_测算与实证面板.dta"
global out  "$project/非GML动态LCT_重点城市代理结果"
capture mkdir "$out"

capture log close _all
log using "$out/实证_最终非GML_LCT_试验区承载城市代理.log", replace text

global controls_full8 "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"
global controls_nogdp "lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

global primary_lcee "LCT_LCEE_log1 LCT_LCEE_log3 LCT_LCEE_log5"
global primary_cp   "LCT_CP1_log LCT_CP3_annlog"
global primary_co2  "LCT_CO2_1 LCT_CO2_3"
global primary_outcomes "$primary_lcee $primary_cp $primary_co2"

global sensitivity_outcomes "LCT_LCEE_d1 LCT_LCEE_d3 LCT_LCEE_d5 LCT_LCEE_cagr1 LCT_LCEE_cagr3 LCT_LCEE_cagr5 LCT_LCEE_log3_nonoverlap LCT_CP1_rg LCT_CP3_cagr LCT_CP1_positive LCT_CP3_log_nonoverlap"
global audit_outcomes "LCT_CI_log1 LCT_CI_log3 LCT_CI_log5 LCT_CI_d1 LCT_CI_d3 LCT_CI_d5"
global diagnostic_outcomes "LCT_Tapio3_good LCT_AD3"
global all_outcomes "$primary_outcomes $sensitivity_outcomes $audit_outcomes $diagnostic_outcomes"

display as result "===== 1. 读取最终面板；不在本文件重算LCT ====="
confirm file "$data"
use "$data", clear
isid Provname Cityname Year
assert inrange(Year, 2012, 2023)

foreach v in GF GFP $controls_full8 $all_outcomes {
    confirm numeric variable `v'
}
confirm numeric variable LCEE_CI
quietly count if LCEE_CI == 0 & !missing(LCEE_CI)
if r(N) == 0 global ci_focus_outcomes "LCT_CI_log1 LCT_CI_log3 LCT_CI_log5"
else global ci_focus_outcomes "LCT_CI_d1 LCT_CI_d3 LCT_CI_d5"
display as text "碳纳入NDDF质量敏感性焦点 = $ci_focus_outcomes"
assert inrange(GF, 0, 1) if !missing(GF)
assert GFP >= 0 if !missing(GFP)

* 可选无财政投入GF只作primary敏感性，绝不替换冻结四指标GF。
local noinvest ""
foreach cand in GF_noInvest_eps001 GF_noInvest_e001 GF_noInvest {
    capture confirm numeric variable `cand'
    if !_rc & "`noinvest'" == "" local noinvest "`cand'"
}
global noinvest_var "`noinvest'"
display as text "无财政投入GF可选变量 = $noinvest_var"

capture drop city_id
capture label drop city_id
egen long city_id = group(Provname Cityname), label
xtset city_id Year

egen byte __citytag = tag(city_id)
quietly count if __citytag
assert r(N) == 282
drop __citytag

* 最终面板窗口验收：末端不补值。
foreach y in LCT_LCEE_log1 LCT_CP1_log LCT_CO2_1 {
    assert missing(`y') if Year > 2022
    quietly summarize Year if !missing(`y'), meanonly
    assert r(min) == 2012 & r(max) == 2022
}
foreach y in LCT_LCEE_log3 LCT_CP3_annlog LCT_CO2_3 {
    assert missing(`y') if Year > 2020
    quietly summarize Year if !missing(`y'), meanonly
    assert r(min) == 2012 & r(max) == 2020
}
assert missing(LCT_LCEE_log5) if Year > 2018
quietly summarize Year if !missing(LCT_LCEE_log5), meanonly
assert r(min) == 2012 & r(max) == 2018

/*---------------- 2. 冻结名单与政策来源映射 -------------------------*/
display as result _n "===== 2. 试验区承载城市代理映射 ====="

generate byte pilot_carrier = 0
replace pilot_carrier = 1 if Provname == "浙江" & inlist(Cityname, "湖州市", "衢州市")
replace pilot_carrier = 1 if Provname == "广东" & Cityname == "广州市"
replace pilot_carrier = 1 if Provname == "新疆" & Cityname == "克拉玛依市"
replace pilot_carrier = 1 if Provname == "江西" & inlist(Cityname, "南昌市", "九江市")
replace pilot_carrier = 1 if Provname == "贵州" & inlist(Cityname, "贵阳市", "安顺市")
replace pilot_carrier = 1 if Provname == "甘肃" & Cityname == "兰州市"
replace pilot_carrier = 1 if Provname == "重庆" & Cityname == "重庆市"

generate byte pilot_direct = 0
replace pilot_direct = 1 if Provname == "浙江" & inlist(Cityname, "湖州市", "衢州市")
replace pilot_direct = 1 if Provname == "广东" & Cityname == "广州市"
replace pilot_direct = 1 if Provname == "新疆" & Cityname == "克拉玛依市"
replace pilot_direct = 1 if Provname == "重庆" & Cityname == "重庆市"
assert pilot_direct <= pilot_carrier

generate int policy_year = .
replace policy_year = 2017 if pilot_carrier & !inlist(Cityname, "兰州市", "重庆市")
replace policy_year = 2019 if Provname == "甘肃" & Cityname == "兰州市"
replace policy_year = 2022 if Provname == "重庆" & Cityname == "重庆市"

generate str80 policy_area = ""
replace policy_area = "湖州、衢州试验区" if Provname == "浙江" & pilot_carrier
replace policy_area = "广州试验区（花都区为核心）" if Provname == "广东" & pilot_carrier
replace policy_area = "新疆三地试验区" if Provname == "新疆" & pilot_carrier
replace policy_area = "赣江新区试验区" if Provname == "江西" & pilot_carrier
replace policy_area = "贵安新区试验区" if Provname == "贵州" & pilot_carrier
replace policy_area = "兰州新区试验区" if Provname == "甘肃" & pilot_carrier
replace policy_area = "重庆全域试验区" if Provname == "重庆" & pilot_carrier

generate str80 mapping_type = "非承载城市"
replace mapping_type = "政策文件直接点名城市" if pilot_direct
replace mapping_type = "新区映射至所在地级市" if pilot_carrier & !pilot_direct

egen byte __citytag = tag(city_id)
quietly count if __citytag & pilot_carrier
assert r(N) == 10
quietly count if __citytag & pilot_direct
assert r(N) == 5
quietly count if __citytag & !pilot_carrier
assert r(N) == 272
drop __citytag

preserve
    keep Provname Cityname city_id pilot_carrier pilot_direct policy_year policy_area mapping_type
    duplicates drop
    sort pilot_carrier pilot_direct policy_year Provname Cityname
    export delimited using "$out/试验区承载城市代理_样本映射.csv", replace datafmt
restore

preserve
    clear
    input str20 policy_batch int policy_year str80 official_area str80 panel_mapping ///
        byte in_panel str100 mapping_type str244 source_url
    "首批" 2017 "浙江湖州市、衢州市" "湖州市；衢州市" 1 "政策文件直接点名城市" "https://www.pbc.gov.cn/zhengwugongkai/4081330/4081344/4081419/4081727/2025080819055455435/2019013016275933115.pdf"
    "首批" 2017 "广东广州市" "广州市" 1 "花都区核心向广州市映射" "https://jrjgj.gz.gov.cn/zwgk/xxgk/zcjd/content/post_2793938.html"
    "首批" 2017 "江西赣江新区" "南昌市；九江市" 1 "新区映射至所在地级市" "https://www.pbc.gov.cn/goutongjiaoliu/113456/113469/2025092212551548793/index.html"
    "首批" 2017 "贵州贵安新区" "贵阳市；安顺市" 1 "新区映射至所在地级市" "https://www.pbc.gov.cn/zhengwugongkai/4081330/4081344/4081419/4081727/2025080819055410441/2017122910482249278.pdf"
    "首批" 2017 "新疆哈密市" "" 0 "当前282城面板缺失" "https://www.klmy.gov.cn/klmys/c100022/201708/f7794bfdcf9c453e868d2d1436330642.shtml"
    "首批" 2017 "新疆昌吉州" "" 0 "当前282城面板缺失" "https://www.klmy.gov.cn/klmys/c100022/201708/f7794bfdcf9c453e868d2d1436330642.shtml"
    "首批" 2017 "新疆克拉玛依市" "克拉玛依市" 1 "政策文件直接点名城市" "https://www.klmy.gov.cn/klmys/c100022/201708/f7794bfdcf9c453e868d2d1436330642.shtml"
    "第二批" 2019 "甘肃兰州新区" "兰州市" 1 "新区映射至所在地级市" "https://wuhan.pbc.gov.cn/chubanwu/114566/114579/4356048/4356317/2021100915434413422.pdf"
    "第三批" 2022 "重庆市" "重庆市" 1 "全域覆盖直辖市" "https://www.pbc.gov.cn/zhengwugongkai/4081330/4406346/4693549/4642448/index.html"
    end
    generate str200 scope_note = ""
    replace scope_note = "试验区以花都区为核心，映射到全市存在空间错配" if official_area == "广东广州市"
    replace scope_note = "政策原始单元为新区，地级市代理不能视为同一空间边界" if ///
        inlist(official_area, "江西赣江新区", "贵州贵安新区", "甘肃兰州新区")
    replace scope_note = "官方政策对象存在，但不在当前实证面板" if !in_panel
    export delimited using "$out/试验区政策对象与样本覆盖.csv", replace datafmt
restore

capture which boottest
global has_boottest = (_rc == 0)
display as text "boottest可用 = " $has_boottest

/*---------------- 3. 元数据与分组估计辅助程序 -----------------------*/
capture program drop outcome_meta
program define outcome_meta, rclass
    args y
    local family "诊断"
    local role "diagnostic"
    local ctrlset "full8"
    if strpos("`y'", "LCT_LCEE_") == 1 {
        local family "LCEE状态变化"
        local role "sensitivity"
    }
    if strpos("`y'", "LCT_CP") == 1 {
        local family "碳生产率变化"
        local role "sensitivity"
        local ctrlset "nogdp"
    }
    if strpos("`y'", "LCT_CI_") == 1 {
        local family "碳纳入NDDF变化"
        local role "audit_sensitivity"
        local ctrlset "full8"
        if strpos(" $ci_focus_outcomes ", " `y' ") local role "audit_focus"
    }
    if strpos("`y'", "LCT_CO2_") == 1 {
        local family "绝对减排"
        local role "primary"
    }
    if inlist("`y'", "LCT_Tapio3_good", "LCT_AD3") {
        local family "脱钩诊断"
        local role "diagnostic"
        local ctrlset "nogdp"
    }
    if inlist("`y'", "LCT_LCEE_log1", "LCT_LCEE_log3", ///
        "LCT_LCEE_log5", "LCT_CP1_log", "LCT_CP3_annlog") local role "primary"
    return local family "`family'"
    return local role "`role'"
    return local ctrlset "`ctrlset'"
end

capture program drop run_group_model
program define run_group_model, rclass
    args y x groupvar g type ctrlset enumreps
    local controls "$controls_full8"
    if "`ctrlset'" == "nogdp" local controls "$controls_nogdp"
    if "`type'" == "main" {
        quietly xtreg `y' `x' `controls' i.Year if `groupvar' == `g', ///
            fe vce(cluster city_id)
        local term "`x'"
    }
    else {
        quietly xtreg `y' c.`x'##c.GFP `controls' i.Year ///
            if `groupvar' == `g', fe vce(cluster city_id)
        local term "c.`x'#c.GFP"
    }
    local b = _b[`term']
    local se = _se[`term']
    local df = e(df_r)
    local p = 2 * ttail(`df', abs(`b' / `se'))
    local tc = invttail(`df', .025)
    local lb = `b' - `tc' * `se'
    local ub = `b' + `tc' * `se'
    local n = e(N)
    local cities = e(N_g)
    local r2w = e(r2_w)
    local wp = .
    if `enumreps' > 0 & $has_boottest {
        capture noisily boottest `term', cluster(city_id) ///
            reps(`enumreps') seed(20260811) weighttype(rademacher) nograph noci
        if _rc == 0 local wp = r(p)
    }
    return scalar b = `b'
    return scalar se = `se'
    return scalar p = `p'
    return scalar lb = `lb'
    return scalar ub = `ub'
    return scalar N = `n'
    return scalar cities = `cities'
    return scalar r2w = `r2w'
    return local term "`term'"
    return scalar p_wild = `wp'
end

/*---------------- 4. 分组回归与5城映射敏感性 ------------------------*/
display as result _n "===== 4. 10城主分组与5城映射敏感性 ====="

tempname grouppost
postfile `grouppost' str32 outcome str32 family str24 role str16 gf_version ///
    str32 xvar str20 group_definition byte group_code str60 group_label ///
    str20 model str32 term str40 controls_spec ///
    double coefficient std_error p_value ci_low ci_high p_wild_exact ///
    N cities r2_within using "$out/重点城市分组回归_完整精度.dta", replace

local xversions "GF"
if "$noinvest_var" != "" local xversions "GF $noinvest_var"

foreach x of local xversions {
    local gfver "frozen4"
    local ylist "$all_outcomes"
    if "`x'" != "GF" {
        local gfver "noInvest_e001"
        local ylist "$primary_outcomes"
    }
    foreach y of local ylist {
        quietly outcome_meta `y'
        local family "`r(family)'"
        local role "`r(role)'"
        local ctrlset "`r(ctrlset)'"
        local ctrllabel = cond("`ctrlset'" == "nogdp", "7 controls; no GDP_growth", "full 8 controls")

        foreach g in 0 1 {
            local glabel = cond(`g' == 1, "10城试验区承载城市代理", "272城非承载城市")
            local enum = cond(`g' == 1, 2000, 0)
            foreach typ in main moderation {
                quietly run_group_model `y' `x' pilot_carrier `g' `typ' `ctrlset' `enum'
                local model = cond("`typ'" == "main", "M3", "MOD3")
                local termlabel = cond("`typ'" == "main", "GF", "GFxGFP")
                post `grouppost' ("`y'") ("`family'") ("`role'") ("`gfver'") ///
                    ("`x'") ("carrier10") (`g') ("`glabel'") ("`model'") ///
                    ("`termlabel'") ("`ctrllabel'") ///
                    (r(b)) (r(se)) (r(p)) (r(lb)) (r(ub)) (r(p_wild)) ///
                    (r(N)) (r(cities)) (r(r2w))
            }
        }

        * 5个直接点名城市：仅冻结GF、primary结果、组内描述和精确wild。
        if "`x'" == "GF" & "`role'" == "primary" {
            foreach typ in main moderation {
                quietly run_group_model `y' `x' pilot_direct 1 `typ' `ctrlset' 100
                local model = cond("`typ'" == "main", "M3", "MOD3")
                local termlabel = cond("`typ'" == "main", "GF", "GFxGFP")
                post `grouppost' ("`y'") ("`family'") ("mapping_sensitivity") ///
                    ("`gfver'") ("`x'") ("direct5") (1) ///
                    ("5个政策文件直接点名城市") ("`model'") ///
                    ("`termlabel'") ("`ctrllabel'") ///
                    (r(b)) (r(se)) (r(p)) (r(lb)) (r(ub)) (r(p_wild)) ///
                    (r(N)) (r(cities)) (r(r2w))
            }
        }
    }
}
postclose `grouppost'

/*---------------- 5. 正式组间斜率差异 -------------------------------*/
display as result _n "===== 5. 正式差异：组别×年份、组别×控制变量 ====="

tempname diffpost
postfile `diffpost' str32 outcome str32 family str24 role str16 gf_version ///
    str32 xvar str20 model str16 term str32 estimand str40 controls_spec ///
    double coefficient std_error p_value ci_low ci_high p_wild_webb ///
    N cities r2_within using "$out/重点城市正式组间检验_完整精度.dta", replace

foreach x of local xversions {
    local gfver "frozen4"
    local ylist "$all_outcomes"
    if "`x'" != "GF" {
        local gfver "noInvest_e001"
        local ylist "$primary_outcomes"
    }
    foreach y of local ylist {
        quietly outcome_meta `y'
        local family "`r(family)'"
        local role "`r(role)'"
        local ctrlset "`r(ctrlset)'"
        local controls "$controls_full8"
        local ctrllabel "full 8 controls"
        if "`ctrlset'" == "nogdp" {
            local controls "$controls_nogdp"
            local ctrllabel "7 controls; no GDP_growth"
        }

        * GF斜率：控制变量与年份效应均允许两组不同。
        quietly xtreg `y' c.`x'##ib0.pilot_carrier `controls' i.Year ///
            ib0.pilot_carrier#i.Year ib0.pilot_carrier#c.(`controls'), ///
            fe vce(cluster city_id)
        local n = e(N)
        local c = e(N_g)
        local r2 = e(r2_w)

        quietly lincom `x'
        post `diffpost' ("`y'") ("`family'") ("`role'") ("`gfver'") ///
            ("`x'") ("M3") ("GF") ("非承载城市斜率") ("`ctrllabel'") ///
            (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) (.) ///
            (`n') (`c') (`r2')

        quietly lincom `x' + 1.pilot_carrier#c.`x'
        local b = r(estimate)
        local se = r(se)
        local p = r(p)
        local lo = r(lb)
        local hi = r(ub)
        local wp = .
        if $has_boottest {
            capture noisily boottest `x' + 1.pilot_carrier#c.`x'=0, ///
                cluster(city_id) reps(9999) seed(20260811) ///
                weighttype(webb) nograph noci
            if _rc == 0 local wp = r(p)
        }
        post `diffpost' ("`y'") ("`family'") ("`role'") ("`gfver'") ///
            ("`x'") ("M3") ("GF") ("承载城市代理斜率") ("`ctrllabel'") ///
            (`b') (`se') (`p') (`lo') (`hi') (`wp') (`n') (`c') (`r2')

        quietly lincom 1.pilot_carrier#c.`x'
        local b = r(estimate)
        local se = r(se)
        local p = r(p)
        local lo = r(lb)
        local hi = r(ub)
        local wp = .
        if $has_boottest {
            capture noisily boottest 1.pilot_carrier#c.`x', ///
                cluster(city_id) reps(9999) seed(20260811) ///
                weighttype(webb) nograph noci
            if _rc == 0 local wp = r(p)
        }
        post `diffpost' ("`y'") ("`family'") ("`role'") ("`gfver'") ///
            ("`x'") ("M3") ("GF") ("承载-非承载斜率差") ("`ctrllabel'") ///
            (`b') (`se') (`p') (`lo') (`hi') (`wp') (`n') (`c') (`r2')

        * GF×GFP斜率：三重交互；同样允许两组控制变量与年份效应不同。
        quietly xtreg `y' ib0.pilot_carrier##c.`x'##c.GFP `controls' i.Year ///
            ib0.pilot_carrier#i.Year ib0.pilot_carrier#c.(`controls'), ///
            fe vce(cluster city_id)
        local n = e(N)
        local c = e(N_g)
        local r2 = e(r2_w)

        quietly lincom c.`x'#c.GFP
        post `diffpost' ("`y'") ("`family'") ("`role'") ("`gfver'") ///
            ("`x'") ("MOD3") ("GFxGFP") ("非承载城市斜率") ("`ctrllabel'") ///
            (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) (.) ///
            (`n') (`c') (`r2')

        quietly lincom c.`x'#c.GFP + 1.pilot_carrier#c.`x'#c.GFP
        local b = r(estimate)
        local se = r(se)
        local p = r(p)
        local lo = r(lb)
        local hi = r(ub)
        local wp = .
        if $has_boottest {
            capture noisily boottest c.`x'#c.GFP + ///
                1.pilot_carrier#c.`x'#c.GFP=0, cluster(city_id) ///
                reps(9999) seed(20260811) weighttype(webb) nograph noci
            if _rc == 0 local wp = r(p)
        }
        post `diffpost' ("`y'") ("`family'") ("`role'") ("`gfver'") ///
            ("`x'") ("MOD3") ("GFxGFP") ("承载城市代理斜率") ("`ctrllabel'") ///
            (`b') (`se') (`p') (`lo') (`hi') (`wp') (`n') (`c') (`r2')

        quietly lincom 1.pilot_carrier#c.`x'#c.GFP
        local b = r(estimate)
        local se = r(se)
        local p = r(p)
        local lo = r(lb)
        local hi = r(ub)
        local wp = .
        if $has_boottest {
            capture noisily boottest 1.pilot_carrier#c.`x'#c.GFP, ///
                cluster(city_id) reps(9999) seed(20260811) ///
                weighttype(webb) nograph noci
            if _rc == 0 local wp = r(p)
        }
        post `diffpost' ("`y'") ("`family'") ("`role'") ("`gfver'") ///
            ("`x'") ("MOD3") ("GFxGFP") ("承载-非承载斜率差") ("`ctrllabel'") ///
            (`b') (`se') (`p') (`lo') (`hi') (`wp') (`n') (`c') (`r2')
    }
}
postclose `diffpost'

/*---------------- 6. Primary BH：常规p为校正对象 --------------------*/
display as result _n "===== 6. Primary BH校正 ====="

use "$out/重点城市分组回归_完整精度.dta", clear
generate double q_bh = .
generate long result_id = _n
preserve
    keep if role == "primary" & group_definition == "carrier10"
    sort gf_version group_code term p_value
    by gf_version group_code term: generate int __rank = _n
    by gf_version group_code term: generate int __m = _N
    generate double __q = min(1, p_value * __m / __rank)
    gsort gf_version group_code term -__rank
    by gf_version group_code term: replace __q = min(__q, __q[_n-1]) if _n > 1
    keep result_id __q
    rename __q q_primary
    tempfile groupq
    save `groupq', replace
restore
merge 1:1 result_id using `groupq', nogen
replace q_bh = q_primary if !missing(q_primary)
drop q_primary result_id
sort gf_version group_definition outcome model group_code term
save "$out/重点城市分组回归_完整精度.dta", replace

preserve
    keep if role == "primary"
    format coefficient std_error p_value ci_low ci_high p_wild_exact q_bh r2_within %12.4f
    format N cities %12.0f
    export delimited using "$out/重点城市primary_分组回归_四位小数.csv", replace datafmt
restore
format coefficient std_error p_value ci_low ci_high p_wild_exact q_bh r2_within %12.4f
format N cities %12.0f
export delimited using "$out/重点城市分组回归_全部口径_四位小数.csv", replace datafmt

use "$out/重点城市正式组间检验_完整精度.dta", clear
generate double q_bh = .
generate long result_id = _n
preserve
    keep if role == "primary"
    sort gf_version estimand term p_value
    by gf_version estimand term: generate int __rank = _n
    by gf_version estimand term: generate int __m = _N
    generate double __q = min(1, p_value * __m / __rank)
    gsort gf_version estimand term -__rank
    by gf_version estimand term: replace __q = min(__q, __q[_n-1]) if _n > 1
    keep result_id __q
    rename __q q_primary
    tempfile diffq
    save `diffq', replace
restore
merge 1:1 result_id using `diffq', nogen
replace q_bh = q_primary if !missing(q_primary)
drop q_primary result_id
sort gf_version outcome model estimand term
save "$out/重点城市正式组间检验_完整精度.dta", replace

preserve
    keep if role == "primary"
    format coefficient std_error p_value ci_low ci_high p_wild_webb q_bh r2_within %12.4f
    format N cities %12.0f
    export delimited using "$out/重点城市primary_正式组间检验_四位小数.csv", replace datafmt
restore
format coefficient std_error p_value ci_low ci_high p_wild_webb q_bh r2_within %12.4f
format N cities %12.0f
export delimited using "$out/重点城市正式组间检验_全部口径_四位小数.csv", replace datafmt

/*---------------- 7. 样本与窗口核验 ---------------------------------*/
use "$data", clear
capture drop city_id
capture label drop city_id
egen long city_id = group(Provname Cityname), label
generate byte pilot_carrier = 0
replace pilot_carrier = 1 if Provname == "浙江" & inlist(Cityname, "湖州市", "衢州市")
replace pilot_carrier = 1 if Provname == "广东" & Cityname == "广州市"
replace pilot_carrier = 1 if Provname == "新疆" & Cityname == "克拉玛依市"
replace pilot_carrier = 1 if Provname == "江西" & inlist(Cityname, "南昌市", "九江市")
replace pilot_carrier = 1 if Provname == "贵州" & inlist(Cityname, "贵阳市", "安顺市")
replace pilot_carrier = 1 if Provname == "甘肃" & Cityname == "兰州市"
replace pilot_carrier = 1 if Provname == "重庆" & Cityname == "重庆市"

tempname samplepost
postfile `samplepost' str32 outcome str24 role byte group_code ///
    double N cities year_min year_max using "$out/重点城市样本窗口核验_完整精度.dta", replace
foreach y of global all_outcomes {
    quietly outcome_meta `y'
    local role "`r(role)'"
    local ctrlset "`r(ctrlset)'"
    local controls "$controls_full8"
    if "`ctrlset'" == "nogdp" local controls "$controls_nogdp"
    foreach g in 0 1 {
        generate byte __use = pilot_carrier == `g' & !missing(`y', GF, GFP)
        markout __use `controls'
        quietly count if __use
        local n = r(N)
        egen byte __tag = tag(city_id) if __use
        quietly count if __tag
        local c = r(N)
        drop __tag
        quietly summarize Year if __use, meanonly
        post `samplepost' ("`y'") ("`role'") (`g') (`n') (`c') (r(min)) (r(max))
        drop __use
    }
}
postclose `samplepost'
use "$out/重点城市样本窗口核验_完整精度.dta", clear
format N cities year_min year_max %12.0f
sort outcome group_code
export delimited using "$out/重点城市样本窗口核验_四位小数.csv", replace datafmt

/*---------------- 8. 精简论文可读RTF：冻结GF的7个primary ----------*/
use "$data", clear
capture drop city_id
capture label drop city_id
egen long city_id = group(Provname Cityname), label
xtset city_id Year
generate byte pilot_carrier = 0
replace pilot_carrier = 1 if Provname == "浙江" & inlist(Cityname, "湖州市", "衢州市")
replace pilot_carrier = 1 if Provname == "广东" & Cityname == "广州市"
replace pilot_carrier = 1 if Provname == "新疆" & Cityname == "克拉玛依市"
replace pilot_carrier = 1 if Provname == "江西" & inlist(Cityname, "南昌市", "九江市")
replace pilot_carrier = 1 if Provname == "贵州" & inlist(Cityname, "贵阳市", "安顺市")
replace pilot_carrier = 1 if Provname == "甘肃" & Cityname == "兰州市"
replace pilot_carrier = 1 if Provname == "重庆" & Cityname == "重庆市"

foreach y of global primary_outcomes {
    quietly outcome_meta `y'
    local controls "$controls_full8"
    if "`r(ctrlset)'" == "nogdp" local controls "$controls_nogdp"
    eststo clear
    quietly xtreg `y' GF `controls' i.Year if pilot_carrier == 0, fe vce(cluster city_id)
    eststo Non_M3
    quietly xtreg `y' GF `controls' i.Year if pilot_carrier == 1, fe vce(cluster city_id)
    eststo Carrier_M3
    quietly xtreg `y' c.GF##c.GFP `controls' i.Year if pilot_carrier == 0, fe vce(cluster city_id)
    eststo Non_MOD3
    quietly xtreg `y' c.GF##c.GFP `controls' i.Year if pilot_carrier == 1, fe vce(cluster city_id)
    eststo Carrier_MOD3
    esttab Non_M3 Carrier_M3 Non_MOD3 Carrier_MOD3 ///
        using "$out/重点城市primary_`y'.rtf", replace ///
        cells("b(star fmt(4)) se(par fmt(4)) p(fmt(4))") ///
        star(* 0.10 ** 0.05 *** 0.01) keep(GF GFP c.GF#c.GFP) ///
        stats(N N_g r2_w, fmt(0 0 4) labels("Observations" "Cities" "Within R2")) ///
        mtitles("Non-carrier M3" "Carrier M3" "Non-carrier MOD3" "Carrier MOD3") ///
        title("GF、GF×GFP与`y'：10城试验区承载城市代理") ///
        addnotes("城市与年份固定效应；城市聚类稳健标准误" ///
                 "10城常规p值仅作描述；精确wild及正式组间差异见CSV" ///
                 "承载城市为城市级代理，不是官方重点城市名单") ///
        compress nogaps
}

display as result _n "完成：$out"
display as text "10城为主代理；5城仅作映射敏感性；正式模型含组别×年份及组别×控制变量。"
log close
