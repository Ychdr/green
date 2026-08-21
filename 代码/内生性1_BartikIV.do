/*==============================================================================
  内生性检验（三-替换版）：Bartik IV
  ──────────────────────────────────────────────────────────────────────────────
  本文件在“内生性3_BartikIV.do”的基础上做两点调整：
    1. 保留原 Bartik：全国GF增长 × 2012年金融发展水平(fin)
    2. 删除“双IV联合估计”，替换为：
       全国GF增长 × 2012年贷款规模(lnLoan)

  工具变量逻辑：
    全国GF增长反映宏观绿色金融发展趋势；城市基期信贷基础决定其对
    全国绿色金融趋势的暴露程度。基期贷款规模为前定变量，较难受到
    当期低碳转型水平反向影响。

  建议写法：
    将“全国GF增长×基期fin”作为主Bartik IV，将“全国GF增长×基期lnLoan”
    作为替换暴露项稳健性检验。
==============================================================================*/

clear all
set more off
set matsize 10000
set maxvar 10000

* ============================== 路径设置 ==============================
global data_path "/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx"
global output_path "/Users/feiyang/Desktop/实证研究/"

capture log close
log using "$output_path/内生性3_BartikIV_替换lnLoan.log", replace

* ============================== 导入数据 ==============================
import excel "$data_path", firstrow clear
encode Cityname, gen(city_id)
xtset city_id Year

* ============================== 变量定义 ==============================
global y        "EEP"
global x_core   "GF"
global controls "GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"

* ============================== 构造Bartik IV ==============================

* ── Step 1: 生成基期暴露项（2012年）──
bysort city_id: egen Fin_base    = max(cond(Year == 2012, fin, .))
bysort city_id: egen lnLoan_base = max(cond(Year == 2012, lnLoan, .))

* ── Step 2: 计算全国GF均值（leave-one-out）──
bysort Year: egen GF_natl_sum = total(GF)
bysort Year: gen  GF_natl_n   = _N
gen GF_natl_mean_lo = (GF_natl_sum - GF) / (GF_natl_n - 1)

* ── Step 3: 计算各城市对应的2012年全国GF均值（leave-one-out）──
bysort city_id: egen GF_natl_base = max(cond(Year == 2012, GF_natl_mean_lo, .))

* ── Step 4: 计算全国GF增长率 ──
gen GF_natl_growth = (GF_natl_mean_lo - GF_natl_base) / GF_natl_base

* ── Step 5: 构造两个Bartik IV ──
gen IV_bartik_fin    = GF_natl_growth * Fin_base
gen IV_bartik_lnLoan = GF_natl_growth * lnLoan_base

display as result _n "===== Bartik IV描述性统计 ====="
sum IV_bartik_fin IV_bartik_lnLoan GF_natl_growth Fin_base lnLoan_base, detail

* ============================== 第一阶段回归 ==============================

display as result _n "===== 第一阶段：IV_bartik_fin → GF ====="
reg GF IV_bartik_fin $controls i.city_id i.Year, vce(cluster city_id)
test IV_bartik_fin
scalar first_f_fin = r(F)
scalar first_p_fin = r(p)
display as result "IV_bartik_fin的F统计量 = " %9.3f first_f_fin
display as result "IV_bartik_fin的p值 = " %9.4f first_p_fin

display as result _n "===== 第一阶段：IV_bartik_lnLoan → GF ====="
reg GF IV_bartik_lnLoan $controls i.city_id i.Year, vce(cluster city_id)
test IV_bartik_lnLoan
scalar first_f_loan = r(F)
scalar first_p_loan = r(p)
display as result "IV_bartik_lnLoan的F统计量 = " %9.3f first_f_loan
display as result "IV_bartik_lnLoan的p值 = " %9.4f first_p_loan

* ============================== 2SLS回归 ==============================
eststo clear

* ── 模型1：原Bartik（全国GF增长 × 基期fin）──
eststo IV_fin: xtivreg $y ($x_core = IV_bartik_fin) $controls i.Year, ///
    fe vce(cluster city_id)
estadd local iv_method "Bartik-fin"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar first_f = first_f_fin

* ── 模型2：替换暴露项Bartik（全国GF增长 × 基期lnLoan）──
eststo IV_loan: xtivreg $y ($x_core = IV_bartik_lnLoan) $controls i.Year, ///
    fe vce(cluster city_id)
estadd local iv_method "Bartik-lnLoan"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar first_f = first_f_loan

* ── OLS回归（相同主样本设定）──
eststo OLS: xtreg $y $x_core $controls i.Year, ///
    fe vce(cluster city_id)
estadd local iv_method "OLS"
estadd local city_fe "Yes"
estadd local year_fe "Yes"
estadd scalar first_f = .

* ============================== 报告关键结果 ==============================
estimates restore IV_fin
display as result _n "===== 2SLS结果：Bartik-fin ====="
display as result "GF系数 = " %9.4f _b[$x_core]
display as result "GF标准误 = " %9.4f _se[$x_core]
display as result "GF的p值 = " %9.4f 2*normal(-abs(_b[$x_core]/_se[$x_core]))
display as result "第一阶段F = " %9.3f first_f_fin

estimates restore IV_loan
display as result _n "===== 2SLS结果：Bartik-lnLoan ====="
display as result "GF系数 = " %9.4f _b[$x_core]
display as result "GF标准误 = " %9.4f _se[$x_core]
display as result "GF的p值 = " %9.4f 2*normal(-abs(_b[$x_core]/_se[$x_core]))
display as result "第一阶段F = " %9.3f first_f_loan

* ============================== 输出回归表格 ==============================
esttab IV_fin IV_loan OLS using "$output_path/内生性3_BartikIV_替换lnLoan.rtf", ///
    replace ///
    keep(GF $controls) ///
    b(%9.4f) se(%9.4f) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w first_f city_fe year_fe iv_method, ///
        fmt(%9.0f %9.4f %9.3f %s %s %s) ///
        labels("观测值" "R²(within)" "第一阶段F值" ///
               "城市固定效应" "年份固定效应" "估计方法")) ///
    mtitles("Bartik-fin" "Bartik-lnLoan" "OLS") ///
    title("内生性检验：Bartik IV替换暴露项") ///
    addnotes("括号内为城市层面聚类稳健标准误" ///
             "*** p<0.01, ** p<0.05, * p<0.1" ///
             "Bartik-fin = 全国GF增长率(leave-one-out) × 2012年城市金融发展水平(fin)" ///
             "Bartik-lnLoan = 全国GF增长率(leave-one-out) × 2012年城市贷款规模(lnLoan)") ///
    compress nogaps

esttab IV_fin IV_loan OLS using "$output_path/内生性3_BartikIV_替换lnLoan.csv", ///
    replace ///
    keep(GF $controls) ///
    b(%9.4f) se(%9.4f) star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2_w first_f city_fe year_fe iv_method, ///
        fmt(%9.0f %9.4f %9.3f %s %s %s) ///
        labels("N" "R2_within" "First_Stage_F" "City_FE" "Year_FE" "Method")) ///
    mtitles("Bartik_fin" "Bartik_lnLoan" "OLS") ///
    compress nogaps plain

display as result _n "内生性检验完成 → $output_path/内生性3_BartikIV_替换lnLoan.rtf"

log close

