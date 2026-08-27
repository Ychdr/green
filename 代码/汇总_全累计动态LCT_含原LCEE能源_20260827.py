#!/usr/bin/env python3
"""汇总2012—2023全期累计DDF/NDDF-GML与累计碳生产率。

正式比较只改变能源E：FEC、NLSUM、3E、原LCEE的NLMEAN；K/L/实际GDP/
CO2、CRS和全球技术集保持一致。普通GML是径向DDF-GML别名，不重复造列。
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
from datetime import datetime
from pathlib import Path
from typing import Any

import numpy as np
import pandas as pd


W = Path("/Users/feiyang/.codex/worktrees/7f46/实证研究")
LOW = Path("/Users/feiyang/Desktop/数据低碳转型")
OUT = W / "outputs/原LCEE能源累计动态LCT与全指数回归相关性_20260827"
FEC = W / "outputs/FEC_DDF_NDDF_GML_2012_2023_20260825"
NLSUM_DDF = LOW / "LCT_GML结果"
NLSUM_NDDF = LOW / "LCT_SBM_GML结果"
THREE = W / "outputs/3E_DDF_NDDF_GML_2012_2023重测_20260827"
PANEL = LOW / "整合低碳转型数据_填补后.xlsx"
KEY = ["Provname", "Cityname", "Year"]
CITY = ["Provname", "Cityname"]
GROUP = ["method", "energy", "sample", "sample_role", "source_period"]
TOL = 1e-10


def args() -> argparse.Namespace:
    p = argparse.ArgumentParser()
    p.add_argument("--run-tag", choices=["A", "B"], required=True)
    return p.parse_args()


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def norm(df: pd.DataFrame) -> pd.DataFrame:
    out = df.copy()
    if "year" in out.columns and "Year" not in out.columns:
        out = out.rename(columns={"year": "Year"})
    for c in CITY:
        out[c] = out[c].astype(str).str.strip()
    out["Year"] = pd.to_numeric(out["Year"], errors="raise").astype(int)
    return out


def factor(
    source: Path,
    factor_col: str,
    method: str,
    energy: str,
    sample: str,
    role: str,
    alignment: str,
) -> tuple[pd.DataFrame, dict[str, Any]]:
    d = norm(pd.read_csv(source))
    if d.duplicated(KEY).any() or factor_col not in d.columns:
        raise AssertionError(f"{source}键重复或缺少{factor_col}")
    out = d[KEY + [factor_col]].rename(columns={factor_col: "Factor"}).copy()
    out["Factor"] = pd.to_numeric(out["Factor"], errors="coerce")
    out = out.loc[out["Factor"].notna()].copy()
    if alignment == "forward_base":
        out["Year"] += 1
    elif alignment != "endpoint":
        raise ValueError(alignment)
    out = out.loc[out["Year"].between(2013, 2023)].copy()
    if (out["Factor"] <= 0).any() or not np.isfinite(out["Factor"]).all():
        raise AssertionError(f"{method}/{energy}/{sample}存在非正或非有限因子")
    out["method"] = method
    out["energy"] = energy
    out["sample"] = sample
    out["sample_role"] = role
    out["source_period"] = "2012-2023"
    out["source_file"] = str(source)
    out["source_sha256"] = sha256(source)
    meta = {
        "method": method,
        "energy": energy,
        "sample": sample,
        "sample_role": role,
        "source_period": "2012-2023",
        "factor_column": factor_col,
        "alignment": alignment,
        "source_file": str(source),
        "source_sha256": sha256(source),
    }
    return out, meta


def build_cumulative(block: pd.DataFrame) -> tuple[pd.DataFrame, dict[str, Any]]:
    cities = block[CITY].drop_duplicates().sort_values(CITY)
    years = pd.DataFrame({"Year": range(2012, 2024)})
    grid = cities.assign(_k=1).merge(years.assign(_k=1), on="_k").drop(columns="_k")
    out = grid.merge(block[KEY + ["Factor"]], on=KEY, how="left", validate="one_to_one")
    out = out.sort_values(KEY).reset_index(drop=True)
    for c in ["method", "energy", "sample", "sample_role", "source_period", "source_file", "source_sha256"]:
        out[c] = block[c].iloc[0]
    out["CumM"] = np.nan
    out["LnCumM"] = np.nan
    out["AnnualLogM"] = np.nan
    complete = 0
    for _, idx in out.groupby(CITY, sort=False).groups.items():
        ii = list(idx)
        out.loc[ii[0], ["CumM", "LnCumM"]] = [1.0, 0.0]
        cumulative = 1.0
        chain_ok = True
        for j in ii[1:]:
            f = out.at[j, "Factor"]
            if not chain_ok or pd.isna(f):
                chain_ok = False
                continue
            cumulative *= float(f)
            out.at[j, "CumM"] = cumulative
            out.at[j, "LnCumM"] = 100.0 * math.log(cumulative)
            out.at[j, "AnnualLogM"] = 100.0 * math.log(float(f))
        complete += int(chain_ok)
    err = float((out.groupby(CITY)["LnCumM"].diff() - out["AnnualLogM"]).abs().max())
    if err > TOL:
        raise AssertionError(f"累计恒等式失败 {err}")
    if out.loc[out["Year"].eq(2012), "LnCumM"].abs().max() > TOL:
        raise AssertionError("2012累计基期不是0")
    meta = {c: out[c].iloc[0] for c in GROUP}
    meta |= {
        "cities": int(len(cities)),
        "panel_rows": int(len(out)),
        "annual_links": int(out["AnnualLogM"].notna().sum()),
        "complete_chain_cities": int(complete),
        "max_identity_error": err,
        "status": "PASS",
    }
    return out, meta


def cp_panel() -> tuple[pd.DataFrame, dict[str, Any], dict[str, Any]]:
    d = norm(pd.read_excel(PANEL, usecols=KEY + ["GDP", "CO2"]))
    d = d.loc[d["Year"].between(2012, 2023)].copy()
    if len(d) != 3480 or d[CITY].drop_duplicates().shape[0] != 290:
        raise AssertionError("CP源不是290城×12年")
    if d[["GDP", "CO2"]].isna().any().any() or (d[["GDP", "CO2"]] <= 0).any().any():
        raise AssertionError("CP源非正或缺失")
    d["CP"] = d["GDP"] / d["CO2"]
    d["Factor"] = d.groupby(CITY)["CP"].pct_change(fill_method=None) + 1.0
    base = d.loc[d["Year"].eq(2012), CITY + ["CP"]].rename(columns={"CP": "CP2012"})
    d = d.merge(base, on=CITY, validate="many_to_one")
    d["CumM"] = d["CP"] / d["CP2012"]
    d["LnCumM"] = 100.0 * np.log(d["CumM"])
    d["AnnualLogM"] = 100.0 * d.groupby(CITY)["CP"].transform(lambda x: np.log(x).diff())
    d["method"] = "CP"
    d["energy"] = "NONE"
    d["sample"] = "RGDP_CO2_290"
    d["sample_role"] = "formal_core"
    d["source_period"] = "2012-2023"
    d["source_file"] = str(PANEL)
    d["source_sha256"] = sha256(PANEL)
    err = float((d.groupby(CITY)["LnCumM"].diff() - d["AnnualLogM"]).abs().max())
    meta = {
        "method": "CP", "energy": "NONE", "sample": "RGDP_CO2_290",
        "sample_role": "formal_core", "source_period": "2012-2023",
        "cities": 290, "panel_rows": len(d), "annual_links": int(d["AnnualLogM"].notna().sum()),
        "complete_chain_cities": 290, "max_identity_error": err, "status": "PASS",
    }
    source = {
        "method": "CP", "energy": "NONE", "sample": "RGDP_CO2_290",
        "sample_role": "formal_core", "source_period": "2012-2023",
        "factor_column": "GDP/CO2", "alignment": "endpoint",
        "source_file": str(PANEL), "source_sha256": sha256(PANEL),
    }
    return d[KEY + GROUP + ["Factor", "CumM", "LnCumM", "AnnualLogM", "source_file", "source_sha256"]], meta, source


def describe(panel: pd.DataFrame) -> pd.DataFrame:
    rows = []
    for keys, d in panel.groupby(GROUP, sort=True):
        annual = d["AnnualLogM"].dropna()
        terminal = d.loc[d["Year"].eq(2023), "LnCumM"].dropna()
        rows.append(dict(zip(GROUP, keys)) | {
            "cities": d[CITY].drop_duplicates().shape[0],
            "panel_rows": len(d),
            "annual_links": len(annual),
            "annual_mean": annual.mean(), "annual_sd": annual.std(),
            "annual_p50": annual.median(), "annual_share_positive": (annual > 0).mean(),
            "terminal_N": len(terminal), "terminal_mean": terminal.mean(),
            "terminal_sd": terminal.std(), "terminal_p50": terminal.median(),
            "terminal_share_above_base": (terminal > 0).mean(),
        })
    return pd.DataFrame(rows)


def main() -> None:
    arg = args()
    combined = OUT / f"run{arg.run_tag}" / "combined"
    combined.mkdir(parents=True, exist_ok=True)
    factors: list[pd.DataFrame] = []
    sources: list[dict[str, Any]] = []

    def add(**kwargs: Any) -> None:
        d, meta = factor(**kwargs)
        factors.append(d)
        sources.append(meta)

    for sample, role, file_name in [
        ("unfilled273", "formal_core", "LCT_FEC_DDF_NDDF_GML_unfilled273_2012_2023_20260825.csv"),
        ("imputed290", "coverage_sensitivity", "LCT_FEC_DDF_NDDF_GML_imputed290_2012_2023_20260825.csv"),
        ("imputed289_noDanzhou", "boundary_sensitivity", "LCT_FEC_DDF_NDDF_GML_imputed289_noDanzhou_2012_2023_20260825.csv"),
    ]:
        src = FEC / file_name
        add(source=src, factor_col="FEC_DDF_GML_factor_f1", method="DDF-GML", energy="FEC", sample=sample, role=role, alignment="forward_base")
        add(source=src, factor_col="FEC_NDDF_GML_factor_f1", method="NDDF-GML", energy="FEC", sample=sample, role=role, alignment="forward_base")

    add(source=NLSUM_DDF / "LCT_主口径_273.csv", factor_col="LCT", method="DDF-GML", energy="NLSUM", sample="unfilled273", role="formal_core", alignment="endpoint")
    add(source=NLSUM_NDDF / "LCT_SBM_273.csv", factor_col="LCT_SBM_273", method="NDDF-GML", energy="NLSUM", sample="unfilled273", role="formal_core", alignment="endpoint")
    robust = norm(pd.read_csv(NLSUM_DDF / "LCT_稳健性_long.csv"))
    robust = robust.loc[robust["spec"].eq("imputed290")].copy()
    robust_file = combined / "NLSUM_DDF_imputed290_source.csv"
    robust.to_csv(robust_file, index=False, encoding="utf-8-sig")
    add(source=robust_file, factor_col="LCT", method="DDF-GML", energy="NLSUM", sample="imputed290", role="coverage_sensitivity", alignment="endpoint")
    add(source=NLSUM_NDDF / "LCT_SBM_290.csv", factor_col="LCT_SBM_290", method="NDDF-GML", energy="NLSUM", sample="imputed290", role="coverage_sensitivity", alignment="endpoint")

    for sample, role in [("unfilled271", "formal_core"), ("filled282", "coverage_sensitivity")]:
        src = THREE / f"run{arg.run_tag}" / sample / "LCT_高质量GML_宽表.csv"
        add(source=src, factor_col="GML_CRS_f1", method="DDF-GML", energy="3E", sample=sample, role=role, alignment="forward_base")
        add(source=src, factor_col="SBM_CRS_f1", method="NDDF-GML", energy="3E", sample=sample, role=role, alignment="forward_base")

    nlmean = OUT / f"run{arg.run_tag}" / "lcee_energy_measurement" / "原LCEE能源_DDF_NDDF_GML累计指数.csv"
    for sample, role in [("unfilled273", "formal_core"), ("imputed290", "coverage_sensitivity")]:
        temp = norm(pd.read_csv(nlmean))
        for method in ["DDF-GML", "NDDF-GML"]:
            d = temp.loc[temp["sample"].eq(sample) & temp["method"].eq(method)].copy()
            src = combined / f"NLMEAN_{method}_{sample}_factor_source.csv"
            d.to_csv(src, index=False, encoding="utf-8-sig")
            add(source=src, factor_col="Factor", method=method, energy="NLMEAN", sample=sample, role=role, alignment="endpoint")

    outputs: list[pd.DataFrame] = []
    qa: list[dict[str, Any]] = []
    all_factors = pd.concat(factors, ignore_index=True)
    for _, block in all_factors.groupby(GROUP, sort=True):
        d, q = build_cumulative(block)
        outputs.append(d)
        qa.append(q)
    cp, cpqa, cpsource = cp_panel()
    outputs.append(cp)
    qa.append(cpqa)
    sources.append(cpsource)
    panel = pd.concat(outputs, ignore_index=True).sort_values(GROUP + KEY).reset_index(drop=True)
    if panel.duplicated(GROUP + KEY).any():
        raise AssertionError("全累计面板重复键")

    formal = panel.loc[panel["sample_role"].eq("formal_core")].copy()
    registry = formal[GROUP].drop_duplicates()
    required = len(registry)
    complete = formal.groupby(CITY).apply(
        lambda x: x.loc[x["LnCumM"].notna(), GROUP].drop_duplicates().shape[0],
        include_groups=False,
    )
    common_ids = complete.loc[complete.eq(required)].reset_index()[CITY]
    # 严格共同样本须覆盖每个正式指标的12年完整累计路径。
    common_check = formal.merge(common_ids.assign(common=1), on=CITY, how="inner")
    count_check = common_check.groupby(GROUP).size()
    if count_check.nunique() != 1 or int(count_check.iloc[0]) != len(common_ids) * 12:
        raise AssertionError("正式指标严格共同样本不平衡")

    panel.to_csv(combined / "全累计动态LCT测度面板.csv", index=False, encoding="utf-8-sig")
    pd.DataFrame(qa).to_csv(combined / "累计链质量核验.csv", index=False, encoding="utf-8-sig")
    pd.DataFrame(sources).to_csv(combined / "测度来源清单.csv", index=False, encoding="utf-8-sig")
    describe(panel).to_csv(combined / "测度描述统计.csv", index=False, encoding="utf-8-sig")
    common_ids.to_csv(combined / "严格共同样本城市.csv", index=False, encoding="utf-8-sig")
    method_note = pd.DataFrame([
        {"name": "普通GML", "retained_name": "DDF-GML", "note": "与径向DDF-GML同一算法和数列，不重复报告"},
        {"name": "DDF-GML", "retained_name": "DDF-GML", "note": "径向、固定投入、+GDP/-CO2、CRS全球技术集"},
        {"name": "NDDF-GML", "retained_name": "NDDF-GML", "note": "加权非径向非导向，显式K/L/E/GDP/CO2松弛"},
        {"name": "CP", "retained_name": "CP", "note": "实际GDP/CO2相对2012年的累计变化，不使用能源"},
    ])
    method_note.to_csv(combined / "方法名称审计.csv", index=False, encoding="utf-8-sig")
    report = {
        "created_at": datetime.now().astimezone().isoformat(),
        "run_tag": arg.run_tag,
        "script_sha256": sha256(Path(__file__).resolve()),
        "specifications": len(panel[GROUP].drop_duplicates()),
        "formal_specifications": required,
        "common_cities": len(common_ids),
        "all_quality_pass": bool(pd.DataFrame(qa)["status"].eq("PASS").all()),
        "max_identity_error": float(pd.DataFrame(qa)["max_identity_error"].max()),
        "status": "PASS",
    }
    (combined / "汇总质量报告.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(describe(panel).to_string(index=False))
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
