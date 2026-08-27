#!/usr/bin/env python3
"""比较全部累计动态指数与论文原LCEE的相关性。

原LCEE取城市低碳转型效率NDDF.xlsx中的EEP（旧论文公式）。同时报告：
1. 累计动态改善LnCumM与原LCEE静态水平；
2. LnCumM与原LCEE相对2012年的累计对数变化LnCumLCEE；
3. 年度对数变化之间的相关；4. 2023年终点横截面相关。
2012年所有累计动态指数机械为0，相关计算从2013年开始。
"""

from __future__ import annotations

import argparse
import hashlib
import json
from datetime import datetime
from pathlib import Path
from typing import Any

import numpy as np
import pandas as pd
from scipy.stats import kendalltau, pearsonr, spearmanr


W = Path("/Users/feiyang/.codex/worktrees/7f46/实证研究")
LOW = Path("/Users/feiyang/Desktop/数据低碳转型")
OUT = W / "outputs/原LCEE能源累计动态LCT与全指数回归相关性_20260827"
OLD_LCEE = LOW / "城市低碳转型效率NDDF.xlsx"
KEY = ["Provname", "Cityname", "Year"]
CITY = ["Provname", "Cityname"]
GROUP = ["method", "energy", "sample", "sample_role", "source_period"]


def args() -> argparse.Namespace:
    p = argparse.ArgumentParser()
    p.add_argument("--run-tag", choices=["A", "B"], required=True)
    return p.parse_args()


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for b in iter(lambda: f.read(1024 * 1024), b""):
            h.update(b)
    return h.hexdigest()


def norm(df: pd.DataFrame) -> pd.DataFrame:
    out = df.copy()
    for c in CITY:
        out[c] = out[c].astype(str).str.strip()
    out["Year"] = pd.to_numeric(out["Year"], errors="raise").astype(int)
    return out


def load_lcee() -> pd.DataFrame:
    d = norm(pd.read_excel(OLD_LCEE, usecols=KEY + ["EEP", "status"]))
    d = d.loc[d["Year"].between(2012, 2023)].rename(columns={"EEP": "LCEE_original"}).copy()
    if len(d) != 3480 or d.duplicated(KEY).any() or not d["status"].eq("Optimal").all():
        raise AssertionError("原LCEE不是290城×12年全部Optimal")
    if d["LCEE_original"].isna().any() or (d["LCEE_original"] <= 0).any():
        raise AssertionError("原LCEE缺失或非正")
    base = d.loc[d["Year"].eq(2012), CITY + ["LCEE_original"]].rename(
        columns={"LCEE_original": "LCEE_2012"}
    )
    d = d.merge(base, on=CITY, validate="many_to_one").sort_values(KEY)
    d["CumLCEE"] = d["LCEE_original"] / d["LCEE_2012"]
    d["LnCumLCEE"] = 100.0 * np.log(d["CumLCEE"])
    d["AnnualLogLCEE"] = 100.0 * d.groupby(CITY)["LCEE_original"].transform(lambda x: np.log(x).diff())
    if d.loc[d["Year"].eq(2012), "LnCumLCEE"].abs().max() > 1e-12:
        raise AssertionError("原LCEE累计基期失败")
    return d.drop(columns="status")


def cor_stats(d: pd.DataFrame, x: str, y: str) -> dict[str, Any]:
    z = d[[x, y] + CITY + ["Year"]].dropna().copy()
    if len(z) < 3 or z[x].nunique() < 2 or z[y].nunique() < 2:
        return {"N": len(z), "cities": z[CITY].drop_duplicates().shape[0], "pearson": np.nan, "spearman": np.nan, "kendall": np.nan}
    return {
        "N": int(len(z)),
        "cities": int(z[CITY].drop_duplicates().shape[0]),
        "year_min": int(z["Year"].min()),
        "year_max": int(z["Year"].max()),
        "pearson": float(pearsonr(z[x], z[y]).statistic),
        "pearson_p": float(pearsonr(z[x], z[y]).pvalue),
        "spearman": float(spearmanr(z[x], z[y]).statistic),
        "spearman_p": float(spearmanr(z[x], z[y]).pvalue),
        "kendall": float(kendalltau(z[x], z[y]).statistic),
        "kendall_p": float(kendalltau(z[x], z[y]).pvalue),
        "direction_agreement": float((np.sign(z[x]) == np.sign(z[y])).mean()) if "Log" in x and "Log" in y else np.nan,
    }


