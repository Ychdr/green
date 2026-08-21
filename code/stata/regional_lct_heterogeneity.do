/*=============================================================================
  所有既有LCT：区域、沿海、中心城市、绿色金融试验区承载城市与
  环境保护重点城市异质性

  研究纪律：
    1. 分组规则在回归前冻结，绝不根据系数或p值选择城市；
    2. GF为Cleaned中的冻结四指标综合指数，GFP为政策关注度；
    3. 每个LCT使用其自然可用样本，完整八项控制、城市FE、年份FE、
       城市聚类标准误；
    4. 同时报告组内回归与全样本正式斜率差，不能用“一组显著、另一组
       不显著”替代组间差异检验；
    5. 中心城市（直辖市+15个副省级城市）与试验区承载城市簇数较少，
       组内模型补充Rademacher wild cluster bootstrap；不把小样本渐近
       p值作为唯一依据；
    6. 按预设LCT家族分别进行BH校正，不跨构念混合校正；
    7. 原LCEE三年CAGR、规范NDDF、FEC-GML/SBM与BoD必须分别标记；
       探索性BoD不得提升为主指标。
    8. 调节模型必须在组内实际估计样本的GFP=0/P75/P90/P95处报告
       GF条件边际效应；正交互项本身不等于GF边际效应为正。
    9. 同时保留局部BH与跨同一LCT家族全部预设分组/模型/支持点的
       宽家族BH，后者作为大规模探索性异质性检验的敏感性边界。

  分组来源与边界：
    - 四大区域：国家统计局《东西中部和东北地区划分方法》；
      https://www.stats.gov.cn/zt_18555/zthd/sjtjr/dejtjkfr/tjkp/202302/t20230216_1909741.htm
    - 沿海代理：国家规划确定的辽宁、河北、天津、山东、江苏、上海、
      浙江、福建、广东、广西、海南11个沿海省（区、市）。本程序将
      这些省级行政区内全部样本城市定义为“沿海省级行政区城市代理”，
      并非逐城判断是否拥有海岸线；
      https://www.ndrc.gov.cn/xxgk/zcfb/ghwb/201602/W020190905497803215106.pdf
    - 中心城市：严佳佳、介琼楠（2025）正文定义为4直辖市+15副省级
      城市；15城名单可由政府公开资料复核；
      https://fgw.wuhan.gov.cn/xwzx/mtgz/202001/t20200116_864672.html
    - 试验区承载城市：沿用既有透明代理，直接命名5城并将赣江新区、
      贵安新区、兰州新区映射至5个承载地级市，共10城；不是官方
      “绿色金融重点城市”名单，也不是DID。
    - 环境保护重点城市：国务院《国家环境保护“十一五”规划》专栏3
      明列113城。本样本匹配112城，唯一未覆盖城市为拉萨；
      https://www.mee.gov.cn/zcwj/gwywj/201811/t20181129_676435.shtml

  EBM：2012—2023 NLSUM能源口径的三版完整regular动态指标作为EBM
    主家族；FEC作为2012—2021期限受限对照单列家族，3E_FULL作为部分
    能源代理敏感性单列家族。三者均直接读取已验收的测度短名表；公开
    式SUPER因结构性不可行仅作诊断，绝不进入区域回归。

  公开复现：
    do "regional_lct_heterogeneity.do" project_root lct_data_root
    两个参数也可分别由 LCT_EMP_ROOT 与 LCT_DATA_ROOT 环境变量提供。
=============================================================================*/

version 18.0
clear all
set more off
set linesize 255
set maxvar 20000

args project_override data_override
local env_project : environment LCT_EMP_ROOT
local env_data : environment LCT_DATA_ROOT
if `"`project_override'"' != "" global PROJECT_ROOT `"`project_override'"'
else if `"`env_project'"' != "" global PROJECT_ROOT `"`env_project'"'
else global PROJECT_ROOT `"`c(pwd)'"'
if `"`data_override'"' != "" global DATA_ROOT `"`data_override'"'
else if `"`env_data'"' != "" global DATA_ROOT `"`env_data'"'
else global DATA_ROOT "$PROJECT_ROOT/data"

global cleaned "$PROJECT_ROOT/整合完成数据_Cleaned.xlsx"
global cpdata  "$PROJECT_ROOT/实际碳生产率1_3_5年年化转型速度_实证结果/实际碳生产率1_3_5年年化转型速度_分析面板.dta"
global lceedata "$PROJECT_ROOT/LCEE三年复合年化增长率_独立实证结果/LCEE三年复合年化增长率_分析面板.dta"
global nddfdata "$PROJECT_ROOT/规范NDDF_cap1_yfree_1_3_5年CAGR回归结果/规范NDDF_cap1_yfree_1_3_5年CAGR_分析面板.dta"
global hqdata "$PROJECT_ROOT/LCT高质量GML_GF_GFP结果/实证面板_高质量GML_GF_GFP.dta"
global boddata "$PROJECT_ROOT/LCT探索性BoD相邻Malmquist结果/探索性BoD相邻Malmquist_Stata合并.csv"
global ebmnlsdata "$DATA_ROOT/LCT超效率EBM_GML重测/结果_2012_2023/NLSUM主候选/LCT_EBM_GML_2012_2023_Stata短名.csv"
global ebmfecdata "$DATA_ROOT/LCT超效率EBM_GML重测/结果/LCT_超效率EBM_GML_Stata短名.csv"
global ebme3fdata "$DATA_ROOT/LCT超效率EBM_GML重测/结果_2012_2023/3E_FULL敏感性/LCT_EBM_GML_2012_2023_Stata短名.csv"
global out "$PROJECT_ROOT/所有既有LCT_区域与重点城市异质性结果"
global controls8 "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

