/*=============================================================================
  LCT异质性核查：四大区域与国家级绿色金融改革创新试验区承载城市

  目的：
    1. 复核“GF在东部显著”的结果，并正式检验东部与其他地区的系数差异；
    2. 在透明、可复现的国家级绿色金融改革创新试验区映射下，考察
       GF与LCT的条件相关关系。

  重要口径：
    - 因Cleaned中的2012年LCT是人为设置的展示基准1，所有headline模型
      仅使用2013—2023年；包含2012年的结果只作敏感性对照。
    - “试验区承载城市”不是官方的“绿色金融重点城市”名单。赣江新区、
      贵安新区、兰州新区和广州花都区小于所在城市尺度，城市级映射存在
      空间错配，故只能用于异质性/相关性分析，不能据此解释为政策DID。
    - 试验区承载城市只有10个城市，子样本聚类数过少；全样本交互项检验
      是主结果，承载城市子样本回归仅作描述，并补充wild cluster bootstrap。

  官方口径来源（用于名单核验）：
    2017年人民银行绿色金融改革创新试验区吹风会：
      https://wzdt.pbc.gov.cn/rmyh/2025-07/21/article_2025072110012382105.shtml
    2019年兰州新区总体方案（银发〔2019〕280号）：
      https://wuhan.pbc.gov.cn/chubanwu/114566/114579/4356048/4356317/2021100915434413422.pdf
    2022年重庆市试验区：
      https://www.cq.gov.cn/ywdt/jrcq/202208/t20220827_11043602.html

  不覆盖任何旧do或旧结果。
=============================================================================*/

args y_arg data_arg out_arg input_type

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

global project "/Users/feiyang/Desktop/实证研究"
if `"`y_arg'"' == "" local y_arg "LCT"
if `"`data_arg'"' == "" local data_arg "$project/整合完成数据_Cleaned.xlsx"
if `"`out_arg'"' == "" local out_arg "$project/LCT_GF_GFP结果/异质性_绿色金融试验区承载城市"
if `"`input_type'"' == "" local input_type "excel"
global data    `"`data_arg'"'
global out     `"`out_arg'"'
global y       "`y_arg'"
capture mkdir "$project/LCT_GF_GFP结果"
capture mkdir "$out"

capture log close _all
log using "$out/异质性_LCT_绿色金融试验区承载城市.log", replace text

global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

display as result "===== 1. 导入与样本核验 ====="
confirm file "$data"
if lower("`input_type'") == "dta" {
    use "$data", clear
}
else {
    import excel "$data", sheet("Sheet1") firstrow clear
}
isid Provname Cityname Year
foreach v in $y GF $controls {
    confirm numeric variable `v'
    assert !missing(`v') if Year >= 2013
}
assert $y > 0 if Year >= 2013

capture drop city_id
capture label drop city_id
egen long city_id = group(Provname Cityname), label
xtset city_id Year

* 四大区域（国家统计局常用划分）
generate byte region = .
replace region = 1 if inlist(Provname, "北京", "天津", "河北", "上海", "江苏")
replace region = 1 if inlist(Provname, "浙江", "福建", "山东", "广东", "海南")
replace region = 2 if inlist(Provname, "山西", "安徽", "江西", "河南", "湖北", "湖南")
replace region = 3 if inlist(Provname, "内蒙古", "广西", "重庆", "四川", "贵州")
replace region = 3 if inlist(Provname, "云南", "陕西", "甘肃", "青海", "宁夏")
replace region = 3 if inlist(Provname, "新疆", "西藏")
replace region = 4 if inlist(Provname, "辽宁", "吉林", "黑龙江")
label define region_lbl 1 "东部" 2 "中部" 3 "西部" 4 "东北"
label values region region_lbl
assert !missing(region)

* 直接以城市名称出现在方案中的城市；数据中不含哈密市、昌吉州。
* 广州试验区以花都区为核心，因此即使在direct口径下仍存在向全市映射。
generate byte pilot_direct = inlist(Cityname, "湖州市", "衢州市", "广州市", ///
    "克拉玛依市", "重庆市")

