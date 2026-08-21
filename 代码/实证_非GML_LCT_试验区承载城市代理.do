/*=============================================================================
  非GML经济低碳转型：绿色金融改革创新试验区承载城市代理实证

  研究目的：
    1. 对非GML的状态、1/3/5年碳生产率进程、脱钩及碳—能源联合
       生产率口径，分别估计试验区承载城市代理组与非承载城市组；
    2. 冻结使用既有四指标GF（包含GreenInvest），估计GF主效应及
       GF×GFP调节效应；
    3. 在全样本中正式检验两组GF斜率、GF×GFP斜率是否不同，并允许
       两组具有不同年份冲击；
    4. 对仅10个城市的承载组补充Rademacher完全枚举wild cluster检验，
       对全样本组间差异补充Webb权重wild cluster bootstrap。

  口径边界：
    - 本文不存在官方统一发布的“绿色金融重点城市”名单。本文件使用
      “国家级绿色金融改革创新试验区承载城市的城市级代理”。
    - 2017年政策原始对象为五省（区）八地；当前282城面板没有哈密市、
      昌吉州。赣江新区、贵安新区、兰州新区及广州花都区与地级市数据
      边界不完全一致，故不能把本组回归解释为政策DID。
    - 承载组仅10城。常规城市聚类渐近p值、完全枚举p值和Webb p值均应
      谨慎使用；单组显著不等于组间系数显著。
    - 所有预设非GML口径完整报告，不按系数符号或显著性调整城市名单、
      时间窗口或结果变量。
    - LCEE变化口径沿用原八项控制变量。碳生产率/碳—能源生产率口径的
      概念一致主规格剔除GDP_growth，避免因变量已含实际GDP变化时机械
      控制GDP增长；既有八控结果只作为与原论文的可比规格。

  数据来源：
    /Users/feiyang/Desktop/实证研究/LCT多口径重构与回归结果/
      实证面板_多口径LCT_GF_GFP.dta

  输出目录：
    /Users/feiyang/Desktop/实证研究/LCT非GML_试验区承载城市代理结果/

  所有可读表保留4位小数；DTA保留完整精度。本文件不覆盖既有代码结果。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

global project "/Users/feiyang/Desktop/实证研究"
global data "$project/LCT多口径重构与回归结果/实证面板_多口径LCT_GF_GFP.dta"
global out  "$project/LCT非GML_试验区承载城市代理结果"
capture mkdir "$out"

capture log close _all
log using "$out/实证_非GML_LCT_试验区承载城市代理.log", replace text

global controls8 "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"
global controls_cp "lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"
global controls "$controls8"
global outcomes "LCT_LCEE_log1 LCT_LCEE_log3 LCT_LCEE_log5 LCT_LCEE_pct1 LCT_LCEE_pct3 LCT_LCEE_pct5 LCT_LCEE_abs1 LCT_LCEE_abs3 LCT_LCEE_abs5 LCT_state LCT_progress1 LCT_progress3 LCT_progress5 LCT_Tapio3_favorable LCT_AD3 LCT_CEP_state LCT_CEP_progress1 LCT_CEP_progress3 LCT_CEP_progress5"

display as result "===== 1. 导入、变量与主键核验 ====="
confirm file "$data"
use "$data", clear
isid Provname Cityname Year

foreach v in GF GFP LCEE $controls {
    confirm numeric variable `v'
}
assert inrange(GF, 0, 1) if !missing(GF)
assert GFP >= 0 if !missing(GFP)
assert LCEE > 0 if !missing(LCEE)

capture drop city_id
capture label drop city_id
egen long city_id = group(Provname Cityname), label
xtset city_id Year

* 前瞻对齐：基期t的GF解释t到t+h的LCEE变化；不跨越缺失年份。
foreach h in 1 3 5 {
    generate double LCT_LCEE_log`h' = ///
        (ln(F`h'.LCEE) - ln(LCEE)) / `h' if LCEE > 0 & F`h'.LCEE > 0
    generate double LCT_LCEE_pct`h' = ///
        100 * ((F`h'.LCEE / LCEE)^(1/`h') - 1) if LCEE > 0 & F`h'.LCEE > 0
    generate double LCT_LCEE_abs`h' = ///
        (F`h'.LCEE - LCEE) / `h' if !missing(LCEE, F`h'.LCEE)
    label variable LCT_LCEE_log`h' "LCEE未来`h'年年化对数增长"
    label variable LCT_LCEE_pct`h' "LCEE未来`h'年复合年增长率(%)"
    label variable LCT_LCEE_abs`h' "LCEE未来`h'年年均绝对增量"
    assert abs(LCT_LCEE_pct`h' - 100*(exp(LCT_LCEE_log`h')-1)) < 1e-10 ///
        if !missing(LCT_LCEE_log`h')
    local endyear = 2023 - `h'
    assert missing(LCT_LCEE_log`h', LCT_LCEE_pct`h', LCT_LCEE_abs`h') ///
        if Year > `endyear'
    quietly summarize Year if !missing(LCT_LCEE_log`h'), meanonly
    assert r(min) == 2012 & r(max) == `endyear'
}

foreach v of global outcomes {
    confirm numeric variable `v'
}

egen byte __citytag = tag(city_id)
quietly count if __citytag
assert r(N) == 282
drop __citytag

display as text "GF口径：输入面板中冻结的四指标GF，包含GreenInvest；本文件不重算GF。"

/*---------------- 2. 事前冻结的试验区承载城市代理 -------------------*/
display as result _n "===== 2. 试验区政策范围与城市级映射 ====="

