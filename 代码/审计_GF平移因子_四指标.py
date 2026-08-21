#!/usr/bin/env python3
"""绿色金融四指标全局熵值法的平移因子敏感性审计。

这份脚本只生成新的诊断结果，不覆盖原始数据、冻结 GF 或旧回归文件。
四个指标固定为 GreenCredit、GreenBond、GreenInvest、Agrins。
"""

from pathlib import Path

import numpy as np
import pandas as pd


RAW = Path("/Users/feiyang/Desktop/数据绿色金融/绿色金融市场指标整合数据.xlsx")
FROZEN = Path("/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx")
OUTDIR = Path("/Users/feiyang/Desktop/实证研究/LCT_GML_GF质量与重点城市验证")

KEYS = ["Provname", "Cityname", "Year"]
INDICATORS = ["GreenCredit", "GreenBond", "GreenInvest", "Agrins"]
EPSILONS = {
    "GF_eps0": 0.0,
    "GF_eps0001": 0.0001,
    "GF_eps001": 0.001,
    "GF_eps01": 0.01,
}

# 构念诊断在相同清洗数据上仅变更指标组合与 epsilon。
CONSTRUCTS = {
    "GF4": INDICATORS,
    "GF_noBond": ["GreenCredit", "GreenInvest", "Agrins"],
    "GF_noInvest": ["GreenCredit", "GreenBond", "Agrins"],
}


def prepare_indicators(raw: pd.DataFrame) -> tuple[pd.DataFrame, pd.DataFrame]:
    """严格复现原全局熵值法的缺失处理和变换。"""
    df = raw.copy()
    audit_rows = []

    for col in INDICATORS:
        audit_rows.append(
            {
                "Indicator": col,
                "N_total": len(df),
                "N_missing_raw": int(df[col].isna().sum()),
                "missing_rate_raw": float(df[col].isna().mean()),
                "N_zero_or_missing_raw": int(df[col].fillna(0).eq(0).sum()),
                "zero_or_missing_rate_raw": float(df[col].fillna(0).eq(0).mean()),
            }
        )

    # 原脚本将债券缺失视为未发行。
    df["GreenBond"] = df["GreenBond"].fillna(0)

    # 其余三项先做城市内线性插值，首尾也用最近观测回填。
    for col in ["GreenCredit", "GreenInvest", "Agrins"]:
        df[col] = df.groupby(["Provname", "Cityname"], sort=False)[col].transform(
            lambda x: x.interpolate(method="linear", limit_direction="both")
        )

    # 严格对应原脚本：剩余缺失设为 0。
    for col in INDICATORS:
        df[col] = pd.to_numeric(df[col], errors="coerce").fillna(0.0)

    transformed = df[KEYS + INDICATORS].copy()
    for row in audit_rows:
        col = row["Indicator"]
        row["N_missing_after_clean"] = int(df[col].isna().sum())
        row["N_zero_after_clean"] = int(df[col].eq(0).sum())
        row["zero_rate_after_clean"] = float(df[col].eq(0).mean())
        row["log1p_applied"] = bool(df[col].eq(0).mean() > 0.50)
        if row["log1p_applied"]:
            transformed[col] = np.log1p(transformed[col])

    return transformed, pd.DataFrame(audit_rows)


def normalize_global(transformed: pd.DataFrame) -> pd.DataFrame:
    norm = pd.DataFrame(index=transformed.index)
    for col in INDICATORS:
        values = transformed[col].astype(float)
        span = values.max() - values.min()
        norm[col] = 0.0 if span == 0 else (values - values.min()) / span
    return norm


def entropy_index(
    norm: pd.DataFrame, epsilon: float, indicators: list[str] | None = None
) -> tuple[pd.Series, pd.DataFrame]:
    if indicators is None:
        indicators = INDICATORS
    n = len(norm)
    k = 1.0 / np.log(n)
    details = []
    for col in indicators:
        y = norm[col].to_numpy(dtype=float)
        shifted = y + epsilon
        shares = shifted / shifted.sum()
        entropy = -k * np.sum(shares * np.log(np.clip(shares, 1e-300, None)))
        details.append(
            {
                "Indicator": col,
                "epsilon": epsilon,
                "entropy": entropy,
                "difference_coefficient": 1.0 - entropy,
            }
        )
    details_df = pd.DataFrame(details)
    details_df["weight"] = (
        details_df["difference_coefficient"]
        / details_df["difference_coefficient"].sum()
    )
    weights = details_df.set_index("Indicator")["weight"]
    # epsilon 只用来估计熵值权重；综合指数依然是未平移的归一化值加权和。
    index = sum(norm[col] * weights[col] for col in indicators)
    return index, details_df