* 承载城市扩展映射：将跨地级市/新区映射到所在城市。
* 赣江新区 -> 南昌、九江；贵安新区 -> 贵阳、安顺；兰州新区 -> 兰州。
generate byte pilot_carrier = pilot_direct
replace pilot_carrier = 1 if inlist(Cityname, "南昌市", "九江市", "贵阳市", ///
    "安顺市", "兰州市")
assert pilot_direct <= pilot_carrier

generate int policy_year = .
replace policy_year = 2017 if inlist(Cityname, "湖州市", "衢州市", "广州市", ///
    "克拉玛依市", "南昌市", "九江市", "贵阳市", "安顺市")
replace policy_year = 2019 if Cityname == "兰州市"
replace policy_year = 2022 if Cityname == "重庆市"
assert !missing(policy_year) if pilot_carrier
generate byte pilot_active = pilot_carrier == 1 & Year >= policy_year

label variable pilot_direct  "方案直接命名城市（城市级代理）"
label variable pilot_carrier "试验区承载城市（扩展映射）"
label variable pilot_active  "试验区政策生效期"

display as result _n "headline回归使用2013—2023年（排除2012人为基准1）"
tab region if Year >= 2013
tab pilot_carrier if Year >= 2013
tab pilot_direct if Year >= 2013
levelsof Cityname if pilot_carrier, clean

preserve
    keep Provname Cityname city_id pilot_direct pilot_carrier policy_year
    duplicates drop
    sort pilot_carrier pilot_direct Provname Cityname
    export delimited using "$out/试验区城市映射.csv", replace datafmt
restore

/*----------------------- 结果收集辅助程序 ------------------------------*/
tempname ph
postfile `ph' str32 section str40 model str28 group str40 term ///
    double coefficient std_error p_value ci_low ci_high N cities r2_within ///
    using "$out/异质性结果_全部.dta", replace
global POST_HANDLE "`ph'"