generate byte pilot_carrier = 0
replace pilot_carrier = 1 if Provname == "浙江" & inlist(Cityname, "湖州市", "衢州市")
replace pilot_carrier = 1 if Provname == "广东" & Cityname == "广州市"
replace pilot_carrier = 1 if Provname == "新疆" & Cityname == "克拉玛依市"
replace pilot_carrier = 1 if Provname == "江西" & inlist(Cityname, "南昌市", "九江市")
replace pilot_carrier = 1 if Provname == "贵州" & inlist(Cityname, "贵阳市", "安顺市")
replace pilot_carrier = 1 if Provname == "甘肃" & Cityname == "兰州市"
replace pilot_carrier = 1 if Provname == "重庆" & Cityname == "重庆市"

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
replace mapping_type = "政策文件直接命名城市" if pilot_carrier & ///
    inlist(Cityname, "湖州市", "衢州市", "广州市", "克拉玛依市", "重庆市")
replace mapping_type = "新区映射至所在地级市" if pilot_carrier & ///
    inlist(Cityname, "南昌市", "九江市", "贵阳市", "安顺市", "兰州市")

label define carrier_lbl 0 "非承载城市" 1 "试验区承载城市代理"
label values pilot_carrier carrier_lbl
label variable pilot_carrier "绿色金融改革创新试验区承载城市（城市级代理）"

egen byte __citytag = tag(city_id)
quietly count if __citytag & pilot_carrier
assert r(N) == 10
quietly count if __citytag & !pilot_carrier
assert r(N) == 272
drop __citytag

display as result "试验区承载城市代理（固定10城）："
levelsof Cityname if pilot_carrier, clean

preserve
    keep Provname Cityname city_id pilot_carrier policy_year policy_area mapping_type
    duplicates drop
    sort pilot_carrier policy_year Provname Cityname
    export delimited using "$out/试验区承载城市代理_样本映射.csv", replace datafmt
restore

* 单列官方政策对象、样本覆盖和空间映射，不把缺失的哈密/昌吉静默替换。
preserve
    clear
    input str20 policy_batch int policy_year str80 official_area str80 panel_mapping ///
        byte in_panel str100 mapping_type str244 source_url
    "首批" 2017 "浙江湖州市、衢州市" "湖州市；衢州市" 1 "政策文件直接命名城市" "https://www.pbc.gov.cn/zhengwugongkai/4081330/4081344/4081419/4081727/2025080819055455435/2019013016275933115.pdf"
    "首批" 2017 "广东广州市" "广州市" 1 "花都区核心向广州市映射" "https://jrjgj.gz.gov.cn/zwgk/xxgk/zcjd/content/post_2793938.html"
    "首批" 2017 "江西赣江新区" "南昌市；九江市" 1 "新区映射至所在地级市" "https://www.pbc.gov.cn/goutongjiaoliu/113456/113469/2025092212551548793/index.html"
    "首批" 2017 "贵州贵安新区" "贵阳市；安顺市" 1 "新区映射至所在地级市" "https://www.pbc.gov.cn/zhengwugongkai/4081330/4081344/4081419/4081727/2025080819055410441/2017122910482249278.pdf"
    "首批" 2017 "新疆哈密市" "" 0 "当前282城面板缺失" "https://www.klmy.gov.cn/klmys/c100022/201708/f7794bfdcf9c453e868d2d1436330642.shtml"
    "首批" 2017 "新疆昌吉州" "" 0 "当前282城面板缺失" "https://www.klmy.gov.cn/klmys/c100022/201708/f7794bfdcf9c453e868d2d1436330642.shtml"
    "首批" 2017 "新疆克拉玛依市" "克拉玛依市" 1 "政策文件直接命名城市" "https://www.klmy.gov.cn/klmys/c100022/201708/f7794bfdcf9c453e868d2d1436330642.shtml"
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