def alternating_twfe_residual(frame: pd.DataFrame, col: str) -> pd.Series:
    """对非平衡样本通过交替投影剔除城市和年份均值。"""
    work = frame[["city_key", "Year", col]].dropna().copy()
    residual = work[col].astype(float).copy()
    for _ in range(10000):
        old = residual.copy()
        residual -= residual.groupby(work["city_key"]).transform("mean")
        residual -= residual.groupby(work["Year"]).transform("mean")
        if float(np.max(np.abs(residual - old))) < 1e-13:
            break
    answer = pd.Series(np.nan, index=frame.index, dtype=float)
    answer.loc[work.index] = residual
    return answer


def main() -> None:
    OUTDIR.mkdir(parents=True, exist_ok=True)
    raw = pd.read_excel(RAW)
    frozen = pd.read_excel(FROZEN, usecols=KEYS + ["GF"])

    if raw.duplicated(KEYS).any():
        raise ValueError("原始指标数据城市—年份键不唯一")
    if frozen.duplicated(KEYS).any():
        raise ValueError("冻结面板城市—年份键不唯一")

    transformed, missing_audit = prepare_indicators(raw)
    norm = normalize_global(transformed)

    indicator_panel = raw[KEYS + INDICATORS].copy()
    indicator_panel = indicator_panel.rename(
        columns={col: f"raw_{col}" for col in INDICATORS}
    )
    for col in INDICATORS:
        indicator_panel[f"transformed_{col}"] = transformed[col]
        indicator_panel[f"norm_{col}"] = norm[col]
    indicator_panel.to_csv(
        OUTDIR / "GF四指标_清洗与归一化面板.csv",
        index=False,
        encoding="utf-8-sig",
    )

    panel = raw[KEYS].copy()
    weight_frames = []
    for label, epsilon in EPSILONS.items():
        panel[label], detail = entropy_index(norm, epsilon)
        detail.insert(0, "GF_version", label)
        weight_frames.append(detail)

    panel = panel.merge(
        frozen.rename(columns={"GF": "GF_frozen"}),
        on=KEYS,
        how="left",
        validate="one_to_one",
    )

    # 输出关键指标面板，便于 Stata 直接 1:1 合并。
    panel.to_csv(OUTDIR / "GF四指标_epsilon敏感性面板.csv", index=False, encoding="utf-8-sig")

    weights = pd.concat(weight_frames, ignore_index=True)
    weights.to_csv(OUTDIR / "GF四指标_epsilon权重审计.csv", index=False, encoding="utf-8-sig")
    missing_audit.to_csv(OUTDIR / "GF四指标_缺失与零值审计.csv", index=False, encoding="utf-8-sig")

    # 在相同清洗/归一化数据上增加构念诊断，不替换冻结 GF。
    construct_panel = raw[KEYS].copy()
    construct_weights = []
    construct_epsilons = [0.0, 0.0001, 0.001, 0.01]
    eps_labels = {0.0: "eps0", 0.0001: "eps0001", 0.001: "eps001", 0.01: "eps01"}
    for construct_name, construct_indicators in CONSTRUCTS.items():
        for epsilon in construct_epsilons:
            label = f"{construct_name}_{eps_labels[epsilon]}"
            construct_panel[label], detail = entropy_index(
                norm, epsilon, construct_indicators
            )
            detail.insert(0, "GF_version", label)
            detail.insert(1, "included_indicators", ",".join(construct_indicators))
            construct_weights.append(detail)

    construct_panel = construct_panel.merge(
        frozen.rename(columns={"GF": "GF_frozen"}),
        on=KEYS,
        how="left",
        validate="one_to_one",
    )
    construct_panel.to_csv(
        OUTDIR / "GF构念诊断_多口径面板.csv",
        index=False,
        encoding="utf-8-sig",
    )
    pd.concat(construct_weights, ignore_index=True).to_csv(
        OUTDIR / "GF构念诊断_权重.csv",
        index=False,
        encoding="utf-8-sig",
    )

    matched = panel.dropna(subset=["GF_frozen"]).copy()
    matched["city_key"] = matched["Provname"].astype(str) + "||" + matched["Cityname"].astype(str)
    for col in ["GF_frozen", *EPSILONS]:
        matched[f"twfe_{col}"] = alternating_twfe_residual(matched, col)

    comparison_rows = []
    for label, epsilon in EPSILONS.items():
        diff = matched[label] - matched["GF_frozen"]
        comparison_rows.append(
            {
                "GF_version": label,
                "epsilon": epsilon,
                "N_matched": len(matched),
                "max_abs_diff_vs_frozen": float(diff.abs().max()),
                "mean_abs_diff_vs_frozen": float(diff.abs().mean()),
                "rmse_vs_frozen": float(np.sqrt(np.mean(diff**2))),
                "pearson_vs_frozen": float(matched[label].corr(matched["GF_frozen"])),
                "spearman_vs_frozen": float(matched[label].corr(matched["GF_frozen"], method="spearman")),
                "twfe_residual_corr_vs_frozen": float(
                    matched[f"twfe_{label}"].corr(matched["twfe_GF_frozen"])
                ),
                "mean": float(matched[label].mean()),
                "std": float(matched[label].std()),
                "min": float(matched[label].min()),
                "p25": float(matched[label].quantile(0.25)),
                "median": float(matched[label].median()),
                "p75": float(matched[label].quantile(0.75)),
                "max": float(matched[label].max()),
            }
        )

    frozen_stats = {
        "GF_version": "GF_frozen",
        "epsilon": 0.001,
        "N_matched": len(matched),
        "max_abs_diff_vs_frozen": 0.0,
        "mean_abs_diff_vs_frozen": 0.0,
        "rmse_vs_frozen": 0.0,
        "pearson_vs_frozen": 1.0,
        "spearman_vs_frozen": 1.0,
        "twfe_residual_corr_vs_frozen": 1.0,
        "mean": float(matched["GF_frozen"].mean()),
        "std": float(matched["GF_frozen"].std()),
        "min": float(matched["GF_frozen"].min()),
        "p25": float(matched["GF_frozen"].quantile(0.25)),
        "median": float(matched["GF_frozen"].median()),
        "p75": float(matched["GF_frozen"].quantile(0.75)),
        "max": float(matched["GF_frozen"].max()),
    }
    comparison = pd.DataFrame([frozen_stats, *comparison_rows])
    comparison.to_csv(OUTDIR / "GF四指标_epsilon与冻结GF比较.csv", index=False, encoding="utf-8-sig")

    construct_matched = construct_panel.dropna(subset=["GF_frozen"]).copy()
    construct_matched["city_key"] = (
        construct_matched["Provname"].astype(str)
        + "||"
        + construct_matched["Cityname"].astype(str)
    )
    construct_matched["twfe_GF_frozen"] = alternating_twfe_residual(
        construct_matched, "GF_frozen"
    )
    construct_comparisons = []
    construct_columns = [
        col for col in construct_panel.columns if col not in KEYS + ["GF_frozen"]
    ]
    for col in construct_columns:
        construct_matched[f"twfe_{col}"] = alternating_twfe_residual(
            construct_matched, col
        )
        diff = construct_matched[col] - construct_matched["GF_frozen"]
        construct_comparisons.append(
            {
                "GF_version": col,
                "N_matched": len(construct_matched),
                "max_abs_diff_vs_frozen": float(diff.abs().max()),
                "mean_abs_diff_vs_frozen": float(diff.abs().mean()),
                "pearson_vs_frozen": float(
                    construct_matched[col].corr(construct_matched["GF_frozen"])
                ),
                "spearman_vs_frozen": float(
                    construct_matched[col].corr(
                        construct_matched["GF_frozen"], method="spearman"
                    )
                ),
                "twfe_residual_corr_vs_frozen": float(
                    construct_matched[f"twfe_{col}"].corr(
                        construct_matched["twfe_GF_frozen"]
                    )
                ),
            }
        )
    pd.DataFrame(construct_comparisons).to_csv(
        OUTDIR / "GF构念诊断_与冻结GF比较.csv",
        index=False,
        encoding="utf-8-sig",
    )

    # 事前验收：epsilon=0.001 应与冻结 GF 数值复现。
    eps001_maxdiff = float((matched["GF_eps001"] - matched["GF_frozen"]).abs().max())
    if eps001_maxdiff > 1e-12:
        raise AssertionError(f"epsilon=0.001 未复现冻结 GF，maxdiff={eps001_maxdiff:.3e}")

    print("输出目录:", OUTDIR)
    print("匹配冻结 GF 观测数:", len(matched))
    print("epsilon=0.001 与冻结 GF 最大绝对差:", f"{eps001_maxdiff:.3e}")
    print(weights[["GF_version", "Indicator", "weight"]].to_string(index=False))
    print(comparison.to_string(index=False))


if __name__ == "__main__":
    main()
