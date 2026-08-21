/*==============================================================================
  内生性检验（五）：Lewbel异方差内部工具变量
  ──────────────────────────────────────────────────────────────────────────────
  方法来源：
    Lewbel, A. (2012). Using heteroscedasticity to identify and estimate
    mismeasured and endogenous regressor models. Journal of Business &
    Economic Statistics, 30(1), 67-80.

  构造方法：
    1. 用外生控制变量、城市固定效应和年份固定效应解释GF，得到残差 uhat
    2. 对外生控制变量去均值，并与 uhat 相乘：
         Z_j = (X_j - mean(X_j)) * uhat
    3. 使用 Z_j 作为GF的内部工具变量做2SLS

  识别假设：
    外生控制变量与结构误差不相关；异方差提供了额外识别变异。该方法
    不依赖外部政策冲击，适合作为Bartik IV之外的补充内生性检验。

  依赖命令：
    ivreg2, estout
    如未安装，请先运行：
      ssc install ivreg2, replace
      ssc install estout, replace
==============================================================================*/

clear all
set more off
set matsize 10000
set maxvar 10000

* ============================== 路径设置 ==============================
global data_path "/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx"
global output_path "/Users/feiyang/Desktop/实证研究/"

capture log close
log using "$output_path/内生性5_Lewbel异方差IV.log", replace

* ============================== 依赖检查 ==============================
capture which ivreg2
if _rc {
    display as error "未检测到 ivreg2。请先运行：ssc install ivreg2, replace"
    log close
    exit 199
}

* ============================== 导入数据 ==============================
import excel "$data_path", firstrow clear
encode Cityname, gen(city_id)
xtset city_id Year

* ============================== 变量定义 ==============================
global y        "EEP"
global x_core   "GF"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

* Lewbel工具变量使用的外生变量。这里采用基准模型中的全部控制变量。
global lewbel_x "$controls"

* ============================== 构造Lewbel内部工具变量 ==============================

* ── Step 1: GF关于外生变量和双向固定效应的第一阶段残差 ──
reg $x_core $controls i.city_id i.Year, vce(cluster city_id)
gen byte lewbel_sample = e(sample)
predict double uhat_gf, resid

* ── Step 2: 对外生变量去均值，并与残差相乘 ──
global lewbel_ivs ""
foreach v of global lewbel_x {
    quietly sum `v' if lewbel_sample == 1, meanonly
    gen double ZL_`v' = (`v' - r(mean)) * uhat_gf if lewbel_sample == 1
    label var ZL_`v' "Lewbel IV: (`v' - mean)*uhat_gf"
    global lewbel_ivs "$lewbel_ivs ZL_`v'"
}

display as result _n "===== Lewbel工具变量描述性统计 ====="
sum $lewbel_ivs if lewbel_sample == 1
local n_lewbel_ivs : word count $lewbel_ivs

* ============================== 第一阶段回归 ==============================
display as result _n "===== 第一阶段回归：Lewbel IVs → GF ====="
reg $x_core $lewbel_ivs $controls i.city_id i.Year ///
    if lewbel_sample == 1, vce(cluster city_id)
test $lewbel_ivs
scalar first_stage_F = r(F)
scalar first_stage_p = r(p)
display as result "Lewbel工具变量联合F统计量 = " %9.3f first_stage_F
display as result "Lewbel工具变量联合p值 = " %9.4f first_stage_p

* ============================== 2SLS回归 ==============================
eststo clear

* 使用ivreg2显式加入城市和年份虚拟变量，便于报告Hansen过度识别检验。
* 注意：这里不使用gmm2s。大量固定效应虚拟变量可能导致最优GMM权重矩阵
* 不满秩；ivreg2的partial()可以先吸收固定效应，避免r(506)。
xi: ivreg2 $y $controls i.Year i.city_id ///
    ($x_core = $lewbel_ivs) if lewbel_sample == 1, ///
    cluster(city_id) first partial(_IYear_* _Icity_id_*)
eststo LEW
estadd local iv_method "Lewbel IV"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar first_f = first_stage_F
capture estadd scalar hansen_j = e(j)
if _rc estadd scalar hansen_j = .
capture estadd scalar hansen_p = e(jp)
if _rc estadd scalar hansen_p = .
estadd scalar iv_count = `n_lewbel_ivs'

* 相同样本OLS
eststo OLS: xtreg $y $x_core $controls i.Year ///
    if lewbel_sample == 1, fe vce(cluster city_id)
estadd local iv_method "OLS"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar first_f = first_stage_F
estadd scalar hansen_j = .
estadd scalar hansen_p = .
estadd scalar iv_count = .

* ============================== 报告关键结果 ==============================
estimates restore LEW
display as result _n "===== 2SLS回归结果：Lewbel IV ====="
display as result "GF系数 = " %9.4f _b[$x_core]
display as result "GF标准误 = " %9.4f _se[$x_core]
display as result "GF的p值 = " %9.4f 2*normal(-abs(_b[$x_core]/_se[$x_core]))
display as result "第一阶段联合F = " %9.3f first_stage_F
capture display as result "Hansen J统计量 = " %9.3f e(j)
capture display as result "Hansen J p值 = " %9.4f e(jp)

* ============================== 输出回归表格 ==============================
esttab LEW OLS using "$output_path/内生性5_Lewbel异方差IV.rtf", ///
    replace ///
    keep(GF $controls) ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N first_f hansen_j hansen_p iv_count city_fe year_fe iv_method, ///
        fmt(%9.0f %9.3f %9.3f %9.4f %9.0f %s %s %s) ///
        labels("观测值" "第一阶段联合F值" "Hansen J统计量" ///
               "Hansen J p值" "工具变量个数" "城市固定效应" ///
               "年份固定效应" "估计方法")) ///
    mtitles("Lewbel IV" "OLS") ///
    title("内生性检验：Lewbel异方差内部工具变量") ///
    addnotes("括号内为城市层面聚类稳健标准误" ///
             "*** p<0.01, ** p<0.05, * p<0.1" ///
             "Lewbel IVs = 去均值外生控制变量 × GF第一阶段残差" ///
             "控制变量、城市固定效应和年份固定效应均已纳入") ///
    compress nogaps

esttab LEW OLS using "$output_path/内生性5_Lewbel异方差IV.csv", ///
    replace ///
    keep(GF $controls) ///
    b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N first_f hansen_j hansen_p iv_count city_fe year_fe iv_method, ///
        fmt(%9.0f %9.3f %9.3f %9.4f %9.0f %s %s %s) ///
        labels("N" "First_Stage_F" "Hansen_J" "Hansen_p" ///
               "IV_count" "City_FE" "Year_FE" "Method")) ///
    mtitles("Lewbel_IV" "OLS") ///
    compress nogaps plain

display as result _n "内生性检验完成 → $output_path/内生性5_Lewbel异方差IV.rtf"

log close
