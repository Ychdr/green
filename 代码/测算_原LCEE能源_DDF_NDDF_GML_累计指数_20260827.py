#!/usr/bin/env python3
"""使用原论文LCEE的EnergyCons重测DDF/NDDF-GML及2012基期累计指数。

能源投入固定为省级综合能源消费量按城市平均夜间灯光亮度(mean)分配所得的
EnergyCons。其余K、L、实际GDP、CO2、CRS、2012—2023全时期全球技术集
及距离函数设定与既有FEC/NLSUM/3E动态测度保持一致。本程序不读取回归结果。
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import subprocess
import sys
from datetime import datetime
from pathlib import Path
from typing import Any

import numpy as np
import pandas as pd


W = Path("/Users/feiyang/.codex/worktrees/7f46/实证研究")
LOW = Path("/Users/feiyang/Desktop/数据低碳转型")
OUT = W / "outputs/原LCEE能源累计动态LCT与全指数回归相关性_20260827"
BASE_SOLVER = LOW / "LCT高质量GML重测/代码/测算_高质量GML_多口径.py"
PANEL_RAW = LOW / "整合低碳转型数据.xlsx"
PANEL_FILLED = LOW / "整合低碳转型数据_填补后.xlsx"
OLD_LCEE = LOW / "城市低碳转型效率NDDF.xlsx"
LIGHT = LOW / "灯光值.xlsx"
ALLOCATED = LOW / "地级市能源消费量估算结果.xlsx"
KEY = ["Provname", "Cityname", "Year"]
CITY = ["Provname", "Cityname"]
TOL = 1e-10


def args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("--run-tag", choices=["A", "B"], required=True)
    return parser.parse_args()


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def norm(df: pd.DataFrame) -> pd.DataFrame:
    out = df.copy()
    for c in CITY:
        out[c] = out[c].astype(str).str.strip()
    out["Year"] = pd.to_numeric(out["Year"], errors="raise").astype(int)
    if out.duplicated(KEY).any():
        raise AssertionError(f"重复键: {out.loc[out.duplicated(KEY, keep=False), KEY].head()}")
    return out


def audit_energy() -> dict[str, Any]:
    filled = norm(pd.read_excel(PANEL_FILLED, usecols=KEY + ["EnergyCons"]))
    old = norm(pd.read_excel(OLD_LCEE, usecols=KEY + ["E"]))
    allocated = norm(pd.read_excel(ALLOCATED, usecols=KEY + ["Amount"]))
    light = norm(pd.read_excel(LIGHT, usecols=KEY + ["Amount", "mean", "sum"]))

    old_merge = filled.merge(old, on=KEY, validate="one_to_one")
    alloc_merge = filled.merge(allocated, on=KEY, validate="one_to_one")
    old_diff = float((old_merge["EnergyCons"] - old_merge["E"]).abs().max())
    alloc_diff = float((alloc_merge["EnergyCons"] - alloc_merge["Amount"]).abs().max())
    mean_diff = float((light["Amount"] - light["mean"]).abs().max())
    sum_diff = float((light["Amount"] - light["sum"]).abs().max())
    if len(old_merge) != 3480 or old_diff > TOL:
        raise AssertionError(f"原LCEE能源与整合面板冲突: N={len(old_merge)}, diff={old_diff}")
    if len(alloc_merge) != 3480 or alloc_diff > TOL:
        raise AssertionError(f"夜光分配结果与EnergyCons冲突: N={len(alloc_merge)}, diff={alloc_diff}")
    if mean_diff > 1e-12 or sum_diff < 1.0:
        raise AssertionError("灯光Amount不能唯一确认为mean")
    if filled["EnergyCons"].isna().any() or (filled["EnergyCons"] <= 0).any():
        raise AssertionError("原LCEE能源存在缺失或非正值")
    return {
        "definition": "province total energy allocated by city mean night-light brightness share",
        "energy_label": "NLMEAN_LCEE_original",
        "old_lcee_rows": len(old_merge),
        "max_abs_diff_vs_old_LCEE_E": old_diff,
        "max_abs_diff_vs_allocation_output": alloc_diff,
        "max_abs_Amount_minus_mean": mean_diff,
        "max_abs_Amount_minus_sum": sum_diff,
        "panel_sha256": sha256(PANEL_FILLED),
        "old_lcee_sha256": sha256(OLD_LCEE),
        "allocation_output_sha256": sha256(ALLOCATED),
        "light_sha256": sha256(LIGHT),
        "status": "PASS",
    }


def standardized_energy(panel_path: Path, target: Path) -> Path:
    panel = norm(pd.read_excel(panel_path, usecols=KEY + ["EnergyCons"]))
    panel = panel.loc[panel["Year"].between(2012, 2023)].copy()
    # 未填补源还保留6个西藏城市的空能源行；求解样本本就要求K/L/E/Y/C
    # 全期完整，因此只把可用的290城能源表交给求解器，不静默填补空值。
    panel = panel.loc[panel["EnergyCons"].notna() & panel["EnergyCons"].gt(0)].copy()
    counts = panel.groupby(CITY)["Year"].nunique()
    if len(panel) != 3480 or len(counts) != 290 or not counts.eq(12).all():
        raise AssertionError(f"{panel_path} 可用EnergyCons不是290城×12年")
    target.parent.mkdir(parents=True, exist_ok=True)
    panel.to_csv(target, index=False, encoding="utf-8-sig")
    return target


def run_solver(
    run_tag: str,
    sample: str,
    panel: Path,
    energy: Path,
    expected_cities: int,
) -> Path:
    target = OUT / f"run{run_tag}" / "lcee_energy_measurement" / sample
    target.mkdir(parents=True, exist_ok=True)
    command = [
        sys.executable,
        str(BASE_SOLVER),
        "--panel-file", str(panel),
        "--energy-file", str(energy),
        "--energy-column", "EnergyCons",
        "--energy-unit", "万吨标准煤",
        "--energy-label", "NLMEAN_original_LCEE_EnergyCons",
        "--year-start", "2012",
        "--year-end", "2023",
        "--specs", "radial_crs,sbm_crs",
        "--expected-cities", str(expected_cities),
        "--output-dir", str(target),
    ]
    completed = subprocess.run(command, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (target / "封装运行控制台.txt").write_text(completed.stdout, encoding="utf-8")
    if completed.returncode != 0:
        raise RuntimeError(f"{sample}求解失败，详见{target / '封装运行控制台.txt'}")
    return target


def build_paths(run_dir: Path, sample: str, role: str) -> tuple[pd.DataFrame, list[dict[str, Any]]]:
    wide = norm(pd.read_csv(run_dir / "LCT_高质量GML_宽表.csv"))
    expected_cities = wide[CITY].drop_duplicates().shape[0]
    rows: list[pd.DataFrame] = []
    qa: list[dict[str, Any]] = []
    for method, factor_col in [("DDF-GML", "GML_CRS_f1"), ("NDDF-GML", "SBM_CRS_f1")]:
        base = wide[KEY + [factor_col]].rename(columns={factor_col: "Factor_forward"}).copy()
        base = base.loc[base["Year"].between(2012, 2022)].copy()
        base["Year"] += 1
        base = base.rename(columns={"Factor_forward": "Factor"})
        if len(base) != expected_cities * 11 or base["Factor"].isna().any():
            raise AssertionError(f"{sample}/{method}相邻因子不完整")
        if (base["Factor"] <= 0).any() or not np.isfinite(base["Factor"]).all():
            raise AssertionError(f"{sample}/{method}因子非正或非有限")

        city_grid = wide[CITY].drop_duplicates().assign(_key=1).merge(
            pd.DataFrame({"Year": range(2012, 2024), "_key": 1}), on="_key"
        ).drop(columns="_key")
        d = city_grid.merge(base, on=KEY, how="left", validate="one_to_one").sort_values(KEY)
        d["CumM"] = np.nan
        d["LnCumM"] = np.nan
        d["AnnualLogM"] = np.nan
        for _, idx in d.groupby(CITY, sort=False).groups.items():
            ii = list(idx)
            d.loc[ii[0], ["CumM", "LnCumM"]] = [1.0, 0.0]
            cumulative = 1.0
            for j in ii[1:]:
                factor = float(d.at[j, "Factor"])
                cumulative *= factor
                d.at[j, "CumM"] = cumulative
                d.at[j, "LnCumM"] = 100.0 * math.log(cumulative)
                d.at[j, "AnnualLogM"] = 100.0 * math.log(factor)
        identity = float((d.groupby(CITY)["LnCumM"].diff() - d["AnnualLogM"]).abs().max())
        if identity > TOL:
            raise AssertionError(f"{sample}/{method}累计恒等式失败: {identity}")
        d["method"] = method
        d["energy"] = "NLMEAN"
        d["sample"] = sample
        d["sample_role"] = role
        d["source_period"] = "2012-2023"
        d["source_file"] = str(run_dir / "LCT_高质量GML_宽表.csv")
        d["source_sha256"] = sha256(run_dir / "LCT_高质量GML_宽表.csv")
        rows.append(d[KEY + ["method", "energy", "sample", "sample_role", "source_period", "Factor", "CumM", "LnCumM", "AnnualLogM", "source_file", "source_sha256"]])
        qa.append({
            "method": method,
            "energy": "NLMEAN",
            "sample": sample,
            "sample_role": role,
            "cities": expected_cities,
            "panel_rows": len(d),
            "annual_links": int(d["Factor"].notna().sum()),
            "complete_chain_cities": int(d.loc[d["Year"].eq(2023), "CumM"].notna().sum()),
            "max_cumulative_identity_error": identity,
            "status": "PASS",
        })
    return pd.concat(rows, ignore_index=True), qa


def main() -> None:
    arg = args()
    for p in [BASE_SOLVER, PANEL_RAW, PANEL_FILLED, OLD_LCEE, LIGHT, ALLOCATED]:
        if not p.exists():
            raise FileNotFoundError(p)
    audit = audit_energy()
    run_root = OUT / f"run{arg.run_tag}"
    inputs = run_root / "inputs"
    inputs.mkdir(parents=True, exist_ok=True)
    specs = [
        ("unfilled273", "formal_core", PANEL_RAW, 273),
        ("imputed290", "coverage_sensitivity", PANEL_FILLED, 290),
    ]
    panels: list[pd.DataFrame] = []
    qa_rows: list[dict[str, Any]] = []
    sources: list[dict[str, Any]] = []
    for sample, role, panel, expected in specs:
        energy = standardized_energy(panel, inputs / f"EnergyCons_NLMEAN_{sample}.csv")
        solver_dir = run_solver(arg.run_tag, sample, panel, energy, expected)
        paths, qa = build_paths(solver_dir, sample, role)
        panels.append(paths)
        qa_rows.extend(qa)
        sources.append({
            "sample": sample,
            "sample_role": role,
            "panel": str(panel),
            "panel_sha256": sha256(panel),
            "energy_file": str(energy),
            "energy_sha256": sha256(energy),
            "solver_output": str(solver_dir),
            "expected_cities": expected,
        })
    panel = pd.concat(panels, ignore_index=True).sort_values(
        ["method", "energy", "sample"] + KEY
    ).reset_index(drop=True)
    if panel.duplicated(["method", "energy", "sample"] + KEY).any():
        raise AssertionError("NLMEAN累计测度面板重复键")
    measure_dir = run_root / "lcee_energy_measurement"
    panel.to_csv(measure_dir / "原LCEE能源_DDF_NDDF_GML累计指数.csv", index=False, encoding="utf-8-sig")
    pd.DataFrame(qa_rows).to_csv(measure_dir / "原LCEE能源_测度质量.csv", index=False, encoding="utf-8-sig")
    pd.DataFrame(sources).to_csv(measure_dir / "原LCEE能源_来源清单.csv", index=False, encoding="utf-8-sig")
    report = {
        "created_at": datetime.now().astimezone().isoformat(),
        "run_tag": arg.run_tag,
        "script": str(Path(__file__).resolve()),
        "script_sha256": sha256(Path(__file__).resolve()),
        "energy_audit": audit,
        "solver": str(BASE_SOLVER),
        "solver_sha256": sha256(BASE_SOLVER),
        "specification": {
            "inputs": ["FixedCapital", "Employed", "EnergyCons_NLMEAN"],
            "desired_output": "actual_GDP",
            "undesired_output": "CO2",
            "technology": "global pooled 2012-2023 CRS",
            "DDF": "radial fixed-input direction (+GDP,-CO2), CO2 equality",
            "NDDF": "weighted nonradial nonoriented K/L/E/GDP/CO2 slacks",
            "base_year": 2012,
            "base_value": 1,
        },
        "all_quality_pass": bool(pd.DataFrame(qa_rows)["status"].eq("PASS").all()),
        "status": "PASS",
    }
    (measure_dir / "原LCEE能源_测度质量报告.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    print(pd.DataFrame(qa_rows).to_string(index=False))
    print(f"OUTPUT={measure_dir}")


if __name__ == "__main__":
    main()