capture program drop post_current
program define post_current
    syntax, SECTION(string) MODEL(string) GROUP(string) TERM(string)
    local b  = _b[`term']
    local se = _se[`term']
    local df = e(df_r)
    local p  = 2 * ttail(`df', abs(`b' / `se'))
    local tc = invttail(`df', .025)
    local lb = `b' - `tc' * `se'
    local ub = `b' + `tc' * `se'
    post $POST_HANDLE ("`section'") ("`model'") ("`group'") ("`term'") ///
        (`b') (`se') (`p') (`lb') (`ub') (e(N)) (e(N_g)) (e(r2_w))
end

capture program drop post_lincom
program define post_lincom
    syntax, SECTION(string) MODEL(string) GROUP(string) TERM(string) EXPR(string)
    quietly lincom `expr'
    post $POST_HANDLE ("`section'") ("`model'") ("`group'") ("`term'") ///
        (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) (e(N)) (e(N_g)) (e(r2_w))
end

eststo clear

display as result _n "===== 2. 区域分组回归：2013—2023年 ====="
quietly xtreg $y GF $controls i.Year if Year >= 2013 & region == 1, fe vce(cluster city_id)
eststo East
estadd scalar n_city = e(N_g)
post_current, section("region_group") model("East_2013plus") group("东部") term("GF")

quietly xtreg $y GF $controls i.Year if Year >= 2013 & region == 2, fe vce(cluster city_id)
eststo Central
estadd scalar n_city = e(N_g)
post_current, section("region_group") model("Central_2013plus") group("中部") term("GF")

quietly xtreg $y GF $controls i.Year if Year >= 2013 & region == 3, fe vce(cluster city_id)
eststo West
estadd scalar n_city = e(N_g)
post_current, section("region_group") model("West_2013plus") group("西部") term("GF")

quietly xtreg $y GF $controls i.Year if Year >= 2013 & region == 4, fe vce(cluster city_id)
eststo Northeast
estadd scalar n_city = e(N_g)
post_current, section("region_group") model("Northeast_2013plus") group("东北") term("GF")

display as result _n "===== 3.1 区域交互：共同年份效应（东部为基准） ====="
quietly xtreg $y c.GF##ib1.region $controls i.Year if Year >= 2013, ///
    fe vce(cluster city_id)
eststo RegionInteract
test 2.region#c.GF 3.region#c.GF 4.region#c.GF
scalar region_diff_F = r(F)
scalar region_diff_p = r(p)
estadd scalar diff_F = region_diff_F
estadd scalar diff_p = region_diff_p
estadd scalar n_city = e(N_g)
post_current, section("region_interaction") model("Region_interaction") group("东部斜率") term("GF")
post_current, section("region_interaction") model("Region_interaction") group("中部-东部") term("2.region#c.GF")
post_current, section("region_interaction") model("Region_interaction") group("西部-东部") term("3.region#c.GF")
post_current, section("region_interaction") model("Region_interaction") group("东北-东部") term("4.region#c.GF")
post_lincom, section("region_marginal") model("Region_interaction") group("中部斜率") term("GF_Central") expr("GF + 2.region#c.GF")
post_lincom, section("region_marginal") model("Region_interaction") group("西部斜率") term("GF_West") expr("GF + 3.region#c.GF")
post_lincom, section("region_marginal") model("Region_interaction") group("东北斜率") term("GF_Northeast") expr("GF + 4.region#c.GF")

display as result "区域交互项联合检验F = " %9.4f region_diff_F ///
    "，p = " %9.4f region_diff_p

* 分组回归允许各区域拥有不同年份冲击。为使正式系数差异检验与分组
* 回归的年份效应口径相对应，在全样本交互模型中加入区域×年份效应。
display as result _n "===== 3.2 区域交互：区域特定年份效应（正式差异检验） ====="
quietly xtreg $y c.GF##ib1.region $controls i.Year ib1.region#i.Year ///
    if Year >= 2013, fe vce(cluster city_id)
eststo RegionInteractGroupYear
test 2.region#c.GF 3.region#c.GF 4.region#c.GF
scalar region_gy_diff_F = r(F)
scalar region_gy_diff_p = r(p)
estadd scalar diff_F = region_gy_diff_F
estadd scalar diff_p = region_gy_diff_p
estadd scalar n_city = e(N_g)
post_current, section("region_interaction_groupyear") model("Region_groupyear") group("东部斜率") term("GF")
post_current, section("region_interaction_groupyear") model("Region_groupyear") group("中部-东部") term("2.region#c.GF")
post_current, section("region_interaction_groupyear") model("Region_groupyear") group("西部-东部") term("3.region#c.GF")
post_current, section("region_interaction_groupyear") model("Region_groupyear") group("东北-东部") term("4.region#c.GF")
post_lincom, section("region_marginal_groupyear") model("Region_groupyear") group("中部斜率") term("GF_Central") expr("GF + 2.region#c.GF")
post_lincom, section("region_marginal_groupyear") model("Region_groupyear") group("西部斜率") term("GF_West") expr("GF + 3.region#c.GF")
post_lincom, section("region_marginal_groupyear") model("Region_groupyear") group("东北斜率") term("GF_Northeast") expr("GF + 4.region#c.GF")
display as result "区域特定年份效应下联合检验F = " %9.4f region_gy_diff_F ///
    "，p = " %9.4f region_gy_diff_p

display as result _n "===== 4. 试验区承载城市：子样本描述与全样本交互 ====="
quietly xtreg $y GF $controls i.Year if Year >= 2013 & pilot_carrier == 1, ///
    fe vce(cluster city_id)
eststo CarrierYes
estadd scalar n_city = e(N_g)
post_current, section("carrier_group") model("Carrier_yes") group("承载城市") term("GF")
scalar carrier_t_p = 2 * ttail(e(df_r), abs(_b[GF] / _se[GF]))
capture noisily boottest GF, cluster(city_id) reps(9999) seed(20260805) nograph
scalar carrier_wild_p = .
if _rc == 0 scalar carrier_wild_p = r(p)
estadd scalar wild_p = carrier_wild_p

quietly xtreg $y GF $controls i.Year if Year >= 2013 & pilot_carrier == 0, ///
    fe vce(cluster city_id)
eststo CarrierNo
estadd scalar n_city = e(N_g)
post_current, section("carrier_group") model("Carrier_no") group("非承载城市") term("GF")

quietly xtreg $y c.GF##i.pilot_carrier $controls i.Year if Year >= 2013, ///
    fe vce(cluster city_id)
eststo CarrierInteract
test 1.pilot_carrier#c.GF
scalar carrier_diff_F = r(F)
scalar carrier_diff_p = r(p)
estadd scalar diff_F = carrier_diff_F
estadd scalar diff_p = carrier_diff_p
estadd scalar n_city = e(N_g)
post_current, section("carrier_interaction") model("Carrier_interaction") group("非承载城市斜率") term("GF")
post_current, section("carrier_interaction") model("Carrier_interaction") group("承载-非承载") term("1.pilot_carrier#c.GF")
post_lincom, section("carrier_marginal") model("Carrier_interaction") group("承载城市斜率") term("GF_Carrier") expr("GF + 1.pilot_carrier#c.GF")

display as result "承载城市子样本：常规聚类p = " %9.4f carrier_t_p ///
    "，wild cluster bootstrap p = " %9.4f carrier_wild_p
display as result "承载与非承载城市GF斜率差异p = " %9.4f carrier_diff_p

display as result _n "===== 4.2 承载城市交互：组别特定年份效应 ====="
quietly xtreg $y c.GF##ib0.pilot_carrier $controls i.Year ///
    ib0.pilot_carrier#i.Year if Year >= 2013, fe vce(cluster city_id)
eststo CarrierInteractGroupYear
test 1.pilot_carrier#c.GF
scalar carrier_gy_diff_F = r(F)
scalar carrier_gy_diff_p = r(p)
estadd scalar diff_F = carrier_gy_diff_F
estadd scalar diff_p = carrier_gy_diff_p
estadd scalar n_city = e(N_g)
post_current, section("carrier_interaction_groupyear") model("Carrier_groupyear") group("非承载城市斜率") term("GF")
post_current, section("carrier_interaction_groupyear") model("Carrier_groupyear") group("承载-非承载") term("1.pilot_carrier#c.GF")
post_lincom, section("carrier_marginal_groupyear") model("Carrier_groupyear") group("承载城市斜率") term("GF_Carrier") expr("GF + 1.pilot_carrier#c.GF")
capture noisily boottest 1.pilot_carrier#c.GF, cluster(city_id) ///
    reps(9999) seed(20260805) nograph
scalar carrier_gy_diff_wild_p = .
if _rc == 0 scalar carrier_gy_diff_wild_p = r(p)
capture noisily boottest GF + 1.pilot_carrier#c.GF=0, cluster(city_id) ///
    reps(9999) seed(20260805) nograph
scalar carrier_gy_slope_wild_p = .
if _rc == 0 scalar carrier_gy_slope_wild_p = r(p)
estadd scalar wild_diff_p = carrier_gy_diff_wild_p
estadd scalar wild_slope_p = carrier_gy_slope_wild_p
display as result "组别年份效应：承载城市斜率差异常规p = " %9.4f carrier_gy_diff_p ///
    "，wild p = " %9.4f carrier_gy_diff_wild_p
display as result "组别年份效应：承载城市GF斜率wild p = " ///
    %9.4f carrier_gy_slope_wild_p

display as result _n "===== 5. 直接命名城市口径敏感性（5城） ====="
quietly xtreg $y c.GF##i.pilot_direct $controls i.Year if Year >= 2013, ///
    fe vce(cluster city_id)
eststo DirectInteract
test 1.pilot_direct#c.GF
scalar direct_diff_F = r(F)
scalar direct_diff_p = r(p)
estadd scalar diff_F = direct_diff_F
estadd scalar diff_p = direct_diff_p
estadd scalar n_city = e(N_g)
post_current, section("direct_interaction") model("Direct_interaction") group("非直接命名城市斜率") term("GF")
post_current, section("direct_interaction") model("Direct_interaction") group("直接命名-其他") term("1.pilot_direct#c.GF")
post_lincom, section("direct_marginal") model("Direct_interaction") group("直接命名城市斜率") term("GF_Direct") expr("GF + 1.pilot_direct#c.GF")

display as result _n "===== 5.2 直接命名城市：组别特定年份效应（仅5城） ====="
quietly xtreg $y c.GF##ib0.pilot_direct $controls i.Year ///
    ib0.pilot_direct#i.Year if Year >= 2013, fe vce(cluster city_id)
eststo DirectInteractGroupYear
test 1.pilot_direct#c.GF
scalar direct_gy_diff_F = r(F)
scalar direct_gy_diff_p = r(p)
estadd scalar diff_F = direct_gy_diff_F
estadd scalar diff_p = direct_gy_diff_p
estadd scalar n_city = e(N_g)
post_current, section("direct_interaction_groupyear") model("Direct_groupyear") group("非直接命名城市斜率") term("GF")
post_current, section("direct_interaction_groupyear") model("Direct_groupyear") group("直接命名-其他") term("1.pilot_direct#c.GF")
post_lincom, section("direct_marginal_groupyear") model("Direct_groupyear") group("直接命名城市斜率") term("GF_Direct") expr("GF + 1.pilot_direct#c.GF")
capture noisily boottest 1.pilot_direct#c.GF, cluster(city_id) ///
    reps(9999) seed(20260805) nograph
scalar direct_gy_diff_wild_p = .
if _rc == 0 scalar direct_gy_diff_wild_p = r(p)
capture noisily boottest GF + 1.pilot_direct#c.GF=0, cluster(city_id) ///
    reps(9999) seed(20260805) nograph
scalar direct_gy_slope_wild_p = .
if _rc == 0 scalar direct_gy_slope_wild_p = r(p)
estadd scalar wild_diff_p = direct_gy_diff_wild_p
estadd scalar wild_slope_p = direct_gy_slope_wild_p
display as result "直接命名5城：斜率差异常规p = " %9.4f direct_gy_diff_p ///
    "，wild p = " %9.4f direct_gy_diff_wild_p
display as result "直接命名5城：GF边际斜率wild p = " ///
    %9.4f direct_gy_slope_wild_p

display as result _n "===== 6. 政策生效期条件关系（非DID因果解释） ====="
quietly xtreg $y c.GF##i.pilot_active $controls i.Year if Year >= 2013, ///
    fe vce(cluster city_id)
eststo ActiveInteract
test 1.pilot_active#c.GF
scalar active_diff_F = r(F)
scalar active_diff_p = r(p)
estadd scalar diff_F = active_diff_F
estadd scalar diff_p = active_diff_p
estadd scalar n_city = e(N_g)
post_current, section("active_interaction") model("Active_interaction") group("非生效期GF斜率") term("GF")
post_current, section("active_interaction") model("Active_interaction") group("政策生效期水平差") term("1.pilot_active")
post_current, section("active_interaction") model("Active_interaction") group("生效期GF斜率差") term("1.pilot_active#c.GF")
post_lincom, section("active_marginal") model("Active_interaction") group("生效期GF斜率") term("GF_Active") expr("GF + 1.pilot_active#c.GF")

display as result _n "===== 7. 包含2012人为基准1的东部结果（仅敏感性对照） ====="
quietly count if Year == 2012 & !missing($y)
if r(N) > 0 {
    quietly xtreg $y GF $controls i.Year if region == 1, fe vce(cluster city_id)
    eststo EastWith2012
    estadd scalar n_city = e(N_g)
    post_current, section("artificial_2012_sensitivity") model("East_with_2012") group("东部") term("GF")
}
else {
    display as text "当前因变量2012年为缺失，跳过包含2012年的敏感性对照。"
}

postclose `ph'
macro drop POST_HANDLE

use "$out/异质性结果_全部.dta", clear
generate double p_wild = .
replace p_wild = carrier_wild_p if section == "carrier_group" & model == "Carrier_yes"
replace p_wild = carrier_gy_diff_wild_p if ///
    section == "carrier_interaction_groupyear" & term == "1.pilot_carrier#c.GF"
replace p_wild = carrier_gy_slope_wild_p if ///
    section == "carrier_marginal_groupyear" & term == "GF_Carrier"
replace p_wild = direct_gy_diff_wild_p if ///
    section == "direct_interaction_groupyear" & term == "1.pilot_direct#c.GF"
replace p_wild = direct_gy_slope_wild_p if ///
    section == "direct_marginal_groupyear" & term == "GF_Direct"
format coefficient std_error p_value ci_low ci_high r2_within %12.4f
format p_wild %12.4f
format N cities %12.0f
sort section model group term
save "$out/异质性结果_全部.dta", replace
export delimited using "$out/异质性结果_全部.csv", replace datafmt

* 恢复估计结果后输出表格。
esttab East Central West Northeast RegionInteract RegionInteractGroupYear ///
    using "$out/区域异质性_LCT.rtf", ///
    replace b(4) se(4) star(* 0.10 ** 0.05 *** 0.01) compress nogaps ///
    keep(GF 2.region#c.GF 3.region#c.GF 4.region#c.GF $controls) ///
    stats(N n_city r2_w diff_F diff_p, fmt(0 0 4 4 4) ///
        labels("Observations" "Cities" "Within R2" "Difference F" "Difference p")) ///
    mtitles("East" "Central" "West" "Northeast" "Common-year" "Region-year") ///
    title("GF与LCT：区域异质性（2013—2023年）") ///
    addnotes("城市和年份固定效应；城市聚类稳健标准误" ///
             "交互模型以东部为基准；Region-year列允许区域特定年份效应" ///
             "仅单组显著不代表组间系数显著不同" ///
             "2012年LCT为人为基准1，headline模型不纳入2012年")

esttab CarrierYes CarrierNo CarrierInteract DirectInteract ActiveInteract ///
    using "$out/试验区承载城市异质性_LCT.rtf", replace ///
    b(4) se(4) star(* 0.10 ** 0.05 *** 0.01) compress nogaps ///
    keep(GF 1.pilot_carrier#c.GF 1.pilot_direct#c.GF 1.pilot_active ///
         1.pilot_active#c.GF $controls) ///
    stats(N n_city r2_w wild_p diff_F diff_p, fmt(0 0 4 4 4 4) ///
        labels("Observations" "Cities" "Within R2" "Wild bootstrap p" ///
               "Difference F" "Difference p")) ///
    mtitles("Carrier" "Non-carrier" "Carrier interaction" ///
            "Direct-name interaction" "Active-period interaction") ///
    title("GF与LCT：绿色金融改革创新试验区承载城市异质性") ///
    addnotes("2013—2023年；城市和年份固定效应；城市聚类稳健标准误" ///
             "承载城市仅10城，子样本回归只作描述；全样本交互为主" ///
             "新区到地级市的映射存在空间错配，不能作政策DID因果解释")

esttab CarrierInteractGroupYear DirectInteractGroupYear ///
    using "$out/试验区承载城市_组别年份效应敏感性.rtf", replace ///
    b(4) se(4) star(* 0.10 ** 0.05 *** 0.01) compress nogaps ///
    keep(GF 1.pilot_carrier#c.GF 1.pilot_direct#c.GF $controls) ///
    stats(N n_city r2_w wild_diff_p wild_slope_p diff_F diff_p, ///
        fmt(0 0 4 4 4 4 4) ///
        labels("Observations" "Cities" "Within R2" "Wild p: slope difference" ///
               "Wild p: group slope" "Difference F" "Conventional difference p")) ///
    mtitles("Carrier × year FE" "Direct-name × year FE") ///
    title("试验区承载城市异质性：组别特定年份效应") ///
    addnotes("2013—2023年；城市固定效应与组别特定年份效应" ///
             "直接命名口径只有5个城市，常规渐近p值不可靠，以wild p为重要复核" ///
             "该分析为条件相关关系，不是试验区政策DID")

display as result _n "分析完成：$out"
log close
