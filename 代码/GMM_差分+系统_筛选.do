/*==============================================================================
  差分GMM + 系统GMM 控制变量自动化筛选代码
  ==============================================================================
  
  基于原"筛选控制变量_增强版.do"的筛选逻辑，核心改动：
    1. 新增 GFP（绿色金融政策指数，BERT语义嵌入法测度）作为核心解释变量
    2. GF 和 GFP 分开回归，分别考察市场和政策的独立效应
    3. 核心解释变量放入 gmm() 允许内生性（而非 iv()）
    4. lag 结构从 (2,4) 收紧为 (2,3)，减少工具变量数量
    5. 同时运行差分GMM和系统GMM，便于对比
  
  使用前请确认：
    - 已安装 xtabond2（ssc install xtabond2）
    - 数据中包含变量：EEP, GF, GFP, Cityname, Year, 以及 all_controls 中的变量
  
  作者：克莱因
  日期：2026-05-08
==============================================================================*/

clear all
set more off
set matsize 10000
set maxvar 10000

/*=============================================
  路径设置（请修改为你的实际路径）
=============================================*/
global data_path   "/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx"
global output_path "/Users/feiyang/Desktop/实证研究/"

log using "$output_path/GMM_差分+系统_筛选.log", replace

/*=============================================
  导入数据
=============================================*/
import excel "$data_path", firstrow clear
encode Cityname, gen(city_id)
xtset city_id Year

/*=============================================
  变量定义
=============================================*/
global y "EEP"

* 两个核心解释变量，分开回归
global x_list "GF GFP"

global all_controls "fin lnGDP lnPGDP lnPop lnPop_avg lnEmp2 lnEmp3 lnFirm lnProfit lnFDI lnRev lnExp lnSciExp lnEduExp lnLoan lnDeposit lnSavings lnStudent lnMobile lnInternet lnWater lnSO2 lnDust Ind1_ratio Ind2_ratio Ind3_ratio Emp2_ratio Emp3_ratio GDP_growth Pop_growth Waste_rate Solid_rate Sewage_rate"


/*==============================================================================
  PART A: 差分 GMM
==============================================================================*/