/*---------------- 3. 承载/非承载城市分组回归 ------------------------*/
display as result _n "===== 3. 分组回归：城市FE、年份FE、城市聚类 ====="

tempname grouppost
postfile `grouppost' str32 outcome str40 outcome_class byte group_code ///
    str60 group_label str20 model str16 term ///
    double coefficient std_error p_value ci_low ci_high ///
    p_wild_enum N cities r2_within ///
    using "$out/重点城市分组回归_完整精度.dta", replace

foreach y of global outcomes {
    local yclass "动态进程"
    if inlist("`y'", "LCT_state", "LCT_CEP_state") local yclass "绩效状态"
    if inlist("`y'", "LCT_Tapio3_favorable", "LCT_AD3") local yclass "脱钩状态"
    if strpos("`y'", "LCT_LCEE_log") == 1 local yclass "LCEE年化对数增长"
    if strpos("`y'", "LCT_LCEE_pct") == 1 local yclass "LCEE年化百分比增长"
    if strpos("`y'", "LCT_LCEE_abs") == 1 local yclass "LCEE年化绝对增量"
    local ctrl "$controls_cp"
    local mainmodel "M3_concept7"
    local modmodel "MOD3_concept7"
    if strpos("`y'", "LCT_LCEE_") == 1 {
        local ctrl "$controls8"
        local mainmodel "M3_8ctrl"
        local modmodel "MOD3_8ctrl"
    }

    foreach g in 0 1 {
        local glabel = cond(`g' == 1, "试验区承载城市代理", "非承载城市")

        quietly xtreg `y' GF `ctrl' i.Year if pilot_carrier == `g', ///
            fe vce(cluster city_id)
        local b = _b[GF]
        local se = _se[GF]
        local df = e(df_r)
        local p = 2 * ttail(`df', abs(`b' / `se'))
        local tc = invttail(`df', .025)
        local lo = `b' - `tc' * `se'
        local hi = `b' + `tc' * `se'
        local n = e(N)
        local c = e(N_g)
        local r2 = e(r2_w)
        local wp = .
        if `g' == 1 & $has_boottest {
            * 10个城市：reps超过2^10，boottest自动枚举全部Rademacher抽样。
            capture noisily boottest GF, cluster(city_id) reps(2000) ///
                seed(20260811) weighttype(rademacher) nograph noci
            if _rc == 0 local wp = r(p)
        }
        post `grouppost' ("`y'") ("`yclass'") (`g') ("`glabel'") ///
            ("`mainmodel'") ("GF") (`b') (`se') (`p') (`lo') (`hi') (`wp') ///
            (`n') (`c') (`r2')

        quietly xtreg `y' c.GF##c.GFP `ctrl' i.Year ///
            if pilot_carrier == `g', fe vce(cluster city_id)
        local b = _b[c.GF#c.GFP]
        local se = _se[c.GF#c.GFP]
        local df = e(df_r)
        local p = 2 * ttail(`df', abs(`b' / `se'))
        local tc = invttail(`df', .025)
        local lo = `b' - `tc' * `se'
        local hi = `b' + `tc' * `se'
        local n = e(N)
        local c = e(N_g)
        local r2 = e(r2_w)
        local wp = .
        if `g' == 1 & $has_boottest {
            capture noisily boottest c.GF#c.GFP, cluster(city_id) reps(2000) ///
                seed(20260811) weighttype(rademacher) nograph noci
            if _rc == 0 local wp = r(p)
        }
        post `grouppost' ("`y'") ("`yclass'") (`g') ("`glabel'") ///
            ("`modmodel'") ("GFxGFP") (`b') (`se') (`p') (`lo') (`hi') (`wp') ///
            (`n') (`c') (`r2')
    }
}
postclose `grouppost'

/*---------------- 4. 全样本正式组间斜率差异 ------------------------*/
display as result _n "===== 4. 正式组间斜率差异：组别×年份FE ====="

tempname diffpost
postfile `diffpost' str32 outcome str40 outcome_class str20 model str16 term ///
    str28 estimand double coefficient std_error p_value ci_low ci_high ///
    p_wild_webb N cities r2_within ///
    using "$out/重点城市正式组间检验_完整精度.dta", replace