local run_tag "$run_tag"
local suffix ""
if `"`run_tag'"' != "" local suffix "_`run_tag'"
global RUN_LABEL "`run_tag'"
if "$RUN_LABEL"=="" global RUN_LABEL "main"
global QUICK_MODE_FLAG 0
if "$quick_mode"=="1" global QUICK_MODE_FLAG 1

capture mkdir "$out"
capture log close _all
log using "$out/异质性_所有既有LCT_区域与重点城市`suffix'.log", replace text

foreach f in "$cleaned" "$cpdata" "$lceedata" "$nddfdata" "$hqdata" "$boddata" "$ebmnlsdata" "$ebmfecdata" "$ebme3fdata" {
    confirm file `"`f'"'
}
which xtreg
which boottest

/*-------------------- 1. 合并非冗余LCT家族 ------------------------*/
tempfile cp lcee nddf hq bod ebmnls ebmfec ebme3f

use "$cpdata", clear
isid Provname Cityname Year
keep Provname Cityname Year LCT_CP1 LCT_CP3 LCT_CP5
save `cp', replace

use "$lceedata", clear
isid Provname Cityname Year
keep Provname Cityname Year LCT_LCEE3
save `lcee', replace

use "$nddfdata", clear
isid Provname Cityname Year
keep Provname Cityname Year LCT_cap1_CAGR3 LCT_yfree_CAGR3
save `nddf', replace

use "$hqdata", clear
foreach v in GML_FEC_CRS_f1 SBM_FEC_CRS_f1 {
    confirm numeric variable `v'
}
keep Provname Cityname Year GML_FEC_CRS_f1 SBM_FEC_CRS_f1
isid Provname Cityname Year
save `hq', replace

import delimited using "$boddata", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble bindquote(strict) maxquotedrows(unlimited)
isid Provname Cityname Year
confirm numeric variable LCT_BoD_AM_logpct_explore
keep Provname Cityname Year LCT_BoD_AM_logpct_explore
save `bod', replace

scalar EBM_PANEL_PRESENT = 0
scalar EBM_FEC_PRESENT = 0
scalar EBM_3E_FULL_PRESENT = 0

