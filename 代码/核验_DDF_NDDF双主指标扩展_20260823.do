/* A/B 独立重跑后逐值核验，并冻结最终结果。 */
version 18.0
clear all
set more off

global WORKTREE "/Users/feiyang/.codex/worktrees/7f46/实证研究"
global OUT "$WORKTREE/outputs/DDF_NDDF双主指标扩展_20260823"

capture log close _all
log using "$OUT/DDF_NDDF双主指标扩展_A_B逐值核验.log", replace text

foreach f in DDF_NDDF扩展回归_完整精度 DDF_NDDF阶段初始条件_完整精度 {
    use "$OUT/runA/`f'.dta", clear
    cf _all using "$OUT/runB/`f'.dta", all verbose
    save "$OUT/`f'.dta", replace
    export delimited using "$OUT/`f'.csv", replace
    preserve
        ds, has(type numeric)
        local nums `r(varlist)'
        foreach v of local nums {
            format `v' %12.4f
        }
        local short: subinstr local f "_完整精度" "_四位小数", all
        export delimited using "$OUT/`short'.csv", replace datafmt
    restore
}

use "$OUT/runA/DDF_NDDF扩展分析面板.dta", clear
cf _all using "$OUT/runB/DDF_NDDF扩展分析面板.dta", all verbose
save "$OUT/DDF_NDDF扩展分析面板.dta", replace

file open ok using "$OUT/A_B逐值核验通过.txt", write replace text
file write ok "runA 与 runB 的面板及两张结果表逐值一致。" _n
file close ok

log close
exit, clear