foreach y of global outcomes {
    local yclass "动态进程"
    if inlist("`y'", "LCT_state", "LCT_CEP_state") local yclass "绩效状态"
    if inlist("`y'", "LCT_Tapio3_favorable", "LCT_AD3") local yclass "脱钩状态"
    if strpos("`y'", "LCT_LCEE_log") == 1 local yclass "LCEE年化对数增长"
    if strpos("`y'", "LCT_LCEE_pct") == 1 local yclass "LCEE年化百分比增长"
    if strpos("`y'", "LCT_LCEE_abs") == 1 local yclass "LCEE年化绝对增量"
    local ctrl "$controls_cp"
    local mainmodel "M3_concept7"
    local modmodel "MOD3_concept7"
    if strpos("`y'", "LCT_LCEE_") == 1 {
        local ctrl "$controls8"
        local mainmodel "M3_8ctrl"
        local modmodel "MOD3_8ctrl"
    }

    * 允许承载组与非承载组拥有不同年份效应，正式检验GF斜率差异。
    quietly xtreg `y' c.GF##ib0.pilot_carrier `ctrl' i.Year ///
        ib0.pilot_carrier#i.Year, fe vce(cluster city_id)
    local n = e(N)
    local c = e(N_g)
    local r2 = e(r2_w)

    quietly lincom GF
    post `diffpost' ("`y'") ("`yclass'") ("`mainmodel'") ("GF") ///
        ("非承载城市斜率") (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) ///
        (.) (`n') (`c') (`r2')

    quietly lincom GF + 1.pilot_carrier#c.GF
    local b = r(estimate)
    local se = r(se)
    local p = r(p)
    local lo = r(lb)
    local hi = r(ub)
    local wp = .
    if $has_boottest {
        capture noisily boottest GF + 1.pilot_carrier#c.GF=0, ///
            cluster(city_id) reps(9999) seed(20260811) ///
            weighttype(webb) nograph noci
        if _rc == 0 local wp = r(p)
    }
    post `diffpost' ("`y'") ("`yclass'") ("`mainmodel'") ("GF") ///
        ("承载城市代理斜率") (`b') (`se') (`p') (`lo') (`hi') ///
        (`wp') (`n') (`c') (`r2')

    quietly lincom 1.pilot_carrier#c.GF
    local b = r(estimate)
    local se = r(se)
    local p = r(p)
    local lo = r(lb)
    local hi = r(ub)
    local wp = .
    if $has_boottest {
        capture noisily boottest 1.pilot_carrier#c.GF, cluster(city_id) ///
            reps(9999) seed(20260811) weighttype(webb) nograph noci
        if _rc == 0 local wp = r(p)
    }
    post `diffpost' ("`y'") ("`yclass'") ("`mainmodel'") ("GF") ///
        ("承载-非承载斜率差") (`b') (`se') (`p') (`lo') (`hi') ///
        (`wp') (`n') (`c') (`r2')

    * 三重交互正式检验GF×GFP调节斜率的组间差异。
    quietly xtreg `y' ib0.pilot_carrier##c.GF##c.GFP `ctrl' i.Year ///
        ib0.pilot_carrier#i.Year, fe vce(cluster city_id)
    local n = e(N)
    local c = e(N_g)
    local r2 = e(r2_w)

    quietly lincom c.GF#c.GFP
    post `diffpost' ("`y'") ("`yclass'") ("`modmodel'") ("GFxGFP") ///
        ("非承载城市斜率") (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) ///
        (.) (`n') (`c') (`r2')

    quietly lincom c.GF#c.GFP + 1.pilot_carrier#c.GF#c.GFP
    local b = r(estimate)
    local se = r(se)
    local p = r(p)
    local lo = r(lb)
    local hi = r(ub)
    local wp = .
    if $has_boottest {
        capture noisily boottest c.GF#c.GFP + ///
            1.pilot_carrier#c.GF#c.GFP=0, cluster(city_id) ///
            reps(9999) seed(20260811) weighttype(webb) nograph noci
        if _rc == 0 local wp = r(p)
    }
    post `diffpost' ("`y'") ("`yclass'") ("`modmodel'") ("GFxGFP") ///
        ("承载城市代理斜率") (`b') (`se') (`p') (`lo') (`hi') ///
        (`wp') (`n') (`c') (`r2')

    quietly lincom 1.pilot_carrier#c.GF#c.GFP
    local b = r(estimate)
    local se = r(se)
    local p = r(p)
    local lo = r(lb)
    local hi = r(ub)
    local wp = .
    if $has_boottest {
        capture noisily boottest 1.pilot_carrier#c.GF#c.GFP, ///
            cluster(city_id) reps(9999) seed(20260811) ///
            weighttype(webb) nograph noci
        if _rc == 0 local wp = r(p)
    }
    post `diffpost' ("`y'") ("`yclass'") ("`modmodel'") ("GFxGFP") ///
        ("承载-非承载斜率差") (`b') (`se') (`p') (`lo') (`hi') ///
        (`wp') (`n') (`c') (`r2')
}
postclose `diffpost'

/*---------------- 5. 样本核验与四位小数输出 ------------------------*/
display as result _n "===== 5. 样本核验与可读结果 ====="

tempname samplepost
postfile `samplepost' str32 outcome str40 outcome_class byte group_code ///
    double N cities year_min year_max ///
    using "$out/重点城市样本核验_完整精度.dta", replace
foreach y of global outcomes {
    local yclass "动态进程"
    if inlist("`y'", "LCT_state", "LCT_CEP_state") local yclass "绩效状态"
    if inlist("`y'", "LCT_Tapio3_favorable", "LCT_AD3") local yclass "脱钩状态"
    if strpos("`y'", "LCT_LCEE_log") == 1 local yclass "LCEE年化对数增长"
    if strpos("`y'", "LCT_LCEE_pct") == 1 local yclass "LCEE年化百分比增长"
    if strpos("`y'", "LCT_LCEE_abs") == 1 local yclass "LCEE年化绝对增量"
    foreach g in 0 1 {
        quietly count if pilot_carrier == `g' & !missing(`y', GF, GFP, ///
            GDP_growth, lnFDI, Solid_rate, lnWater, Ind3_ratio, ///
            Pop_growth, Waste_rate, fin)
        local n = r(N)
        egen byte __tag = tag(city_id) if pilot_carrier == `g' & ///
            !missing(`y', GF, GFP, GDP_growth, lnFDI, Solid_rate, lnWater, ///
            Ind3_ratio, Pop_growth, Waste_rate, fin)
        quietly count if __tag
        local c = r(N)
        drop __tag
        quietly summarize Year if pilot_carrier == `g' & ///
            !missing(`y', GF, GFP, GDP_growth, lnFDI, Solid_rate, lnWater, ///
            Ind3_ratio, Pop_growth, Waste_rate, fin), meanonly
        post `samplepost' ("`y'") ("`yclass'") (`g') ///
            (`n') (`c') (r(min)) (r(max))
    }
}
postclose `samplepost'

use "$out/重点城市分组回归_完整精度.dta", clear
format coefficient std_error p_value ci_low ci_high p_wild_enum r2_within %12.4f
format N cities %12.0f
sort outcome model group_code term
export delimited using "$out/重点城市分组回归_四位小数.csv", replace datafmt
preserve
    keep if strpos(outcome, "LCT_LCEE_") == 1
    export delimited using "$out/LCEE重点城市分组回归_四位小数.csv", replace datafmt
restore

use "$out/重点城市正式组间检验_完整精度.dta", clear
format coefficient std_error p_value ci_low ci_high p_wild_webb r2_within %12.4f
format N cities %12.0f
sort outcome model estimand term
export delimited using "$out/重点城市正式组间检验_四位小数.csv", replace datafmt
preserve
    keep if strpos(outcome, "LCT_LCEE_") == 1
    export delimited using "$out/LCEE重点城市正式组间检验_四位小数.csv", replace datafmt
restore

use "$out/重点城市样本核验_完整精度.dta", clear
format N cities year_min year_max %12.0f
sort outcome group_code
export delimited using "$out/重点城市样本核验_四位小数.csv", replace datafmt

display as result _n "完成：$out"
display as text "解释边界：单组显著不代表正式组间差异显著；城市级映射不是DID。"
log close