* NLSUM 2012--2023正式测度直接由经QA的测度短名表读取。
import delimited using "$ebmnlsdata", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble bindquote(strict) maxquotedrows(unlimited)
foreach v in lct_nls_r_st_f1 lct_nls_r_ce_f1 lct_nls_r_cb_f1 {
    confirm numeric variable `v'
}
keep Provname Cityname Year lct_nls_r_st_f1 lct_nls_r_ce_f1 ///
    lct_nls_r_cb_f1
isid Provname Cityname Year
quietly count
assert r(N)==3276
save `ebmnls', replace
scalar EBM_PANEL_PRESENT = 1

* FEC期限受限对照直接由其完整测度短名表读取。
import delimited using "$ebmfecdata", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble bindquote(strict) maxquotedrows(unlimited)
foreach v in lct_fec_r_st_f1 lct_fec_r_ce_f1 lct_fec_r_cb_f1 {
    confirm numeric variable `v'
}
keep Provname Cityname Year lct_fec_r_st_f1 lct_fec_r_ce_f1 ///
    lct_fec_r_cb_f1
isid Provname Cityname Year
quietly count
assert r(N)==2730
save `ebmfec', replace
scalar EBM_FEC_PRESENT = 1

* 3E_FULL部分能源代理敏感性也直接读取独立测度短名表。
import delimited using "$ebme3fdata", clear varnames(1) encoding("utf-8") ///
    case(preserve) asdouble bindquote(strict) maxquotedrows(unlimited)
foreach v in lct_e3f_r_st_f1 lct_e3f_r_ce_f1 lct_e3f_r_cb_f1 {
    confirm numeric variable `v'
}
keep Provname Cityname Year lct_e3f_r_st_f1 lct_e3f_r_ce_f1 ///
    lct_e3f_r_cb_f1
isid Provname Cityname Year
quietly count
assert r(N)==3252
save `ebme3f', replace
scalar EBM_3E_FULL_PRESENT = 1

import excel "$cleaned", sheet("Sheet1") firstrow clear
isid Provname Cityname Year
assert inrange(Year,2012,2023)
quietly count
assert r(N)==3325
egen byte __ctag0=tag(Provname Cityname)
quietly count if __ctag0
assert r(N)==282
drop __ctag0
foreach v in GF GFP $controls8 {
    confirm numeric variable `v'
    assert !missing(`v')
}

foreach src in cp lcee nddf hq {
    merge 1:1 Provname Cityname Year using ``src'', assert(3) nogen
}
merge 1:1 Provname Cityname Year using `bod', keep(master match) nogen
merge 1:1 Provname Cityname Year using `ebmnls', keep(master match) nogen
merge 1:1 Provname Cityname Year using `ebmfec', keep(master match) nogen
merge 1:1 Provname Cityname Year using `ebme3f', keep(master match) nogen
if scalar(EBM_PANEL_PRESENT)==1 {
    foreach v in lct_nls_r_st_f1 lct_nls_r_ce_f1 lct_nls_r_cb_f1 {
        quietly count if !missing(`v')
        assert r(N)==2931
        assert `v'>0 if !missing(`v')
        quietly summarize Year if !missing(`v'), meanonly
        assert r(min)==2012 & r(max)==2022
        quietly egen byte __ebmtag=tag(Provname Cityname) if !missing(`v')
        quietly count if __ebmtag
        assert r(N)==271
        drop __ebmtag
    }
    if scalar(EBM_FEC_PRESENT)==1 {
        foreach v in lct_fec_r_st_f1 lct_fec_r_ce_f1 lct_fec_r_cb_f1 {
            quietly count if !missing(`v')
            assert r(N)==2390
            assert `v'>0 if !missing(`v')
            quietly summarize Year if !missing(`v'), meanonly
            assert r(min)==2012 & r(max)==2020
            quietly egen byte __ebmtag=tag(Provname Cityname) if !missing(`v')
            quietly count if __ebmtag
            assert r(N)==271
            drop __ebmtag
        }
    }
    if scalar(EBM_3E_FULL_PRESENT)==1 {
        foreach v in lct_e3f_r_st_f1 lct_e3f_r_ce_f1 lct_e3f_r_cb_f1 {
            quietly count if !missing(`v')
            assert r(N)==2931
            assert `v'>0 if !missing(`v')
            quietly summarize Year if !missing(`v'), meanonly
            assert r(min)==2012 & r(max)==2022
            quietly egen byte __ebmtag=tag(Provname Cityname) if !missing(`v')
            quietly count if __ebmtag
            assert r(N)==271
            drop __ebmtag
        }
    }
}

egen long city_id=group(Provname Cityname), label
isid city_id Year
xtset city_id Year

global outcomes "LCT_CP1 LCT_CP3 LCT_CP5 LCT_LCEE3 LCT_cap1_CAGR3 LCT_yfree_CAGR3 GML_FEC_CRS_f1 SBM_FEC_CRS_f1 LCT_BoD_AM_logpct_explore"
if scalar(EBM_PANEL_PRESENT)==1 {
    global outcomes "$outcomes lct_nls_r_st_f1 lct_nls_r_ce_f1 lct_nls_r_cb_f1"
}
if scalar(EBM_FEC_PRESENT)==1 {
    global outcomes "$outcomes lct_fec_r_st_f1 lct_fec_r_ce_f1 lct_fec_r_cb_f1"
}
if scalar(EBM_3E_FULL_PRESENT)==1 {
    global outcomes "$outcomes lct_e3f_r_st_f1 lct_e3f_r_ce_f1 lct_e3f_r_cb_f1"
}
foreach y of global outcomes {
    confirm numeric variable `y'
    quietly count if !missing(`y')
    assert r(N)>0
}

/*-------------------- 2. 事前冻结城市分组 --------------------------*/
generate byte region=.
replace region=1 if inlist(Provname,"北京","天津","河北","上海","江苏")
replace region=1 if inlist(Provname,"浙江","福建","山东","广东","海南")
replace region=2 if inlist(Provname,"山西","安徽","江西","河南","湖北","湖南")
replace region=3 if inlist(Provname,"内蒙古","广西","重庆","四川","贵州")
replace region=3 if inlist(Provname,"云南","陕西","甘肃","青海","宁夏")
replace region=3 if inlist(Provname,"新疆","西藏")
replace region=4 if inlist(Provname,"辽宁","吉林","黑龙江")
assert !missing(region)
label define region_lbl 1 "东部" 2 "中部" 3 "西部" 4 "东北"
label values region region_lbl

* 11个沿海省级行政区城市代理；不是逐城海岸线名单。
generate byte coastal11=inlist(Provname,"辽宁","河北","天津","山东","江苏")
replace coastal11=1 if inlist(Provname,"上海","浙江","福建","广东","广西","海南")
label define binary_coast 0 "内陆省级行政区城市" 1 "沿海省级行政区城市代理"
label values coastal11 binary_coast

* 4直辖市+15副省级城市，共19城。
generate byte center19=inlist(Cityname,"北京市","天津市","上海市","重庆市", ///
    "广州市","深圳市","南京市","武汉市","沈阳市")
replace center19=1 if inlist(Cityname,"西安市","成都市","济南市","杭州市", ///
    "哈尔滨市","长春市","大连市","青岛市","厦门市")
replace center19=1 if Cityname=="宁波市"
label define binary_center 0 "非中心城市" 1 "中心城市(直辖市+副省级)"
label values center19 binary_center

* 试验区承载城市代理：直接命名5城+新区映射5城。
generate byte pilot10=inlist(Cityname,"湖州市","衢州市","广州市","克拉玛依市", ///
    "重庆市","南昌市","九江市","贵阳市","安顺市")
replace pilot10=1 if Cityname=="兰州市"
label define binary_pilot 0 "非试验区承载城市" 1 "试验区承载城市代理"
label values pilot10 binary_pilot

* 国务院《国家环境保护“十一五”规划》专栏3的113城。
generate byte envkey113=0
replace envkey113=1 if inlist(Cityname,"北京市","天津市","上海市","重庆市", ///
    "石家庄市","太原市","呼和浩特市","沈阳市","长春市")
replace envkey113=1 if inlist(Cityname,"哈尔滨市","南京市","杭州市","合肥市", ///
    "福州市","南昌市","济南市","郑州市","武汉市")
replace envkey113=1 if inlist(Cityname,"长沙市","广州市","南宁市","海口市", ///
    "成都市","贵阳市","昆明市","拉萨市","西安市")
replace envkey113=1 if inlist(Cityname,"兰州市","西宁市","银川市","乌鲁木齐市", ///
    "大连市","青岛市","宁波市","厦门市","深圳市")
replace envkey113=1 if inlist(Cityname,"秦皇岛市","唐山市","保定市","邯郸市", ///
    "长治市","临汾市","阳泉市","大同市","包头市")
replace envkey113=1 if inlist(Cityname,"赤峰市","鞍山市","抚顺市","本溪市", ///
    "锦州市","吉林市","牡丹江市","齐齐哈尔市","大庆市")
replace envkey113=1 if inlist(Cityname,"苏州市","南通市","连云港市","无锡市", ///
    "常州市","扬州市","徐州市","温州市","嘉兴市")
replace envkey113=1 if inlist(Cityname,"绍兴市","台州市","湖州市","马鞍山市", ///
    "芜湖市","泉州市","九江市","烟台市","淄博市")
replace envkey113=1 if inlist(Cityname,"泰安市","威海市","枣庄市","济宁市", ///
    "潍坊市","日照市","洛阳市","安阳市","焦作市")
replace envkey113=1 if inlist(Cityname,"开封市","平顶山市","荆州市","宜昌市", ///
    "岳阳市","湘潭市","张家界市","株洲市","常德市")
replace envkey113=1 if inlist(Cityname,"湛江市","珠海市","汕头市","佛山市", ///
    "中山市","韶关市","桂林市","北海市","三亚市")
replace envkey113=1 if inlist(Cityname,"柳州市","绵阳市","攀枝花市","泸州市", ///
    "宜宾市","遵义市","曲靖市","咸阳市","延安市")
replace envkey113=1 if inlist(Cityname,"宝鸡市","铜川市","金昌市","石嘴山市", ///
    "克拉玛依市")
label define binary_env 0 "非环境保护重点城市" 1 "环境保护重点城市(官方113城)"
label values envkey113 binary_env

* 城市级映射验收。
egen byte __citytag=tag(Provname Cityname)
quietly count if __citytag & coastal11==1
assert r(N)==112
quietly count if __citytag & center19==1
assert r(N)==19
quietly count if __citytag & pilot10==1
assert r(N)==10
quietly count if __citytag & envkey113==1
assert r(N)==112
quietly count if __citytag & Cityname=="拉萨市"
assert r(N)==0

preserve
    keep if __citytag
    keep Provname Cityname city_id region coastal11 center19 pilot10 envkey113
    sort Provname Cityname
    save "$out/城市分组映射_完整精度`suffix'.dta", replace
    export delimited using "$out/城市分组映射`suffix'.csv", replace datafmt
restore
drop __citytag

sort city_id Year
save "$out/所有既有LCT_区域异质性分析面板`suffix'.dta", replace

/*-------------------- 3. 结果收集程序 -------------------------------*/
tempname subh diffh qch margh
postfile `subh' str20 run str80 family str80 outcome str80 role ///
    str80 dimension double group_code str80 group_label str80 model ///
    str80 effect double b se t p ci_low ci_high p_wild N cities ///
    r2_within year_min year_max df_r using ///
    "$out/分组子样本结果_完整精度`suffix'.dta", replace
global SUBH "`subh'"

postfile `diffh' str20 run str80 family str80 outcome str80 role ///
    str80 dimension str80 model str80 row_type str120 contrast ///
    double b se t p ci_low ci_high p_wild N cities r2_within ///
    year_min year_max df_r using ///
    "$out/正式组间斜率差_完整精度`suffix'.dta", replace
global DIFFH "`diffh'"

postfile `qch' str20 run str80 outcome str80 dimension double group_code ///
    double available_N available_cities using ///
    "$out/分组样本覆盖_完整精度`suffix'.dta", replace
global QCH "`qch'"

postfile `margh' str20 run str80 family str80 outcome str80 role ///
    str80 dimension double group_code str80 group_label str20 support_point ///
    double gfp_value gfp_min gfp_max gfp_zero_share in_observed_support ///
    estimable b se t p p_wild ci_low ci_high N cities r2_within year_min ///
    year_max df_r small_cluster wild_reps str40 wild_method using ///
    "$out/分组条件边际效应_完整精度`suffix'.dta", replace
global MARGH "`margh'"

capture program drop get_meta
program define get_meta, rclass
    syntax, Y(name)
    local fam ""
    local role ""
    if inlist("`y'","LCT_CP1","LCT_CP3","LCT_CP5") {
        local fam "CP_horizon"
        local role "CP动态转型"
    }
    if inlist("`y'","LCT_LCEE3","LCT_cap1_CAGR3","LCT_yfree_CAGR3") {
        local fam "LCEE_CAGR3"
        local role "LCEE中期改善速度"
    }
    if inlist("`y'","GML_FEC_CRS_f1","SBM_FEC_CRS_f1") {
        local fam "FEC_frontier"
        local role "前沿动态转型"
    }
    if inlist("`y'","lct_nls_r_st_f1","lct_nls_r_ce_f1", ///
        "lct_nls_r_cb_f1") {
        local fam "EBM_NLSUM_frontier"
        if "`y'"=="lct_nls_r_st_f1" ///
            local role "EBM-NLSUM主口径(strict-tone)"
        if "`y'"=="lct_nls_r_ce_f1" ///
            local role "EBM-NLSUM主口径(common-eps)"
        if "`y'"=="lct_nls_r_cb_f1" ///
            local role "EBM-NLSUM主口径(carbon-slack)"
    }
    if inlist("`y'","lct_fec_r_st_f1","lct_fec_r_ce_f1", ///
        "lct_fec_r_cb_f1") {
        local fam "EBM_FEC_limited"
        if "`y'"=="lct_fec_r_st_f1" ///
            local role "EBM-FEC期限受限对照(strict-tone)"
        if "`y'"=="lct_fec_r_ce_f1" ///
            local role "EBM-FEC期限受限对照(common-eps)"
        if "`y'"=="lct_fec_r_cb_f1" ///
            local role "EBM-FEC期限受限对照(carbon-slack)"
    }
    if inlist("`y'","lct_e3f_r_st_f1","lct_e3f_r_ce_f1", ///
        "lct_e3f_r_cb_f1") {
        local fam "EBM_3E_proxy_sensitivity"
        if "`y'"=="lct_e3f_r_st_f1" ///
            local role "EBM-三能源插值代理(strict-tone)"
        if "`y'"=="lct_e3f_r_ce_f1" ///
            local role "EBM-三能源插值代理(common-eps)"
        if "`y'"=="lct_e3f_r_cb_f1" ///
            local role "EBM-三能源插值代理(carbon-slack)"
    }
    if "`y'"=="LCT_BoD_AM_logpct_explore" {
        local fam "BoD_explore"
        local role "探索性综合状态变化"
    }
    assert "`fam'"!=""
    return local family "`fam'"
    return local role "`role'"
end

capture program drop post_estimate
program define post_estimate
    syntax, HANDLE(name) RUN(string) FAMILY(string) OUTCOME(string) ROLE(string) ///
        DIMENSION(string) GROUPCODE(real) GROUPLABEL(string) MODEL(string) ///
        EFFECT(string) TERM(string) [PWILD(real -999)]
    local b=_b[`term']
    local se=_se[`term']
    local df=e(df_r)
    local cv=invttail(`df',.025)
    local t=.
    local p=.
    local lo=.
    local hi=.
    if `se'>0 & `se'<. {
        local t=`b'/`se'
        local p=2*ttail(`df',abs(`t'))
        local lo=`b'-`cv'*`se'
        local hi=`b'+`cv'*`se'
    }
    else {
        * 被Stata因完全共线而省略的项不保留伪0系数。
        local b=.
        local se=.
    }
    quietly summarize Year if e(sample), meanonly
    local pw=.
    if `pwild'>=-1 local pw=`pwild'
    post `handle' ("`run'") ("`family'") ("`outcome'") ("`role'") ///
        ("`dimension'") (`groupcode') ("`grouplabel'") ("`model'") ///
        ("`effect'") (`b') (`se') (`t') (`p') (`lo') (`hi') ///
        (`pw') (e(N)) (e(N_g)) (e(r2_w)) ///
        (r(min)) (r(max)) (`df')
end

capture program drop fit_subgroup
program define fit_subgroup
    syntax, Y(name) FAMILY(string) ROLE(string) DIMENSION(string) ///
        GVAR(name) GCODE(integer) GLABEL(string) SEED(integer)

    * Cleaned中的GF、GFP和八项控制已在合并后逐项断言无缺失；
    * 此处只需限制被解释变量的自然可用样本。
    local cond "`gvar'==`gcode' & !missing(`y')"

    quietly xtreg `y' GF $controls8 i.Year if `cond', ///
        fe vce(cluster city_id)
    local pw=.
    if e(N_g)<=30 & $QUICK_MODE_FLAG==0 {
        local reps=9999
        if e(N_g)<=12 local reps=1000000
        capture quietly boottest GF, cluster(city_id) reps(`reps') ///
            seed(`seed') weight(rademacher) nograph
        if !_rc local pw=r(p)
    }
    post_estimate, handle($SUBH) run("$RUN_LABEL") family("`family'") ///
        outcome("`y'") role("`role'") dimension("`dimension'") ///
        groupcode(`gcode') grouplabel("`glabel'") model("GF_main") ///
        effect("GF") term(GF) pwild(`pw')

    quietly xtreg `y' c.GF##c.GFP $controls8 i.Year if `cond', ///
        fe vce(cluster city_id)
    local pw=.
    if e(N_g)<=30 & $QUICK_MODE_FLAG==0 {
        local reps=9999
        if e(N_g)<=12 local reps=1000000
        capture quietly boottest c.GF#c.GFP, cluster(city_id) reps(`reps') ///
            seed(`=`seed'+1') weight(rademacher) nograph
        if !_rc local pw=r(p)
    }
    post_estimate, handle($SUBH) run("$RUN_LABEL") family("`family'") ///
        outcome("`y'") role("`role'") dimension("`dimension'") ///
        groupcode(`gcode') grouplabel("`glabel'") model("GFxGFP_mod") ///
        effect("GFxGFP") term(c.GF#c.GFP) pwild(`pw')

    * 条件边际效应必须在每个模型自己的估计样本和GFP支持范围内计算；
    * 不能仅凭交互项符号判断GF在代表性政策关注度处是否为正。
    quietly summarize GFP if e(sample), detail
    local gmin=r(min)
    local gmax=r(max)
    local gp75=r(p75)
    local gp90=r(p90)
    local gp95=r(p95)
    quietly count if e(sample) & GFP==0
    local zshare=r(N)/e(N)
    local N=e(N)
    local Ng=e(N_g)
    local rw=e(r2_w)
    local df=e(df_r)
    quietly summarize Year if e(sample), meanonly
    local ymin=r(min)
    local ymax=r(max)
    local small=(`Ng'<=30)

    local pti=0
    foreach pt in ZERO P75 P90 P95 {
        local ++pti
        local gv=0
        if "`pt'"=="P75" local gv=`gp75'
        if "`pt'"=="P90" local gv=`gp90'
        if "`pt'"=="P95" local gv=`gp95'
        local insup=(`gv'>=`gmin' & `gv'<=`gmax')
        local est=1
        local bb=.
        local ss=.
        local tt=.
        local pp=.
        local wp=.
        local wr=.
        local wm=""
        local ll=.
        local hh=.
        capture quietly lincom GF + (`gv')*c.GF#c.GFP
        if _rc {
            local est=0
        }
        else {
            local bb=r(estimate)
            local ss=r(se)
            local pp=r(p)
            local ll=r(lb)
            local hh=r(ub)
            if `ss'>0 & `ss'<. local tt=`bb'/`ss'
            if !(`ss'>0 & `ss'<.) {
                local est=0
                local bb=.
                local ss=.
                local pp=.
                local ll=.
                local hh=.
            }
        }
        if `est'==1 & `small'==1 & $QUICK_MODE_FLAG==0 {
            local reps=9999
            local wm="Rademacher_9999"
            if `Ng'<=12 {
                * reps exceeds 2^G, so boottest enumerates all Rademacher draws.
                local reps=1000000
                local wm="Rademacher_exact_enumeration"
            }
            capture quietly boottest ///
                (GF + (`gv')*c.GF#c.GFP = 0), cluster(city_id) ///
                reps(`reps') seed(`=`seed'+100+`pti'') ///
                weight(rademacher) nograph noci
            if !_rc {
                local wp=r(p)
                local wr=r(reps)
            }
            else local wm="Rademacher_failed"
        }
        post $MARGH ("$RUN_LABEL") ("`family'") ("`y'") ("`role'") ///
            ("`dimension'") (`gcode') ("`glabel'") ("`pt'") ///
            (`gv') (`gmin') (`gmax') (`zshare') (`insup') (`est') ///
            (`bb') (`ss') (`tt') (`pp') (`wp') (`ll') (`hh') (`N') ///
            (`Ng') (`rw') (`ymin') (`ymax') (`df') (`small') (`wr') ///
            ("`wm'")
    }
end

capture program drop post_lincom_diff
program define post_lincom_diff
    syntax, RUN(string) FAMILY(string) OUTCOME(string) ROLE(string) ///
        DIMENSION(string) MODEL(string) ROWTYPE(string) CONTRAST(string) ///
        EXPR(string) [PWILD(real -999)]
    quietly lincom `expr'
    local b=r(estimate)
    local se=r(se)
    local t=`b'/`se'
    local p=r(p)
    local lo=r(lb)
    local hi=r(ub)
    quietly summarize Year if e(sample), meanonly
    local pw=.
    if `pwild'>=-1 local pw=`pwild'
    post $DIFFH ("`run'") ("`family'") ("`outcome'") ("`role'") ///
        ("`dimension'") ("`model'") ("`rowtype'") ("`contrast'") ///
        (`b') (`se') (`t') (`p') (`lo') (`hi') (`pw') (e(N)) ///
        (e(N_g)) (e(r2_w)) (r(min)) (r(max)) (e(df_r))
end

capture program drop fit_binary_diff
program define fit_binary_diff
    syntax, Y(name) FAMILY(string) ROLE(string) DIMENSION(string) ///
        GVAR(name) BASELABEL(string) TARGETLABEL(string) SEED(integer)

    quietly xtreg `y' c.GF##ib0.`gvar' $controls8 i.Year ///
        ib0.`gvar'#i.Year if !missing(`y'), ///
        fe vce(cluster city_id)
    post_lincom_diff, run("$RUN_LABEL") family("`family'") outcome("`y'") ///
        role("`role'") dimension("`dimension'") model("GF_diff") ///
        rowtype("slope") contrast("`baselabel'") expr("GF")
    post_lincom_diff, run("$RUN_LABEL") family("`family'") outcome("`y'") ///
        role("`role'") dimension("`dimension'") model("GF_diff") ///
        rowtype("difference") contrast("`targetlabel'-`baselabel'") ///
        expr("1.`gvar'#c.GF")
    post_lincom_diff, run("$RUN_LABEL") family("`family'") outcome("`y'") ///
        role("`role'") dimension("`dimension'") model("GF_diff") ///
        rowtype("slope") contrast("`targetlabel'") ///
        expr("GF + 1.`gvar'#c.GF")

    quietly xtreg `y' c.GF##c.GFP##ib0.`gvar' $controls8 i.Year ///
        ib0.`gvar'#i.Year if !missing(`y'), ///
        fe vce(cluster city_id)
    post_lincom_diff, run("$RUN_LABEL") family("`family'") outcome("`y'") ///
        role("`role'") dimension("`dimension'") model("GFxGFP_diff") ///
        rowtype("slope") contrast("`baselabel'") expr("c.GF#c.GFP")
    post_lincom_diff, run("$RUN_LABEL") family("`family'") outcome("`y'") ///
        role("`role'") dimension("`dimension'") model("GFxGFP_diff") ///
        rowtype("difference") contrast("`targetlabel'-`baselabel'") ///
        expr("1.`gvar'#c.GF#c.GFP")
    post_lincom_diff, run("$RUN_LABEL") family("`family'") outcome("`y'") ///
        role("`role'") dimension("`dimension'") model("GFxGFP_diff") ///
        rowtype("slope") contrast("`targetlabel'") ///
        expr("c.GF#c.GFP + 1.`gvar'#c.GF#c.GFP")
end

capture program drop fit_region_diff
program define fit_region_diff
    syntax, Y(name) FAMILY(string) ROLE(string)

    quietly xtreg `y' c.GF##ib1.region $controls8 i.Year ///
        ib1.region#i.Year if !missing(`y'), ///
        fe vce(cluster city_id)
    post_lincom_diff, run("$RUN_LABEL") family("`family'") outcome("`y'") ///
        role("`role'") dimension("四大区域") model("GF_diff") ///
        rowtype("slope") contrast("东部") expr("GF")
    foreach r in 2 3 4 {
        local lab=cond(`r'==2,"中部",cond(`r'==3,"西部","东北"))
        post_lincom_diff, run("$RUN_LABEL") family("`family'") outcome("`y'") ///
            role("`role'") dimension("四大区域") model("GF_diff") ///
            rowtype("difference") contrast("`lab'-东部") ///
            expr("`r'.region#c.GF")
        post_lincom_diff, run("$RUN_LABEL") family("`family'") outcome("`y'") ///
            role("`role'") dimension("四大区域") model("GF_diff") ///
            rowtype("slope") contrast("`lab'") ///
            expr("GF + `r'.region#c.GF")
    }

    quietly xtreg `y' c.GF##c.GFP##ib1.region $controls8 i.Year ///
        ib1.region#i.Year if !missing(`y'), ///
        fe vce(cluster city_id)
    post_lincom_diff, run("$RUN_LABEL") family("`family'") outcome("`y'") ///
        role("`role'") dimension("四大区域") model("GFxGFP_diff") ///
        rowtype("slope") contrast("东部") expr("c.GF#c.GFP")
    foreach r in 2 3 4 {
        local lab=cond(`r'==2,"中部",cond(`r'==3,"西部","东北"))
        post_lincom_diff, run("$RUN_LABEL") family("`family'") outcome("`y'") ///
            role("`role'") dimension("四大区域") model("GFxGFP_diff") ///
            rowtype("difference") contrast("`lab'-东部") ///
            expr("`r'.region#c.GF#c.GFP")
        post_lincom_diff, run("$RUN_LABEL") family("`family'") outcome("`y'") ///
            role("`role'") dimension("四大区域") model("GFxGFP_diff") ///
            rowtype("slope") contrast("`lab'") ///
            expr("c.GF#c.GFP + `r'.region#c.GF#c.GFP")
    }
end

/*-------------------- 4. 一次性运行全部预设检验 --------------------*/
local oi=0
foreach y of global outcomes {
    local ++oi
    quietly get_meta, y(`y')
    local fam "`r(family)'"
    local role "`r(role)'"
    display as result "===== `oi'. `y' (`fam') ====="

    foreach r in 1 2 3 4 {
        local rlab=cond(`r'==1,"东部",cond(`r'==2,"中部",cond(`r'==3,"西部","东北")))
        fit_subgroup, y(`y') family("`fam'") role("`role'") ///
            dimension("四大区域") gvar(region) gcode(`r') glabel("`rlab'") ///
            seed(`=202608190+`oi'*100+`r'*2')
        quietly count if region==`r' & !missing(`y')
        local an=r(N)
        quietly egen byte __at=tag(city_id) if region==`r' & ///
            !missing(`y')
        quietly count if __at
        local ac=r(N)
        drop __at
        post $QCH ("$RUN_LABEL") ("`y'") ("四大区域") (`r') (`an') (`ac')
    }
    fit_region_diff, y(`y') family("`fam'") role("`role'")

    local bidx=0
    foreach gvar in coastal11 center19 pilot10 envkey113 {
        local ++bidx
        local dim ""
        local g0 ""
        local g1 ""
        if "`gvar'"=="coastal11" {
            local dim "沿海省级行政区代理"
            local g0 "内陆"
            local g1 "沿海代理"
        }
        if "`gvar'"=="center19" {
            local dim "中心城市19城"
            local g0 "非中心"
            local g1 "中心19城"
        }
        if "`gvar'"=="pilot10" {
            local dim "绿金试验区承载10城代理"
            local g0 "非承载"
            local g1 "承载10城"
        }
        if "`gvar'"=="envkey113" {
            local dim "环境保护重点城市113城"
            local g0 "非重点"
            local g1 "环保重点"
        }

        foreach g in 0 1 {
            local glab=cond(`g'==0,"`g0'","`g1'")
            fit_subgroup, y(`y') family("`fam'") role("`role'") ///
                dimension("`dim'") gvar(`gvar') gcode(`g') glabel("`glab'") ///
                seed(`=202608190+`oi'*1000+`bidx'*20+`g'*2')
            quietly count if `gvar'==`g' & !missing(`y')
            local an=r(N)
            quietly egen byte __at=tag(city_id) if `gvar'==`g' & ///
                !missing(`y')
            quietly count if __at
            local ac=r(N)
            drop __at
            post $QCH ("$RUN_LABEL") ("`y'") ("`dim'") (`g') (`an') (`ac')
        }
        fit_binary_diff, y(`y') family("`fam'") role("`role'") ///
            dimension("`dim'") gvar(`gvar') baselabel("`g0'") ///
            targetlabel("`g1'") seed(`=202608190+`oi'*1000+`bidx'*20')
    }
}

postclose `subh'
postclose `diffh'
postclose `qch'
postclose `margh'
macro drop SUBH DIFFH QCH MARGH

/*-------------------- 5. BH校正与四位小数输出 ---------------------*/
capture program drop add_bh
program define add_bh
    syntax, PVAR(name) QVAR(name) BYVARS(varlist)
    tempvar valid rank m raw rev
    generate byte `valid'=!missing(`pvar')
    sort `byvars' `pvar'
    by `byvars': generate long `rank'=sum(`valid') if `valid'
    by `byvars': egen long `m'=total(`valid')
    generate double `raw'=min(1,`pvar'*`m'/`rank') if `valid'
    gsort `byvars' -`rank'
    by `byvars': generate double `qvar'=`raw' if _n==1 & `valid'
    by `byvars': replace `qvar'=min(`raw',`qvar'[_n-1]) ///
        if _n>1 & `valid'
    drop `valid' `rank' `m' `raw'
end

use "$out/分组子样本结果_完整精度`suffix'.dta", clear
add_bh, pvar(p) qvar(q_bh) byvars(family dimension group_code model)
add_bh, pvar(p_wild) qvar(q_wild_bh) ///
    byvars(family dimension group_code model)
* 宽家族敏感性：在同一LCT家族内跨全部预设分组和模型统一校正。
add_bh, pvar(p) qvar(q_global_bh) byvars(family)
add_bh, pvar(p_wild) qvar(q_global_wild_bh) byvars(family)
sort family outcome dimension group_code model
save "$out/分组子样本结果_完整精度`suffix'.dta", replace
preserve
    format b se t p ci_low ci_high p_wild q_bh q_wild_bh ///
        q_global_bh q_global_wild_bh r2_within %12.4f
    format N cities year_min year_max df_r %12.0f
    export delimited using "$out/分组子样本结果_四位小数`suffix'.csv", ///
        replace datafmt
restore

use "$out/正式组间斜率差_完整精度`suffix'.dta", clear
add_bh, pvar(p) qvar(q_bh) byvars(family dimension model row_type contrast)
add_bh, pvar(p_wild) qvar(q_wild_bh) ///
    byvars(family dimension model row_type contrast)
add_bh, pvar(p) qvar(q_global_bh) byvars(family)
add_bh, pvar(p_wild) qvar(q_global_wild_bh) byvars(family)
sort family outcome dimension model row_type contrast
save "$out/正式组间斜率差_完整精度`suffix'.dta", replace
preserve
    format b se t p ci_low ci_high p_wild q_bh q_wild_bh ///
        q_global_bh q_global_wild_bh r2_within %12.4f
    format N cities year_min year_max df_r %12.0f
    export delimited using "$out/正式组间斜率差_四位小数`suffix'.csv", ///
        replace datafmt
restore

use "$out/分组条件边际效应_完整精度`suffix'.dta", clear
add_bh, pvar(p) qvar(q_bh) ///
    byvars(family dimension group_code support_point)
add_bh, pvar(p_wild) qvar(q_wild_bh) ///
    byvars(family dimension group_code support_point)
* 边际效应的宽家族敏感性进一步跨四个支持点统一校正。
add_bh, pvar(p) qvar(q_global_bh) byvars(family)
add_bh, pvar(p_wild) qvar(q_global_wild_bh) byvars(family)
sort family outcome dimension group_code support_point
save "$out/分组条件边际效应_完整精度`suffix'.dta", replace
preserve
    format gfp_value gfp_min gfp_max gfp_zero_share b se t p p_wild ///
        ci_low ci_high q_bh q_wild_bh q_global_bh q_global_wild_bh ///
        r2_within %12.4f
    format in_observed_support estimable N cities year_min year_max df_r ///
        small_cluster wild_reps %12.0f
    export delimited using "$out/分组条件边际效应_四位小数`suffix'.csv", ///
        replace datafmt
restore

use "$out/分组样本覆盖_完整精度`suffix'.dta", clear
sort outcome dimension group_code
save "$out/分组样本覆盖_完整精度`suffix'.dta", replace
export delimited using "$out/分组样本覆盖`suffix'.csv", replace datafmt

preserve
    clear
    set obs 10
    generate str56 check=""
    generate double value=.
    replace check="Cleaned_rows" in 1
    replace value=3325 in 1
    replace check="Cleaned_cities" in 2
    replace value=282 in 2
    replace check="Coastal_proxy_cities" in 3
    replace value=112 in 3
    replace check="Center19_cities" in 4
    replace value=19 in 4
    replace check="Pilot_carrier_proxy_cities" in 5
    replace value=10 in 5
    replace check="Official_envkey113_matched_cities" in 6
    replace value=112 in 6
    replace check="Official_envkey113_unmatched_Lhasa" in 7
    replace value=1 in 7
    replace check="EBM_panel_present" in 8
    replace value=scalar(EBM_PANEL_PRESENT) in 8
    replace check="EBM_FEC_limited_present" in 9
    replace value=scalar(EBM_FEC_PRESENT) in 9
    replace check="EBM_3E_FULL_proxy_present" in 10
    replace value=scalar(EBM_3E_FULL_PRESENT) in 10
    save "$out/运行与映射核验_完整精度`suffix'.dta", replace
    export delimited using "$out/运行与映射核验`suffix'.csv", replace datafmt
restore

display as result "REGIONAL_ALL_LCT_STATA_RUN_COMPLETED`suffix'"
log close
