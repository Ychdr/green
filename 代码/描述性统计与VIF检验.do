/*==============================================================================
  描述性统计与多重共线性检验（VIF）
  ──────────────────────────────────────────────────────────────────────────────
  功能：
    1. 描述性统计（均值、标准差、最小值、最大值）
    2. 相关系数矩阵（Pearson）
    3. VIF 检验（方差膨胀因子）
  
  使用方法：
    1. 修改下方 ★ 标记处的变量列表
    2. 修改路径
    3. 运行：do 描述性统计与VIF检验.do
==============================================================================*/

clear all
set more off
set matsize 10000
set maxvar 10000

* ============================== 路径设置 ==============================
* ★ 请根据实际路径修改 ★
global data_path "/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx"
global output_path "/Users/feiyang/Desktop/实证研究/"

log using "$output_path/描述性统计与VIF检验.log", replace

* ============================== 导入数据 ==============================
import excel "$data_path", firstrow clear
encode Cityname, gen(city_id)
xtset city_id Year

* ============================== 变量定义 ==============================
* ★ 在此处添加或删除变量，所有后续分析将自动更新 ★
global varlist "EEP GF GFP CEI GTE GTI ADV PCR GDP_growth lnFDI Solid_rate lnWater Ind3_ratio Pop_growth Waste_rate fin"



* ============================== 1. 描述性统计 ==============================
display as result _n "========== 1. 描述性统计 =========="

* 使用 estpost + esttab 导出标准化表格
estpost summarize $varlist, detail

* 导出 RTF 表格（适合Word）
esttab using "$output_path/描述性统计.rtf", replace ///
    cells("count mean sd p50 min max") ///
    title("表1 描述性统计") ///
    nonumber nomtitle ///
    collabels("观测值" "均值" "标准差" "中位数" "最小值" "最大值") ///
    label ///
    addnotes("数据来源：作者整理计算")

* 导出 CSV 表格（适合Excel/R/Python）
esttab using "$output_path/描述性统计.csv", replace ///
    cells("count mean sd p50 min max") ///
    plain ///
    collabels("N" "Mean" "SD" "Median" "Min" "Max") ///
    label ///


display as result "描述性统计表格已导出 → $output_path/描述性统计.rtf & .csv"

* ============================== 2. 相关系数矩阵 ==============================
display as result _n "========== 2. 相关系数矩阵 =========="

* 计算相关系数矩阵
estpost correlate $varlist, matrix listwise

* 导出 RTF 表格（带显著性星号）
esttab using "$output_path/相关系数矩阵.rtf", replace ///
    unstack not noobs compress ///
    b(%9.3f) star(* 0.10 ** 0.05 *** 0.01) ///
    title("表2 相关系数矩阵") ///
    addnotes("对角线为Pearson相关系数" "* p<0.1, ** p<0.05, *** p<0.01")

* 导出 CSV
correlate $varlist
matrix C = r(C)
matlist C

* 使用 esttab 导出 CSV 格式相关系数
esttab matrix(C) using "$output_path/相关系数矩阵.csv", replace ///
     ///
    title("Correlation Matrix")

display as result "相关系数矩阵已导出 → $output_path/相关系数矩阵.rtf & .csv"

* ============================== 3. VIF 检验 ==============================
display as result _n "========== 3. VIF 检验（方差膨胀因子）=========="

* 运行辅助回归以计算 VIF
* 以第一个变量为被解释变量，其余为解释变量，循环计算
local n_vars : word count $varlist
local depvar : word 1 of $varlist

* 创建 VIF 结果矩阵
matrix vif_results = J(`n_vars', 2, .)
matrix rownames vif_results = $varlist
matrix colnames vif_results = "Tolerance" "VIF"

local i = 1
foreach var of varlist $varlist {
    * 构建该变量的辅助回归解释变量列表（排除自身）
    local rhs ""
    foreach v of varlist $varlist {
        if "`v'" != "`var'" {
            local rhs `rhs' `v'
        }
    }
    
    * 运行辅助回归
    quietly reg `var' `rhs'
    
    * 计算 Tolerance 和 VIF
    local r2 = e(r2)
    local tolerance = 1 - `r2'
    local vif = 1 / `tolerance'
    
    matrix vif_results[`i', 1] = `tolerance'
    matrix vif_results[`i', 2] = `vif'
    
    display as text "`var': Tolerance = " %9.4f `tolerance' ", VIF = " %9.4f `vif'
    
    local ++i
}

* 导出 VIF 结果 RTF
esttab matrix(vif_results) using "$output_path/VIF检验.rtf", replace ///
    title("表3 VIF 检验结果") ///
    addnotes("Tolerance < 0.1 或 VIF > 10 表明存在严重多重共线性" ///
             "Tolerance < 0.2 或 VIF > 5 表明存在较强多重共线性") ///
    compress

* 导出 VIF 结果 CSV
esttab matrix(vif_results) using "$output_path/VIF检验.csv", replace ///
    ///
    title("VIF Test Results")

display as result _n "VIF 检验表格已导出 → $output_path/VIF检验.rtf & .csv"

* ============================== 4. 多重共线性诊断摘要 ==============================
display as result _n "========== 4. 多重共线性诊断摘要 =========="

local has_collinearity = 0
local i = 1
foreach var of varlist $varlist {
    local vif = vif_results[`i', 2]
    if `vif' > 10 {
        display as error "警告：`var' 的 VIF = " %9.4f `vif' " > 10，存在严重多重共线性！"
        local has_collinearity = 1
    }
    else if `vif' > 5 {
        display as text "注意：`var' 的 VIF = " %9.4f `vif' " > 5，存在较强多重共线性"
        local has_collinearity = 1
    }
    local ++i
}

if `has_collinearity' == 0 {
    display as result "✓ 所有变量 VIF 均 ≤ 5，不存在多重共线性问题"
}

* ============================== 5. 综合输出（可选：使用 asdoc） ==============================
* 如果安装了 asdoc，可以生成更美观的 Word 文档
* ssc install asdoc, replace
* asdoc sum $varlist, save($output_path/描述性统计_asdoc.doc) replace stat(N mean sd min max) dec(4) title(描述性统计)

log close
display as result _n "全部完成！输出文件保存在：$output_path"
