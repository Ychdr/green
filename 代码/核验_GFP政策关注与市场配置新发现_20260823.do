/* GFP专题A/B逐值核验并冻结最终输出。 */
version 18.0
clear all
set more off

global WORKTREE "/Users/feiyang/.codex/worktrees/7f46/实证研究"
global OUT "$WORKTREE/outputs/GFP政策关注与市场配置新发现_20260823"

capture log close _all
log using "$OUT/GFP政策关注新发现_A_B逐值核验.log", replace text

use "$OUT/runA/GFP政策关注新发现_完整精度.dta", clear
cf _all using "$OUT/runB/GFP政策关注新发现_完整精度.dta", all verbose
save "$OUT/GFP政策关注新发现_完整精度.dta", replace
export delimited using "$OUT/GFP政策关注新发现_完整精度.csv", replace
preserve
    ds, has(type numeric)
    local nums `r(varlist)'
    foreach v of local nums {
        format `v' %12.4f
    }
    export delimited using "$OUT/GFP政策关注新发现_四位小数.csv", replace datafmt
restore

use "$OUT/runA/GFP政策关注扩展分析面板.dta", clear
cf _all using "$OUT/runB/GFP政策关注扩展分析面板.dta", all verbose
save "$OUT/GFP政策关注扩展分析面板.dta", replace

copy "$OUT/runA/GFP数据支持审计.txt" "$OUT/GFP数据支持审计.txt", replace
file open ok using "$OUT/A_B逐值核验通过.txt", write replace text
file write ok "runA与runB的分析面板及GFP专题结果逐值一致。" _n
file close ok

log close
exit, clear
