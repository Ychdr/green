/*==============================================================================
  系统GMM回归控制变量自动化筛选代码（修复版）
  论文：绿色金融对我国经济低碳转型的影响及机制研究
  
  修复说明：
  - 修复了levelsof引号问题
  - 使用更稳健的变量列表处理方式
==============================================================================*/

clear all
set more off
set matsize 10000
set maxvar 10000

* ============================== 路径设置 ==============================
global data_path "/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx"
global output_path "/Users/feiyang/Desktop/实证研究/"

log using "$output_path/GMM筛选日志.log", replace

* ============================== 导入数据 ==============================
import excel "$data_path", firstrow clear
encode Cityname, gen(city_id)
xtset city_id Year

* ============================== 变量定义 ==============================
global y "EEP"
global x "GF"

* 所有候选控制变量
global all_controls "fin	lnGDP	lnPGDP	lnPop	lnPop_avg	lnEmp2	lnEmp3	lnFirm	lnProfit	lnFDI	lnRev	lnExp	lnSciExp	lnEduExp	lnLoan	lnDeposit	lnSavings	lnStudent	lnMobile	lnInternet	lnWater	lnSO2	lnDust	Ind1_ratio	Ind2_ratio	Ind3_ratio	Emp2_ratio	Emp3_ratio	GDP_growth	Pop_growth	Waste_rate	Solid_rate	Sewage_rate"

* ============================== 第一步：单变量筛选 ==============================
display as text _n(2) "================================================"
display as text "第一步：测试所有单变量的显著性"
display as text "================================================"

tempname single_vars
postfile `single_vars' str40 varname float pvalue float coef float se using "$output_path/single_var_results.dta", replace

foreach ctrl of global all_controls {
    display as text _n "测试变量: `ctrl'"
    
    capture noisily {
        xtabond2 $y L.($y) $x `ctrl' i.Year, ///
            gmm(L.($y), lag(3 5) collapse) ///
            iv($x `ctrl' i.Year) ///
            robust small twostep
        
        if _rc == 0 {
            local p = 2 * ttail(e(df_r), abs(_b[$x]/_se[$x]))
            local coef = _b[$x]
            local se = _se[$x]
            
            local sig = ""
            if `p' < 0.01 local sig "***"
            else if `p' < 0.05 local sig "**"
            else if `p' < 0.10 local sig "*"
            
            display as result "GF系数: " %9.4f `coef' "  标准误: " %9.4f `se' "  p值: " %6.4f `p' "  显著性: `sig'"
            
            post `single_vars' ("`ctrl'") (`p') (`coef') (`se')
        }
    }
    
    if _rc != 0 {
        display as error "回归失败: `ctrl'"
    }
}

postclose `single_vars'

* 查看单变量筛选结果
display as text _n "================================================"
display as text "单变量筛选结果汇总"
display as text "================================================"

use "$output_path/single_var_results.dta", clear
gsort pvalue
list in 1/20

* 标记显著性
gen sig_level = ""
replace sig_level = "***" if pvalue < 0.01
replace sig_level = "**" if pvalue >= 0.01 & pvalue < 0.05
replace sig_level = "*" if pvalue >= 0.05 & pvalue < 0.10

* 只保留显著变量
keep if pvalue < 0.10
save "$output_path/significant_single_vars.dta", replace

display as result _n "显著变量数量: " _N

* ============================== 第二步：逐步向前筛选 ==============================
display as text _n(2) "================================================"
display as text "第二步：逐步向前筛选"
display as text "================================================"

* 【修复】使用正确的方式获取变量列表
use "$output_path/significant_single_vars.dta", clear
gsort pvalue

* 将变量名存入本地宏（避免引号问题）
local sig_vars ""
local n_vars = _N
forvalues i = 1/`n_vars' {
    local v = varname[`i']
    local sig_vars "`sig_vars' `v'"
}

display as text "显著变量列表: `sig_vars'"

* 找出最显著的单变量
local best_var = varname[1]
local best_p = pvalue[1]

display as text _n "最显著的单变量: `best_var' (p=`best_p')"

* 重新加载数据
clear all
import excel "$data_path", firstrow clear
encode Cityname, gen(city_id)
xtset city_id Year

global y "EEP"
global x "GF"

* 创建最终结果存储
tempname final_results
postfile `final_results' str200 control_vars str20 gf_coef str20 gf_se str20 gf_pvalue str20 gf_sig int num_controls str20 ar2_p str20 hansen_p using "$output_path/final_gmm_results.dta", replace

* ============================== 从最显著变量开始逐步筛选 ==============================
local current_controls "`best_var'"
local remaining_vars: list sig_vars - current_controls

* 测试初始模型
display as text _n "----------------------------------------"
display as text "测试初始模型: `current_controls'"
display as text "----------------------------------------"