def main() -> None:
    arg = args()
    combined = OUT / f"run{arg.run_tag}" / "combined"
    corr_dir = OUT / f"run{arg.run_tag}" / "correlation"
    corr_dir.mkdir(parents=True, exist_ok=True)
    dynamic = norm(pd.read_csv(combined / "全累计动态LCT测度面板.csv"))
    common = norm(pd.read_csv(combined / "严格共同样本城市.csv").assign(Year=2012)).drop(columns="Year")
    lcee = load_lcee()
    merged = dynamic.merge(lcee, on=KEY, how="inner", validate="many_to_one")
    merged.to_csv(corr_dir / "累计动态指数与原LCEE合并长面板.csv", index=False, encoding="utf-8-sig")

    rows: list[dict[str, Any]] = []
    for keys, d0 in merged.groupby(GROUP, sort=True):
        for scope in ["pairwise_available", "strict_common"]:
            if scope == "strict_common":
                if keys[3] != "formal_core":
                    continue
                d = d0.merge(common.assign(_common=1), on=CITY, how="inner", validate="many_to_one")
            else:
                d = d0.copy()
            d = d.loc[d["Year"].between(2013, 2023)].copy()
            comparisons = [
                ("cumulative_vs_LCEE_level", "LnCumM", "LCEE_original", "2013-2023 pooled"),
                ("cumulative_vs_LCEE_change", "LnCumM", "LnCumLCEE", "2013-2023 pooled"),
                ("annual_vs_LCEE_annual", "AnnualLogM", "AnnualLogLCEE", "2013-2023 pooled"),
            ]
            for comparison, x, y, time_scope in comparisons:
                rows.append(dict(zip(GROUP, keys)) | {
                    "sample_scope": scope, "comparison": comparison,
                    "time_scope": time_scope, "x": x, "y": y,
                } | cor_stats(d, x, y))
            terminal = d.loc[d["Year"].eq(2023)].copy()
            for comparison, x, y in [
                ("terminal2023_vs_LCEE_level", "LnCumM", "LCEE_original"),
                ("terminal2023_vs_LCEE_change", "LnCumM", "LnCumLCEE"),
            ]:
                rows.append(dict(zip(GROUP, keys)) | {
                    "sample_scope": scope, "comparison": comparison,
                    "time_scope": "2023 cross-section", "x": x, "y": y,
                } | cor_stats(terminal, x, y))
    result = pd.DataFrame(rows)
    result.to_csv(corr_dir / "所有累计指数与原LCEE相关性.csv", index=False, encoding="utf-8-sig")

    # 便于论文解读的主相关：自身样本、2013—2023累计变化与LCEE累计变化。
    core = result.loc[
        result["sample_scope"].eq("pairwise_available")
        & result["comparison"].eq("cumulative_vs_LCEE_change")
    ].copy().sort_values(["method", "energy", "sample"])
    core.to_csv(corr_dir / "核心相关性摘要.csv", index=False, encoding="utf-8-sig")
    report = {
        "created_at": datetime.now().astimezone().isoformat(),
        "run_tag": arg.run_tag,
        "dynamic_panel_sha256": sha256(combined / "全累计动态LCT测度面板.csv"),
        "old_lcee_sha256": sha256(OLD_LCEE),
        "original_LCEE_definition": "EEP in 城市低碳转型效率NDDF.xlsx; old-paper legacy score",
        "correlation_start_year": 2013,
        "reason_excluding_2012": "all cumulative dynamic indicators are mechanically zero at base year",
        "rows": len(result),
        "status": "PASS",
    }
    (corr_dir / "相关性审计报告.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(core.to_string(index=False))
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
