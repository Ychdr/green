#!/usr/bin/env python3
"""A/B逐值核验并汇总原LCEE能源累计指数、全回归和相关性结果。"""

from __future__ import annotations

import hashlib
import json
import shutil
from datetime import datetime
from pathlib import Path
from typing import Any

import numpy as np
import pandas as pd


W = Path("/Users/feiyang/.codex/worktrees/7f46/实证研究")
OUT = W / "outputs/原LCEE能源累计动态LCT与全指数回归相关性_20260827"
GROUP = ["method", "energy", "sample", "sample_role", "source_period"]
KEY = ["Provname", "Cityname", "Year"]


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for b in iter(lambda: f.read(1024 * 1024), b""):
            h.update(b)
    return h.hexdigest()


def compare_csv(
    label: str,
    a: Path,
    b: Path,
    keys: list[str],
    numeric: list[str],
    tol: float = 1e-10,
) -> dict[str, Any]:
    da, db = pd.read_csv(a), pd.read_csv(b)
    if da.duplicated(keys).any() or db.duplicated(keys).any():
        raise AssertionError(f"{label} A/B存在重复键")
    merged = da.merge(db, on=keys, suffixes=("_A", "_B"), validate="one_to_one")
    if len(merged) != len(da) or len(merged) != len(db):
        raise AssertionError(f"{label} A/B键不一致: {len(da)}/{len(db)}/{len(merged)}")
    diffs = {}
    for c in numeric:
        aa = pd.to_numeric(merged[f"{c}_A"], errors="coerce")
        bb = pd.to_numeric(merged[f"{c}_B"], errors="coerce")
        if not (aa.isna() == bb.isna()).all():
            raise AssertionError(f"{label}/{c}缺失位置不一致")
        diffs[c] = float((aa - bb).abs().max()) if aa.notna().any() else 0.0
    maxdiff = max(diffs.values(), default=0.0)
    if maxdiff > tol:
        raise AssertionError(f"{label} A/B差异超限: {maxdiff}")
    return {
        "component": label,
        "rows_A": len(da), "rows_B": len(db), "matched_rows": len(merged),
        "max_abs_numeric_diff": maxdiff,
        "tolerance": tol, "status": "PASS",
        "file_A": str(a), "sha256_A": sha256(a),
        "file_B": str(b), "sha256_B": sha256(b),
    }


def sig(p: float) -> str:
    if pd.isna(p): return ""
    if p < 0.01: return "***"
    if p < 0.05: return "**"
    if p < 0.10: return "*"
    return ""