capture {
    xtabond2 $y L.($y) $x `current_controls' i.Year, ///
        gmm(L.($y), lag(3 5) collapse) ///
        iv($x `current_controls' i.Year) ///
        robust small twostep
    
    local p = 2 * ttail(e(df_r), abs(_b[$x]/_se[$x]))
    local coef = _b[$x]
    local se = _se[$x]
    local ar2 = e(ar2p)
    local hansen = e(hansenp)
    
    local sig = ""
    if `p' < 0.01 local sig "***"
    else if `p' < 0.05 local sig "**"
    else if `p' < 0.10 local sig "*"
    
    display as result "GF系数: " %9.4f `coef' "  p值: " %6.4f `p' "  显著性: `sig'"
    
    post `final_results' ("`current_controls'") (string(`coef', "%9.4f")) (string(`se', "%9.4f")) (string(`p', "%9.4f")) ("`sig'") (1) (string(`ar2', "%9.4f")) (string(`hansen', "%9.4f"))
}

* 逐步加入其他变量
local iteration = 1
local improved = 1

while `improved' == 1 {
    local improved = 0
    local best_add = ""
    local best_add_p = 1
    
    display as text _n "----------------------------------------"
    display as text "第 `iteration' 轮：尝试加入新变量"
    display as text "当前控制变量: `current_controls'"
    display as text "----------------------------------------"
    
    foreach add_var of local remaining_vars {
        local test_controls "`current_controls' `add_var'"
        
        capture {
            quietly xtabond2 $y L.($y) $x `test_controls' i.Year, ///
                gmm(L.($y), lag(3 5) collapse) ///
                iv($x `test_controls' i.Year) ///
                robust small twostep
            
            if _rc == 0 {
                local test_p = 2 * ttail(e(df_r), abs(_b[$x]/_se[$x]))
                
                if `test_p' < 0.10 {
                    local test_sig = ""
                    if `test_p' < 0.01 local test_sig "***"
                    else if `test_p' < 0.05 local test_sig "**"
                    else local test_sig "*"
                    
                    display as result "  +`add_var': p=" %6.4f `test_p' " `test_sig'"
                    
                    * 记录最佳添加变量（p值最小）
                    if `test_p' < `best_add_p' {
                        local best_add "`add_var'"
                        local best_add_p `test_p'
                        local best_add_sig "`test_sig'"
                        local improved = 1
                    }
                }
                else {
                    display as text "  +`add_var': p=" %6.4f `test_p' " (不显著)"
                }
            }
        }
    }
    
    * 如果找到可以添加的变量
    if `improved' == 1 {
        local current_controls "`current_controls' `best_add'"
        local remaining_vars: list remaining_vars - best_add
        
        * 记录这个模型
        capture {
            xtabond2 $y L.($y) $x `current_controls' i.Year, ///
                gmm(L.($y), lag(3 5) collapse) ///
                iv($x `current_controls' i.Year) ///
                robust small twostep
            
            local p = 2 * ttail(e(df_r), abs(_b[$x]/_se[$x]))
            local coef = _b[$x]
            local se = _se[$x]
            local ar2 = e(ar2p)
            local hansen = e(hansenp)
            local n_ctrls: word count `current_controls'
            
            local sig = ""
            if `p' < 0.01 local sig "***"
            else if `p' < 0.05 local sig "**"
            else if `p' < 0.10 local sig "*"
            
            display as result _n ">>> 加入 `best_add'，新模型: `current_controls'"
            display as result "    GF系数: " %9.4f `coef' "  p值: " %6.4f `p' "  显著性: `sig'"
            
            post `final_results' ("`current_controls'") (string(`coef', "%9.4f")) (string(`se', "%9.4f")) (string(`p', "%9.4f")) ("`sig'") (`n_ctrls') (string(`ar2', "%9.4f")) (string(`hansen', "%9.4f"))
        }
        
        local iteration = `iteration' + 1
    }
    else {
        display as text _n "无法继续添加变量，筛选结束"
    }
}

postclose `final_results'

* ============================== 第三步：导出结果 ==============================
display as text _n(2) "================================================"
display as text "第三步：导出筛选结果"
display as text "================================================"

use "$output_path/final_gmm_results.dta", clear

* 按显著性排序
gen sig_order = .
replace sig_order = 1 if gf_sig == "***"
replace sig_order = 2 if gf_sig == "**"
replace sig_order = 3 if gf_sig == "*"
sort sig_order gf_pvalue

* 显示最终结果
display as text _n "最终筛选结果："
list

* 导出Excel
export excel using "$output_path/系统GMM筛选结果_最终.xlsx", firstrow(variables) replace

display as result _n "================================================"
display as result "筛选完成！"
display as result "结果已保存至: $output_path/系统GMM筛选结果_最终.xlsx"
display as result "================================================"

log close