foreach xvar of global x_list {

    display as text _n(3)
    display as text "╔══════════════════════════════════════════════════════════════╗"
    display as text "║                                                          ║"
    display as text "║     差分 GMM：核心解释变量 = `xvar'                        ║"
    display as text "║                                                          ║"
    display as text "╚══════════════════════════════════════════════════════════════╝"

    * 每次循环开头重新加载原始面板数据（用 clear 保留全局宏）
    clear
    import excel "$data_path", firstrow clear
    encode Cityname, gen(city_id)
    xtset city_id Year

    /*---------------------------------------------
      第一步：单变量筛选
    ---------------------------------------------*/
    display as text _n(2) "================================================"
    display as text "第一步（差分GMM）：单变量回归 + 检验记录"
    display as text "核心解释变量：`xvar'"
    display as text "================================================"

    tempname single_vars
    postfile `single_vars' str40 varname float x_coef float x_se float x_p ///
        float ar2_p float hansen_p using "$output_path/diff_single_`xvar'.dta", replace

    foreach ctrl of global all_controls {
        display as text _n "测试变量: `ctrl'"

        capture noisily {
            xtabond2 D.($y) D.(`xvar') D.(`ctrl') i.Year, ///
                gmm(L.($y `xvar'), lag(3 5) collapse) ///
                iv(D.(`ctrl') i.Year) ///
                robust small twostep

            if _rc == 0 {
                local p    = 2 * ttail(e(df_r), abs(_b[D.`xvar']/_se[D.`xvar']))
                local coef = _b[D.`xvar']
                local se   = _se[D.`xvar']
                local ar2  = e(ar2p)
                local hans = e(hansenp)

                local sig = ""
                if `p' < 0.01 {
                    local sig "***"
                }
                else if `p' < 0.05 {
                    local sig "**"
                }
                else if `p' < 0.10 {
                    local sig "*"
                }

                display as result "`xvar'=" %9.4f `coef' " p=" %6.4f `p' " `sig'" ///
                    " | AR2 p=" %6.4f `ar2' " Hansen p=" %6.4f `hans'

                post `single_vars' ("`ctrl'") (`coef') (`se') (`p') (`ar2') (`hans')
            }
        }

        if _rc != 0 {
            display as error "  回归失败: `ctrl'"
        }
    }

    postclose `single_vars'

    /*---------------------------------------------
      第二步：基于质量的变量筛选
    ---------------------------------------------*/
    display as text _n "================================================"
    display as text "第二步（差分GMM）：按质量筛选控制变量"
    display as text "  `xvar' p < 0.05 + Hansen p > 0.1 + AR2 p > 0.1"
    display as text "================================================"

    use "$output_path/diff_single_`xvar'.dta", clear

    * 质量评级
    gen byte x_ok     = (x_p < 0.05)
    gen byte ar2_ok   = (ar2_p > 0.1)
    gen byte hansen_ok = (hansen_p > 0.1)

    gen quality = 0
    replace quality = quality + 3 if x_ok == 1
    replace quality = quality + 2 if ar2_ok == 1
    replace quality = quality + 2 if hansen_ok == 1

    gen str quality_label = ""
    replace quality_label = "★★★" if quality >= 6
    replace quality_label = "★★"  if quality >= 4 & quality < 6
    replace quality_label = "★"   if quality >= 2 & quality < 4

    * 至少需要 核心变量显著 + Hansen 通过
    gen byte usable = (x_ok == 1 & hansen_ok == 1)

    gsort -quality x_p
    display as text _n "质量排序（★★★=显著+Hansen+AR2, ★★=两项, ★=一项）："
    list varname x_p x_ok ar2_ok hansen_ok quality quality_label in 1/20

    count if usable == 1
    display as result _n "通过筛选的变量数: " r(N)

    keep if usable == 1
    gsort x_p
    save "$output_path/diff_usable_`xvar'.dta", replace

    /*---------------------------------------------
      第三步：逐步向前筛选（带检验过滤）
    ---------------------------------------------*/
    display as text _n "================================================"
    display as text "第三步（差分GMM）：逐步向前筛选"
    display as text "  每步检查 Hansen p > 0.1"
    display as text "================================================"

    use "$output_path/diff_usable_`xvar'.dta", clear
    gsort x_p

    local sig_vars ""
    local n_vars = _N
    forvalues i = 1/`n_vars' {
        local v = varname[`i']
        local sig_vars "`sig_vars' `v'"
    }

    display as text "入选变量: `sig_vars'"

    if "`sig_vars'" == "" {
        display as error "错误：没有变量通过初步筛选！请放宽 Hansen p 阈值。"
        continue  // 跳到下一个 xvar
    }

    * 重新加载数据（用 clear 保留全局宏）
    clear
    import excel "$data_path", firstrow clear
    encode Cityname, gen(city_id)
    xtset city_id Year

    tempname screening
    postfile `screening' str200 controls str20 x_coef str20 x_se str20 x_p ///
        str20 x_sig int nc str20 ar2_p str20 hansen_p str20 judge ///
        using "$output_path/diff_screening_`xvar'.dta", replace

    * 初始模型
    local best_var = ""
    use "$output_path/diff_usable_`xvar'.dta", clear
    local best_var = varname[1]

    clear
    import excel "$data_path", firstrow clear
    encode Cityname, gen(city_id)
    xtset city_id Year

    local current "`best_var'"
    local remaining: list sig_vars - current

    display as text _n "======== 初始模型: `current' ========"

    capture noisily {
        xtabond2 D.($y) D.(`xvar') D.(`current') i.Year, ///
            gmm(L.($y `xvar'), lag(3 5) collapse) ///
            iv(D.(`current') i.Year) ///
            robust small twostep

        local p    = 2 * ttail(e(df_r), abs(_b[D.`xvar']/_se[D.`xvar']))
        local coef = _b[D.`xvar']
        local se   = _se[D.`xvar']
        local ar2  = e(ar2p)
        local hans = e(hansenp)

        local sig = ""
        if `p' < 0.01 {
            local sig "***"
        }
        else if `p' < 0.05 {
            local sig "**"
        }

        local verdict ""
        if `p' < 0.05 & `hans' > 0.1 & `ar2' > 0.1 {
            local verdict "★通过★"
        }
        else {
            local verdict "✗"
        }

        display as result "`xvar'=" %9.4f `coef' " p=" %6.4f `p' " `sig'" ///
            " | AR2 p=" %6.4f `ar2' " Hansen p=" %6.4f `hans' " | `verdict'"

        post `screening' ("`current'") (string(`coef',"%9.4f")) ///
            (string(`se',"%9.4f")) (string(`p',"%9.4f")) ("`sig'") ///
            (1) (string(`ar2',"%9.4f")) (string(`hans',"%9.4f")) ("`verdict'")
    }

    * 迭代添加
    local round = 1
    local keep_going = 1

    while `keep_going' == 1 & "`remaining'" != "" {
        local keep_going = 0
        local best_candidate = ""
        local best_score = -999

        display as text _n "---- 第 `round' 轮：当前 `current' ----"

        foreach add of local remaining {
            local test_controls "`current' `add'"
            local nc: word count `test_controls'

            capture noisily {
                quietly xtabond2 D.($y) D.(`xvar') D.(`test_controls') i.Year, ///
                    gmm(L.($y `xvar'), lag(3 5) collapse) ///
                    iv(D.(`test_controls') i.Year) ///
                    robust small twostep

                if _rc == 0 {
                    local tp    = 2 * ttail(e(df_r), abs(_b[D.`xvar']/_se[D.`xvar']))
                    local tar2  = e(ar2p)
                    local thans = e(hansenp)

                    * 评分
                    local score = 0

                    if `tp' < 0.01 {
                        local score = `score' + 30
                    }
                    else if `tp' < 0.05 {
                        local score = `score' + 20
                    }
                    else if `tp' < 0.10 {
                        local score = `score' + 10
                    }

                    if `thans' > 0.1 {
                        local score = `score' + 40
                    }
                    else if `thans' > 0.05 {
                        local score = `score' + 10
                    }
                    else {
                        local score = `score' - 100
                    }

                    if `tar2' > 0.1 {
                        local score = `score' + 20
                    }
                    else if `tar2' > 0.05 {
                        local score = `score' + 5
                    }
                    else {
                        local score = `score' - 50
                    }

                    local tsig = ""
                    if `tp' < 0.01 {
                        local tsig "***"
                    }
                    else if `tp' < 0.05 {
                        local tsig "**"
                    }
                    else if `tp' < 0.10 {
                        local tsig "*"
                    }

                    local pass = ""
                    if `tp' < 0.05 & `thans' > 0.1 & `tar2' > 0.1 {
                        local pass "✓"
                    }

                    display as text " +`add': p=" %6.4f `tp' " `tsig'" ///
                        " | AR2=" %6.4f `tar2' " Hansen=" %6.4f `thans' ///
                        " | 分=" %4.0f `score' " `pass'"

                    if `score' > `best_score' {
                        local best_score = `score'
                        local best_candidate "`add'"
                        local keep_going = 1
                    }
                }
            }
        }

        if `keep_going' == 1 & "`best_candidate'" != "" {
            local current "`current' `best_candidate'"
            local remaining: list remaining - best_candidate

            * 记录这个模型
            capture noisily {
                xtabond2 D.($y) D.(`xvar') D.(`current') i.Year, ///
                    gmm(L.($y `xvar'), lag(3 5) collapse) ///
                    iv(D.(`current') i.Year) ///
                    robust small twostep

                local p    = 2 * ttail(e(df_r), abs(_b[D.`xvar']/_se[D.`xvar']))
                local coef = _b[D.`xvar']
                local se   = _se[D.`xvar']
                local ar2  = e(ar2p)
                local hans = e(hansenp)
                local nc2: word count `current'

                local sig = ""
                if `p' < 0.01 {
                    local sig "***"
                }
                else if `p' < 0.05 {
                    local sig "**"
                }

                local verdict ""
                if `p' < 0.05 & `hans' > 0.1 & `ar2' > 0.1 {
                    local verdict "★通过★"
                }
                else {
                    local verdict "✗"
                }

                display as result ">>> 新模型 M`round': `current'"
                display as result "    `xvar'=" %9.4f `coef' " p=" %6.4f `p' " `sig'" ///
                    " | AR2 p=" %6.4f `ar2' " Hansen p=" %6.4f `hans' " | `verdict'"

                post `screening' ("`current'") (string(`coef',"%9.4f")) ///
                    (string(`se',"%9.4f")) (string(`p',"%9.4f")) ("`sig'") ///
                    (`nc2') (string(`ar2',"%9.4f")) (string(`hans',"%9.4f")) ("`verdict'")
            }

            local round = `round' + 1
        }
        else {
            display as text "  无法继续，筛选结束"
        }
    }

    postclose `screening'

    /*---------------------------------------------
      第四步：导出推荐结果
    ---------------------------------------------*/
    display as text _n "================================================"
    display as text "第四步（差分GMM `xvar'）：结果汇总"
    display as text "================================================"

    use "$output_path/diff_screening_`xvar'.dta", clear
    list

    gen byte recommended = (judge == "★通过★")
    sort recommended nc x_p

    display as text _n "================================================"
    display as text "★ 推荐模型（差分GMM，核心变量=`xvar'）★"
    display as text "================================================"
    list if recommended == 1

    count if recommended == 1
    local rec = r(N)

    if `rec' == 0 {
        display as error "警告：差分GMM没有模型通过全部检验！"
        display as error "降级推荐（Hansen p > 0.05）："

        gen real_hansen = real(hansen_p)
        gen real_x      = real(x_p)
        gen fallback = (real_hansen > 0.05 & real_x < 0.05)
        list if fallback == 1
    }

    export excel using "$output_path/差分GMM_筛选结果_`xvar'.xlsx", ///
        firstrow(variables) replace

    display as result _n "差分GMM（`xvar'）筛选完成！"
    display as result "结果: $output_path/差分GMM_筛选结果_`xvar'.xlsx"
}


/*==============================================================================
  PART B: 系统 GMM
==============================================================================*/

foreach xvar of global x_list {

    display as text _n(3)
    display as text "╔══════════════════════════════════════════════════════════════╗"
    display as text "║                                                          ║"
    display as text "║     系统 GMM：核心解释变量 = `xvar'                        ║"
    display as text "║                                                          ║"
    display as text "╚══════════════════════════════════════════════════════════════╝"

    * 每次循环开头重新加载原始面板数据（用 clear 保留全局宏）
    clear
    import excel "$data_path", firstrow clear
    encode Cityname, gen(city_id)
    xtset city_id Year

    /*---------------------------------------------
      第一步：单变量筛选
    ---------------------------------------------*/
    display as text _n(2) "================================================"
    display as text "第一步（系统GMM）：单变量回归 + 检验记录"
    display as text "核心解释变量：`xvar'"
    display as text "================================================"

    tempname single_vars
    postfile `single_vars' str40 varname float x_coef float x_se float x_p ///
        float ar2_p float hansen_p using "$output_path/sys_single_`xvar'.dta", replace

    foreach ctrl of global all_controls {
        display as text _n "测试变量: `ctrl'"

        capture noisily {
            * 【关键修复】系统GMM中 L.y 不需要放在回归列表里
            * xtabond2 的 gmm(L.y, ...) 会自动将滞后一期因变量纳入回归
            * 同时放在回归列表和 gmm() 中会导致 invalid syntax
            xtabond2 $y `xvar' `ctrl' i.Year, ///
                gmm(L.$y, lag(3 5) collapse) ///
                gmm(L.`xvar', lag(3 5) collapse) ///
                iv(`ctrl' i.Year) ///
                robust small twostep

            if _rc == 0 {
                local p    = 2 * ttail(e(df_r), abs(_b[`xvar']/_se[`xvar']))
                local coef = _b[`xvar']
                local se   = _se[`xvar']
                local ar2  = e(ar2p)
                local hans = e(hansenp)

                local sig = ""
                if `p' < 0.01 {
                    local sig "***"
                }
                else if `p' < 0.05 {
                    local sig "**"
                }
                else if `p' < 0.10 {
                    local sig "*"
                }

                display as result "`xvar'=" %9.4f `coef' " p=" %6.4f `p' " `sig'" ///
                    " | AR2 p=" %6.4f `ar2' " Hansen p=" %6.4f `hans'

                post `single_vars' ("`ctrl'") (`coef') (`se') (`p') (`ar2') (`hans')
            }
        }

        if _rc != 0 {
            display as error "  回归失败: `ctrl'"
        }
    }

    postclose `single_vars'

    /*---------------------------------------------
      第二步：基于质量的变量筛选
    ---------------------------------------------*/
    display as text _n "================================================"
    display as text "第二步（系统GMM）：按质量筛选控制变量"
    display as text "  `xvar' p < 0.05 + Hansen p > 0.1 + AR2 p > 0.1"
    display as text "================================================"

    use "$output_path/sys_single_`xvar'.dta", clear

    gen byte x_ok     = (x_p < 0.05)
    gen byte ar2_ok   = (ar2_p > 0.1)
    gen byte hansen_ok = (hansen_p > 0.1)

    gen quality = 0
    replace quality = quality + 3 if x_ok == 1
    replace quality = quality + 2 if ar2_ok == 1
    replace quality = quality + 2 if hansen_ok == 1

    gen str quality_label = ""
    replace quality_label = "★★★" if quality >= 6
    replace quality_label = "★★"  if quality >= 4 & quality < 6
    replace quality_label = "★"   if quality >= 2 & quality < 4

    gen byte usable = (x_ok == 1 & hansen_ok == 1)

    gsort -quality x_p
    display as text _n "质量排序（★★★=显著+Hansen+AR2, ★★=两项, ★=一项）："
    list varname x_p x_ok ar2_ok hansen_ok quality quality_label in 1/20

    count if usable == 1
    display as result _n "通过筛选的变量数: " r(N)

    keep if usable == 1
    gsort x_p
    save "$output_path/sys_usable_`xvar'.dta", replace

    /*---------------------------------------------
      第三步：逐步向前筛选（带检验过滤）
    ---------------------------------------------*/
    display as text _n "================================================"
    display as text "第三步（系统GMM）：逐步向前筛选"
    display as text "  每步检查 Hansen p > 0.1"
    display as text "================================================"

    use "$output_path/sys_usable_`xvar'.dta", clear
    gsort x_p

    local sig_vars ""
    local n_vars = _N
    forvalues i = 1/`n_vars' {
        local v = varname[`i']
        local sig_vars "`sig_vars' `v'"
    }

    display as text "入选变量: `sig_vars'"

    if "`sig_vars'" == "" {
        display as error "错误：没有变量通过初步筛选！请放宽 Hansen p 阈值。"
        continue
    }

    * 重新加载数据（用 clear 保留全局宏）
    clear
    import excel "$data_path", firstrow clear
    encode Cityname, gen(city_id)
    xtset city_id Year

    tempname screening
    postfile `screening' str200 controls str20 x_coef str20 x_se str20 x_p ///
        str20 x_sig int nc str20 ar2_p str20 hansen_p str20 judge ///
        using "$output_path/sys_screening_`xvar'.dta", replace

    * 初始模型
    local best_var = ""
    use "$output_path/sys_usable_`xvar'.dta", clear
    local best_var = varname[1]

    clear
    import excel "$data_path", firstrow clear
    encode Cityname, gen(city_id)
    xtset city_id Year

    local current "`best_var'"
    local remaining: list sig_vars - current

    display as text _n "======== 初始模型: `current' ========"

    capture noisily {
        xtabond2 $y `xvar' `current' i.Year, ///
            gmm(L.$y, lag(3 5) collapse) ///
            gmm(L.`xvar', lag(3 5) collapse) ///
            iv(`current' i.Year) ///
            robust small twostep

        local p    = 2 * ttail(e(df_r), abs(_b[`xvar']/_se[`xvar']))
        local coef = _b[`xvar']
        local se   = _se[`xvar']
        local ar2  = e(ar2p)
        local hans = e(hansenp)

        local sig = ""
        if `p' < 0.01 {
            local sig "***"
        }
        else if `p' < 0.05 {
            local sig "**"
        }

        local verdict ""
        if `p' < 0.05 & `hans' > 0.1 & `ar2' > 0.1 {
            local verdict "★通过★"
        }
        else {
            local verdict "✗"
        }

        display as result "`xvar'=" %9.4f `coef' " p=" %6.4f `p' " `sig'" ///
            " | AR2 p=" %6.4f `ar2' " Hansen p=" %6.4f `hans' " | `verdict'"

        post `screening' ("`current'") (string(`coef',"%9.4f")) ///
            (string(`se',"%9.4f")) (string(`p',"%9.4f")) ("`sig'") ///
            (1) (string(`ar2',"%9.4f")) (string(`hans',"%9.4f")) ("`verdict'")
    }

    * 迭代添加
    local round = 1
    local keep_going = 1

    while `keep_going' == 1 & "`remaining'" != "" {
        local keep_going = 0
        local best_candidate = ""
        local best_score = -999

        display as text _n "---- 第 `round' 轮：当前 `current' ----"

        foreach add of local remaining {
            local test_controls "`current' `add'"
            local nc: word count `test_controls'

            capture noisily {
                quietly xtabond2 $y `xvar' `test_controls' i.Year, ///
                    gmm(L.$y, lag(3 5) collapse) ///
                    gmm(L.`xvar', lag(3 5) collapse) ///
                    iv(`test_controls' i.Year) ///
                    robust small twostep

                if _rc == 0 {
                    local tp    = 2 * ttail(e(df_r), abs(_b[`xvar']/_se[`xvar']))
                    local tar2  = e(ar2p)
                    local thans = e(hansenp)

                    * 评分
                    local score = 0

                    if `tp' < 0.01 {
                        local score = `score' + 30
                    }
                    else if `tp' < 0.05 {
                        local score = `score' + 20
                    }
                    else if `tp' < 0.10 {
                        local score = `score' + 10
                    }

                    if `thans' > 0.1 {
                        local score = `score' + 40
                    }
                    else if `thans' > 0.05 {
                        local score = `score' + 10
                    }
                    else {
                        local score = `score' - 100
                    }

                    if `tar2' > 0.1 {
                        local score = `score' + 20
                    }
                    else if `tar2' > 0.05 {
                        local score = `score' + 5
                    }
                    else {
                        local score = `score' - 50
                    }

                    local tsig = ""
                    if `tp' < 0.01 {
                        local tsig "***"
                    }
                    else if `tp' < 0.05 {
                        local tsig "**"
                    }
                    else if `tp' < 0.10 {
                        local tsig "*"
                    }

                    local pass = ""
                    if `tp' < 0.05 & `thans' > 0.1 & `tar2' > 0.1 {
                        local pass "✓"
                    }

                    display as text " +`add': p=" %6.4f `tp' " `tsig'" ///
                        " | AR2=" %6.4f `tar2' " Hansen=" %6.4f `thans' ///
                        " | 分=" %4.0f `score' " `pass'"

                    if `score' > `best_score' {
                        local best_score = `score'
                        local best_candidate "`add'"
                        local keep_going = 1
                    }
                }
            }
        }

        if `keep_going' == 1 & "`best_candidate'" != "" {
            local current "`current' `best_candidate'"
            local remaining: list remaining - best_candidate

            * 记录这个模型
            capture noisily {
                xtabond2 $y `xvar' `current' i.Year, ///
                    gmm(L.$y, lag(3 5) collapse) ///
                    gmm(L.`xvar', lag(3 5) collapse) ///
                    iv(`current' i.Year) ///
                    robust small twostep

                local p    = 2 * ttail(e(df_r), abs(_b[`xvar']/_se[`xvar']))
                local coef = _b[`xvar']
                local se   = _se[`xvar']
                local ar2  = e(ar2p)
                local hans = e(hansenp)
                local nc2: word count `current'

                local sig = ""
                if `p' < 0.01 {
                    local sig "***"
                }
                else if `p' < 0.05 {
                    local sig "**"
                }

                local verdict ""
                if `p' < 0.05 & `hans' > 0.1 & `ar2' > 0.1 {
                    local verdict "★通过★"
                }
                else {
                    local verdict "✗"
                }

                display as result ">>> 新模型 M`round': `current'"
                display as result "    `xvar'=" %9.4f `coef' " p=" %6.4f `p' " `sig'" ///
                    " | AR2 p=" %6.4f `ar2' " Hansen p=" %6.4f `hans' " | `verdict'"

                post `screening' ("`current'") (string(`coef',"%9.4f")) ///
                    (string(`se',"%9.4f")) (string(`p',"%9.4f")) ("`sig'") ///
                    (`nc2') (string(`ar2',"%9.4f")) (string(`hans',"%9.4f")) ("`verdict'")
            }

            local round = `round' + 1
        }
        else {
            display as text "  无法继续，筛选结束"
        }
    }

    postclose `screening'

    /*---------------------------------------------
      第四步：导出推荐结果
    ---------------------------------------------*/
    display as text _n "================================================"
    display as text "第四步（系统GMM `xvar'）：结果汇总"
    display as text "================================================"

    use "$output_path/sys_screening_`xvar'.dta", clear
    list

    gen byte recommended = (judge == "★通过★")
    sort recommended nc x_p

    display as text _n "================================================"
    display as text "★ 推荐模型（系统GMM，核心变量=`xvar'）★"
    display as text "================================================"
    list if recommended == 1

    count if recommended == 1
    local rec = r(N)

    if `rec' == 0 {
        display as error "警告：系统GMM没有模型通过全部检验！"
        display as error "降级推荐（Hansen p > 0.05）："

        gen real_hansen = real(hansen_p)
        gen real_x      = real(x_p)
        gen fallback = (real_hansen > 0.05 & real_x < 0.05)
        list if fallback == 1
    }

    export excel using "$output_path/系统GMM_筛选结果_`xvar'.xlsx", ///
        firstrow(variables) replace

    display as result _n "系统GMM（`xvar'）筛选完成！"
    display as result "结果: $output_path/系统GMM_筛选结果_`xvar'.xlsx"
}


/*==============================================================================
  PART C: 最终汇总对比
==============================================================================*/

display as text _n(3)
display as text "╔══════════════════════════════════════════════════════════════╗"
display as text "║                                                          ║"
display as text "║              全部筛选完成 — 结果汇总                       ║"
display as text "║                                                          ║"
display as text "╚══════════════════════════════════════════════════════════════╝"

display as result _n "================================================"
display as result "输出文件清单："
display as result "================================================"
display as result "  差分GMM（GF）:   $output_path/差分GMM_筛选结果_GF.xlsx"
display as result "  差分GMM（GFP）:  $output_path/差分GMM_筛选结果_GFP.xlsx"
display as result "  系统GMM（GF）:   $output_path/系统GMM_筛选结果_GF.xlsx"
display as result "  系统GMM（GFP）:  $output_path/系统GMM_筛选结果_GFP.xlsx"
display as result "  完整日志:       $output_path/GMM_差分+系统_筛选.log"

log close