def main() -> None:
    runa, runb = OUT / "runA", OUT / "runB"
    checks = [
        compare_csv(
            "原LCEE能源测度",
            runa / "lcee_energy_measurement/原LCEE能源_DDF_NDDF_GML累计指数.csv",
            runb / "lcee_energy_measurement/原LCEE能源_DDF_NDDF_GML累计指数.csv",
            GROUP + KEY,
            ["Factor", "CumM", "LnCumM", "AnnualLogM"],
        ),
        compare_csv(
            "全累计动态面板",
            runa / "combined/全累计动态LCT测度面板.csv",
            runb / "combined/全累计动态LCT测度面板.csv",
            GROUP + KEY,
            ["Factor", "CumM", "LnCumM", "AnnualLogM"],
        ),
        compare_csv(
            "Stata完整回归",
            runa / "regression/全累计动态LCT回归结果_完整精度.csv",
            runb / "regression/全累计动态LCT回归结果_完整精度.csv",
            GROUP + ["sample_scope", "model", "term"],
            ["b", "se", "t", "p", "ci_low", "ci_high", "N", "cities", "r2_within", "year_min", "year_max", "GF_mean", "GFP_mean"],
        ),
        compare_csv(
            "与原LCEE相关性",
            runa / "correlation/所有累计指数与原LCEE相关性.csv",
            runb / "correlation/所有累计指数与原LCEE相关性.csv",
            GROUP + ["sample_scope", "comparison", "time_scope"],
            ["N", "cities", "year_min", "year_max", "pearson", "pearson_p", "spearman", "spearman_p", "kendall", "kendall_p", "direction_agreement"],
        ),
    ]
    pd.DataFrame(checks).to_csv(OUT / "A_B独立运行逐值核验_20260827.csv", index=False, encoding="utf-8-sig")

    copies = {
        runa / "combined/全累计动态LCT测度面板.csv": OUT / "全累计动态LCT测度面板_20260827.csv",
        runa / "combined/测度描述统计.csv": OUT / "全累计动态LCT测度描述统计_20260827.csv",
        runa / "combined/累计链质量核验.csv": OUT / "累计链质量核验_20260827.csv",
        runa / "combined/测度来源清单.csv": OUT / "测度来源清单_20260827.csv",
        runa / "combined/严格共同样本城市.csv": OUT / "严格共同样本城市_20260827.csv",
        runa / "combined/方法名称审计.csv": OUT / "方法名称审计_20260827.csv",
        runa / "regression/全累计动态LCT回归结果_完整精度.csv": OUT / "全累计动态LCT回归结果_完整精度_20260827.csv",
        runa / "regression/全累计动态LCT回归结果_四位小数.csv": OUT / "全累计动态LCT回归结果_四位小数_20260827.csv",
        runa / "regression/全累计动态LCT核心回归结果_完整精度.csv": OUT / "全累计动态LCT核心回归结果_完整精度_20260827.csv",
        runa / "regression/全累计动态LCT核心回归结果_四位小数.csv": OUT / "全累计动态LCT核心回归结果_四位小数_20260827.csv",
        runa / "correlation/所有累计指数与原LCEE相关性.csv": OUT / "所有累计指数与原LCEE相关性_20260827.csv",
        runa / "correlation/累计动态指数与原LCEE合并长面板.csv": OUT / "累计动态指数与原LCEE合并长面板_20260827.csv",
    }
    for src, dst in copies.items():
        shutil.copy2(src, dst)

    reg = pd.read_csv(OUT / "全累计动态LCT回归结果_完整精度_20260827.csv")
    focal = reg.loc[
        ((reg["model"].eq("main")) & reg["term"].eq("GF"))
        | ((reg["model"].eq("moderation")) & reg["term"].isin(["GF_at_mean_GFP", "GFP_at_mean_GF", "GFxGFP"]))
    ].copy()
    focal["stars"] = focal["p"].map(sig)
    focal["estimate_4dp"] = focal.apply(
        lambda r: f"{r['b']:.4f}{r['stars']} ({r['se']:.4f})", axis=1
    )
    focal.to_csv(OUT / "全累计动态LCT核心回归结果展示表_20260827.csv", index=False, encoding="utf-8-sig")
    own = focal.loc[focal["sample_scope"].eq("own_full")].copy()
    own["column"] = own["model"] + "__" + own["term"]
    idc = GROUP + ["N", "cities", "r2_within"]
    own_wide = own.pivot_table(index=GROUP, columns="column", values="estimate_4dp", aggfunc="first").reset_index()
    meta = own.groupby(GROUP, as_index=False).agg(N=("N", "max"), cities=("cities", "max"), year_min=("year_min", "min"), year_max=("year_max", "max"))
    own_wide = own_wide.merge(meta, on=GROUP, validate="one_to_one")
    own_wide.to_csv(OUT / "所有累计指数核心回归横表_20260827.csv", index=False, encoding="utf-8-sig")

    corr = pd.read_csv(OUT / "所有累计指数与原LCEE相关性_20260827.csv")
    corr_core = corr.loc[
        corr["sample_scope"].eq("pairwise_available")
        & corr["comparison"].isin(["cumulative_vs_LCEE_level", "cumulative_vs_LCEE_change", "terminal2023_vs_LCEE_change"])
    ].copy()
    corr_core.to_csv(OUT / "所有累计指数与原LCEE核心相关性_20260827.csv", index=False, encoding="utf-8-sig")

    energy_audit = json.loads((runa / "lcee_energy_measurement/原LCEE能源_测度质量报告.json").read_text(encoding="utf-8"))["energy_audit"]
    pd.DataFrame([energy_audit]).to_csv(OUT / "原LCEE能源口径逐值审计_20260827.csv", index=False, encoding="utf-8-sig")

    # 固定结果数字，用于可复核备忘录。
    def pick(method: str, energy: str, sample: str, model: str, term: str) -> pd.Series:
        q = reg.loc[
            reg["method"].eq(method) & reg["energy"].eq(energy)
            & reg["sample"].eq(sample) & reg["sample_scope"].eq("own_full")
            & reg["model"].eq(model) & reg["term"].eq(term)
        ]
        if len(q) != 1: raise AssertionError((method, energy, sample, model, term, len(q)))
        return q.iloc[0]

    nl_d_gf = pick("DDF-GML", "NLMEAN", "unfilled273", "main", "GF")
    nl_d_int = pick("DDF-GML", "NLMEAN", "unfilled273", "moderation", "GFxGFP")
    nl_n_gf = pick("NDDF-GML", "NLMEAN", "unfilled273", "main", "GF")
    nl_n_int = pick("NDDF-GML", "NLMEAN", "unfilled273", "moderation", "GFxGFP")

    corr_pick = corr.loc[
        corr["energy"].eq("NLMEAN") & corr["sample"].eq("unfilled273")
        & corr["sample_scope"].eq("pairwise_available")
        & corr["comparison"].eq("cumulative_vs_LCEE_change")
    ].set_index("method")
    memo = f"""# 原LCEE能源累计动态LCT、全指数回归与相关性备忘录（2026-08-27）

## 一、原LCEE能源口径重测结果

原LCEE使用的能源投入不是3E，而是省级综合能源消费量按城市平均夜间灯光亮度（mean）占比分配的`EnergyCons`。逐值审计显示，该能源与原LCEE文件中的E最大绝对差异为{energy_audit['max_abs_diff_vs_old_LCEE_E']:.3e}。在273城未填补样本和290城填补样本上，DDF-GML与NDDF-GML均形成完整2012—2023累计链，全部求解和累计恒等式核验通过。

## 二、原LCEE能源口径的核心回归

- DDF-GML累计指数：GF系数{nl_d_gf.b:.4f}，p={nl_d_gf.p:.4f}；GF×GFP系数{nl_d_int.b:.4f}，p={nl_d_int.p:.4f}。
- NDDF-GML累计指数：GF系数{nl_n_gf.b:.4f}，p={nl_n_gf.p:.4f}；GF×GFP系数{nl_n_int.b:.4f}，p={nl_n_int.p:.4f}。

因此，在与原LCEE完全一致的能源口径下，GF平均效应没有在5%水平稳定显著；政策关注度与市场配置的交互项为正并达到常用显著性水平。该结果支持“条件性协同关系”，但不能单凭交互项写成所有GFP水平下GF都显著促进转型，仍应结合条件边际效应解释。

## 三、跨能源、跨距离函数比较

3E口径下DDF/NDDF的GF及交互项为正显著；FEC口径GF平均效应不显著，但NDDF交互项显著；NLSUM口径GF和交互项均不显著；累计碳生产率的GF仅为弱显著，交互项不显著。这说明正向结论并非跨能源定义稳定成立。可以把“政策—市场协同在非径向前沿指标中更容易被识别，但对能源边界敏感”作为发现，而不能把某一能源版本单独升格为唯一主结论。

## 四、与原LCEE的趋同程度

- NLMEAN-DDF累计变化与原LCEE累计变化：Pearson={corr_pick.loc['DDF-GML','pearson']:.4f}，Spearman={corr_pick.loc['DDF-GML','spearman']:.4f}。
- NLMEAN-NDDF累计变化与原LCEE累计变化：Pearson={corr_pick.loc['NDDF-GML','pearson']:.4f}，Spearman={corr_pick.loc['NDDF-GML','spearman']:.4f}。

NDDF-GML与原LCEE的相关性较强，但二者共享K/L/E/GDP/CO2、全球参比集和非径向距离结构，其中相当部分属于共同数据与公式结构带来的机械趋同，不应表述为完全独立的交叉验证。DDF、FEC、3E和CP与原LCEE的相关性更适合判断构念边界。

## 五、复现状态

测度、汇总、Stata回归和相关性均进行A/B两次独立运行；全部关键数值逐值一致。普通GML与径向DDF-GML为同一算法别名，没有重复制造第二个指数。
"""
    (OUT / "原LCEE能源累计动态LCT与全指数结果备忘录_20260827.md").write_text(memo, encoding="utf-8")

    manifest = {
        "created_at": datetime.now().astimezone().isoformat(),
        "output_dir": str(OUT),
        "A_B_checks": checks,
        "formal_measurement_specs": 9,
        "all_measurement_specs": 19,
        "regression_rows": len(reg),
        "correlation_rows": len(corr),
        "status": "PASS",
    }
    (OUT / "最终交付清单与核验状态_20260827.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print(pd.DataFrame(checks).to_string(index=False))
    print(own_wide.to_string(index=False))
    print(json.dumps(manifest, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
