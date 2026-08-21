#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
参考马莹莹等(2024)测度城市减污降碳水平(PCR)
============================================================

论文口径：
  1. 使用废水、SO2、烟粉尘三项污染指标，采用改进熵权-TOPSIS
     构造环境污染综合指数。
  2. 以 环境污染指数 × CO2排放量 的对数值表示城市污染-碳排放
     综合压力。

本脚本结合本项目数据做如下处理：
  - 污染指标使用 cleaned 数据中的 lnWater、lnSO2、lnDust。
  - 碳排放使用 /Users/feiyang/Desktop/数据低碳转型/2000-2024年地级市碳排放强度.xlsx
    的 12-24 sheet，主口径使用 CO2排放量_吨。
  - 输出两个方向变量：
      PCR_paper    = ln(Pollution_bad * CO2_ton)，高值表示污染-碳排放压力更高。
      PCR_level    = -PCR_paper，高值表示减污降碳水平更高。
      PCR_level_mm = PCR_level 的 Min-Max 标准化，高值表示减污降碳水平更高。

输出为非破坏式文件，不覆盖原 cleaned workbook。
"""

from __future__ import annotations

from pathlib import Path

import numpy as np
import pandas as pd


CLEANED_PATH = Path("/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx")
CARBON_PATH = Path("/Users/feiyang/Desktop/数据低碳转型/2000-2024年地级市碳排放强度.xlsx")
CARBON_SHEET = "12-24"

OUTPUT_DATA_PATH = Path("/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned_自测PCR.xlsx")
OUTPUT_REPORT_PATH = Path("/Users/feiyang/Desktop/实证研究/PCR_减污降碳水平_测度结果.xlsx")

KEY_COLS = ["Year", "Provname", "Cityname"]
POLLUTION_COLS = ["lnWater", "lnSO2", "lnDust"]
EPS = 1e-12


def minmax(series: pd.Series) -> pd.Series:
    low = series.min()
    high = series.max()
    if pd.isna(low) or pd.isna(high) or high == low:
        return pd.Series(np.zeros(len(series)), index=series.index)
    return (series - low) / (high - low)


def entropy_topsis_inverse(data: pd.DataFrame, cols: list[str]) -> tuple[pd.Series, pd.DataFrame]:
    """对逆向污染指标做熵权-TOPSIS，返回高值=污染更重的综合指数。"""
    x = data[cols].astype(float).copy()

    # 逆向指标极差标准化：原始排放越低，x_norm 越高，表示越接近环境质量理想状态。
    x_norm = pd.DataFrame(index=x.index)
    for col in cols:
        col_min = x[col].min()
        col_max = x[col].max()
        if col_max == col_min:
            x_norm[col] = 0.0
        else:
            x_norm[col] = (col_max - x[col]) / (col_max - col_min)

    n_obs = len(x_norm)
    p = x_norm.div(x_norm.sum(axis=0).replace(0, np.nan), axis=1).fillna(0)
    entropy_terms = p.mask(p <= 0, 1).apply(lambda s: s * np.log(s), axis=0)
    entropy = -entropy_terms.sum(axis=0) / np.log(n_obs)
    redundancy = 1 - entropy

    if redundancy.sum() == 0:
        weights = pd.Series(1 / len(cols), index=cols)
    else:
        weights = redundancy / redundancy.sum()

    z = x_norm.mul(weights, axis=1)
    z_pos = z.max(axis=0)
    z_neg = z.min(axis=0)
    d_pos = np.sqrt(((z - z_pos) ** 2).sum(axis=1))
    d_neg = np.sqrt(((z - z_neg) ** 2).sum(axis=1))

    # 论文使用 D+/(D+ + D-)；由于污染指标都是逆指标，高值表示离最优环境状态越远。
    pollution_bad = pd.Series(d_pos / (d_pos + d_neg + EPS), index=data.index)

    weights_df = pd.DataFrame({
        "indicator": cols,
        "entropy": entropy.values,
        "redundancy": redundancy.values,
        "weight": weights.values,
    })

    return pollution_bad, weights_df


def load_and_merge() -> tuple[pd.DataFrame, pd.DataFrame]:
    cleaned = pd.read_excel(CLEANED_PATH)
    carbon = pd.read_excel(CARBON_PATH, sheet_name=CARBON_SHEET)

    needed_carbon_cols = KEY_COLS + ["CO2排放量_吨", "碳排放强度"]
    missing = [col for col in needed_carbon_cols if col not in carbon.columns]
    if missing:
        raise ValueError(f"碳排放表缺少必要列: {missing}")

    missing_clean = [col for col in KEY_COLS + POLLUTION_COLS if col not in cleaned.columns]
    if missing_clean:
        raise ValueError(f"cleaned 数据缺少必要列: {missing_clean}")

    merged = cleaned.merge(carbon[needed_carbon_cols], on=KEY_COLS, how="left", indicator=True)

    unmatched = merged[merged["_merge"] != "both"][KEY_COLS].drop_duplicates()
    if not unmatched.empty:
        raise ValueError(
            "碳排放数据存在未匹配城市年份，请先处理：\n"
            + unmatched.head(30).to_string(index=False)
        )

    merged = merged.drop(columns=["_merge"])

    match_summary = pd.DataFrame([
        {"item": "cleaned_rows", "value": len(cleaned)},
        {"item": "cleaned_cities", "value": cleaned["Cityname"].nunique()},
        {"item": "cleaned_year_min", "value": int(cleaned["Year"].min())},
        {"item": "cleaned_year_max", "value": int(cleaned["Year"].max())},
        {"item": "carbon_sheet", "value": CARBON_SHEET},
        {"item": "matched_rows", "value": len(merged)},
        {"item": "missing_after_merge", "value": int(merged[["CO2排放量_吨", "碳排放强度"]].isna().sum().sum())},
        {"item": "qingdao_rows", "value": int((merged["Cityname"] == "青岛市").sum())},
        {"item": "lhasa_rows", "value": int((merged["Cityname"] == "拉萨市").sum())},
    ])

    return merged, match_summary


def main() -> None:
    print("=" * 70)
    print("  参考马莹莹等(2024)测度PCR减污降碳水平")
    print("=" * 70)

    df, match_summary = load_and_merge()
    print("\n[1/4] 数据匹配完成")
    print(match_summary.to_string(index=False))

    print("\n[2/4] 熵权-TOPSIS构造环境污染综合指数")
    pollution_bad, weights = entropy_topsis_inverse(df, POLLUTION_COLS)
    df["Pollution_bad"] = pollution_bad

    print(weights.to_string(index=False, float_format=lambda x: f"{x:.6f}"))

    print("\n[3/4] 构造污染-碳排放综合压力与减污降碳水平")
    df["CO2_ton"] = df["CO2排放量_吨"].astype(float)
    df["CO2_intensity"] = df["碳排放强度"].astype(float)
    df["lnCO2"] = np.log(df["CO2_ton"].clip(lower=EPS))

    df["PCR_paper"] = np.log((df["Pollution_bad"].clip(lower=EPS)) * df["CO2_ton"].clip(lower=EPS))
    df["PCR_level"] = -df["PCR_paper"]
    df["PCR_level_mm"] = minmax(df["PCR_level"])

    # 备用强度口径：如果后续想用碳排放强度而非碳排放量，可使用这三个变量。
    df["PCR_intensity"] = np.log((df["Pollution_bad"].clip(lower=EPS)) * df["CO2_intensity"].clip(lower=EPS))
    df["PCR_intensity_level"] = -df["PCR_intensity"]
    df["PCR_intensity_mm"] = minmax(df["PCR_intensity_level"])

    new_cols = [
        "Pollution_bad",
        "CO2_ton",
        "CO2_intensity",
        "lnCO2",
        "PCR_paper",
        "PCR_level",
        "PCR_level_mm",
        "PCR_intensity",
        "PCR_intensity_level",
        "PCR_intensity_mm",
    ]

    compare_cols = ["PCR"] + new_cols if "PCR" in df.columns else new_cols
    summary = df[compare_cols].describe().T.reset_index().rename(columns={"index": "variable"})

    corr_cols = [col for col in compare_cols if df[col].notna().all()]
    corr = df[corr_cols].corr()

    key_result = df[KEY_COLS + compare_cols].copy()

    print("\n核心变量描述：")
    print(summary[["variable", "count", "mean", "std", "min", "max"]].to_string(index=False))

    print("\n[4/4] 保存结果")
    df.to_excel(OUTPUT_DATA_PATH, index=False)
    with pd.ExcelWriter(OUTPUT_REPORT_PATH, engine="openpyxl") as writer:
        key_result.to_excel(writer, sheet_name="PCR_result", index=False)
        weights.to_excel(writer, sheet_name="entropy_weights", index=False)
        summary.to_excel(writer, sheet_name="summary", index=False)
        corr.to_excel(writer, sheet_name="correlation")
        match_summary.to_excel(writer, sheet_name="match_check", index=False)

    print(f"完整数据: {OUTPUT_DATA_PATH}")
    print(f"测度报告: {OUTPUT_REPORT_PATH}")


if __name__ == "__main__":
    main()
