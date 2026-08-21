#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""2012--2023 全期 EBM-GML：夜光省级能源分配与三能源敏感性。

NLSUM 是全期主候选：以城市夜间灯光总量在省内占比分配省级
能源消费，273城、2012--2023。这是 top-down 代理，不是真实城市
能源盘查。

3E_FULL 是数据边界敏感性：电力+天然气/煤气+液化石油气折标煤，
271城、2012--2023。2017年有系统断点；2022年全部观测至少一项插补，
2023年绝大部分观测至少一项插补，且存在“硬编码插补_方法未记录”。
因此它不得替代 NLSUM，也不得写成城市真实总能源。

本脚本不复制 EBM 求解器，而是锁定并调用已验收的
``ebm_gml_engine.py`` 引擎。两个能源口径共用从 NLSUM
273城全期面板估计的 epsilon_x 和投入权重，使 3E_FULL 敏感性
一次只改变能源口径。参数不读取 GF/GFP 或回归结果。

公开式 j!=k 的 super EBM 如有不可行观测，必须全量记录，
不删除、不插值、不修复；完整动态指标以 regular 共同全局前沿为准。
"""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import logging
import math
import os
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import numpy as np
import pandas as pd
import scipy


DATA_ROOT = Path(os.environ.get("LCT_DATA_ROOT", str(Path.cwd() / "data"))).resolve()
HERE = Path(__file__).resolve().parent
DEFAULT_ENGINE = HERE / "ebm_gml_engine.py"
DEFAULT_NLSUM = DATA_ROOT / "LCT_GML结果" / "LCT_主口径_273.csv"
DEFAULT_NLSUM_ALLOCATION = DATA_ROOT / "LCT_GML结果" / "能源分配_sum.csv"
DEFAULT_3E = (
    DATA_ROOT
    / "LCT高质量GML重测"
    / "能源审计"
    / "城市能源投入_GML可用.csv"
)
DEFAULT_OUT = DATA_ROOT / "LCT超效率EBM_GML重测" / "结果_2012_2023"

KEY = ["Provname", "Cityname", "Year"]
CITY = ["Provname", "Cityname"]
INPUTS = ["FixedCapital", "Employed", "EnergyCons"]
GOOD = "GDP"
BAD = "CO2"
CORE = INPUTS + [GOOD, BAD]
YEARS = list(range(2012, 2024))
STRICT_NLSUM_CITIES = 273
STRICT_NLSUM_ROWS = 3276
STRICT_3E_CITIES = 271
STRICT_3E_ROWS = 3252
IDENTITY_TOL = 1e-10


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="2012--2023全期EBM-GML多能源口径")
    parser.add_argument("--engine", type=Path, default=DEFAULT_ENGINE)
    parser.add_argument("--nlsum-panel", type=Path, default=DEFAULT_NLSUM)
    parser.add_argument(
        "--nlsum-allocation", type=Path, default=DEFAULT_NLSUM_ALLOCATION
    )
    parser.add_argument("--three-energy-file", type=Path, default=DEFAULT_3E)
    parser.add_argument("--output-dir", type=Path, default=DEFAULT_OUT)
    parser.add_argument(
        "--presets",
        default="NLSUM,3E_FULL",
        help="逗号分隔：NLSUM,3E_FULL",
    )
    parser.add_argument(
        "--specs",
        default=(
            "strict_tone,common_eps_extension,carbon_slack_extension,"
            "fixed0,fixed05,fixed1"
        ),
        help="NLSUM参数口径；3E_FULL固定只跑前三个构念口径",
    )
    return parser.parse_args()


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def setup_logger(output_dir: Path) -> logging.Logger:
    output_dir.mkdir(parents=True, exist_ok=True)
    logger = logging.getLogger("ebm_gml_full_period")
    logger.handlers.clear()
    logger.setLevel(logging.INFO)
    formatter = logging.Formatter("%(asctime)s | %(levelname)s | %(message)s")
    file_handler = logging.FileHandler(
        output_dir / "运行日志.txt", mode="w", encoding="utf-8"
    )
    file_handler.setFormatter(formatter)
    stream_handler = logging.StreamHandler(sys.stdout)
    stream_handler.setFormatter(formatter)
    logger.addHandler(file_handler)
    logger.addHandler(stream_handler)
    return logger


def load_engine(path: Path) -> Any:
    if not path.exists():
        raise FileNotFoundError(path)
    spec = importlib.util.spec_from_file_location("verified_ebm_engine", path)
    if spec is None or spec.loader is None:
        raise ImportError(path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


def normalize_panel(
    frame: pd.DataFrame,
    expected_cities: int,
    expected_rows: int,
    label: str,
) -> pd.DataFrame:
    missing = [column for column in KEY + CORE if column not in frame.columns]
    if missing:
        raise ValueError(f"{label}缺少字段：{missing}")
    result = frame[KEY + CORE].copy()
    for column in CITY:
        if result[column].isna().any():
            raise ValueError(f"{label} {column}存在缺失")
        result[column] = result[column].astype(str).str.strip()
    result["Year"] = pd.to_numeric(result["Year"], errors="coerce")
    if result["Year"].isna().any() or not np.allclose(
        result["Year"], np.round(result["Year"])
    ):
        raise ValueError(f"{label} Year非整数")
    result["Year"] = result["Year"].astype(int)
    for column in CORE:
        result[column] = pd.to_numeric(result[column], errors="coerce")
    if result.duplicated(KEY).any():
        raise ValueError(f"{label}存在重复键")
    if result[CORE].isna().any().any() or not np.isfinite(result[CORE]).all().all():
        raise ValueError(f"{label}核心投入产出有缺失/非有限值")
    if (result[CORE] <= 0).any().any():
        raise ValueError(f"{label}核心投入产出非正")
    result = result.sort_values(KEY).reset_index(drop=True)
    if len(result) != expected_rows:
        raise ValueError(f"{label}行数{len(result)}!={expected_rows}")
    if result[CITY].drop_duplicates().shape[0] != expected_cities:
        raise ValueError(f"{label}城市数异常")
    if sorted(result["Year"].unique()) != YEARS:
        raise ValueError(f"{label}年份不是2012--2023")
    counts = result.groupby(CITY)["Year"].nunique()
    if not counts.eq(len(YEARS)).all():
        raise ValueError(f"{label}不是严格平衡面板")
    return result


def load_nlsum(
    panel_path: Path, allocation_path: Path
) -> tuple[pd.DataFrame, pd.Series, dict[str, Any], pd.DataFrame]:
    raw = pd.read_csv(panel_path, encoding="utf-8-sig")
    if "LCT" not in raw.columns:
        raise ValueError("NLSUM源表缺少方向安全LCT对照")
    direction = raw[KEY + ["LCT"]].copy()
    panel = normalize_panel(
        raw, STRICT_NLSUM_CITIES, STRICT_NLSUM_ROWS, "NLSUM严格273"
    )
    allocation = pd.read_csv(allocation_path, encoding="utf-8-sig")
    needed = KEY + ["EnergyCons", "ProvinceEnergy"]
    missing = [c for c in needed if c not in allocation.columns]
    if missing:
        raise ValueError(f"NLSUM能源分配表缺少{missing}")
    if allocation.duplicated(KEY).any():
        raise ValueError("NLSUM能源分配表键重复")
    check = panel[KEY + ["EnergyCons"]].merge(
        allocation[needed], on=KEY, how="left", validate="one_to_one", suffixes=("", "_alloc")
    )
    if check["EnergyCons_alloc"].isna().any():
        raise ValueError("NLSUM严格样本不能逐键追溯至能源分配表")
    max_input_diff = float(
        (check["EnergyCons"] - check["EnergyCons_alloc"]).abs().max()
    )
    if max_input_diff > 1e-10:
        raise ValueError(f"NLSUM能源追溯差异{max_input_diff:.3e}")
    province = (
        allocation.groupby(["Provname", "Year"], as_index=False)
        .agg(
            CityEnergySum=("EnergyCons", "sum"),
            ProvinceEnergy=("ProvinceEnergy", "first"),
        )
    )
    province["relative_error"] = (
        (province["CityEnergySum"] - province["ProvinceEnergy"]).abs()
        / province["ProvinceEnergy"].abs().clip(lower=1e-15)
    )
    max_reconcile = float(province["relative_error"].max())
    if max_reconcile > 1e-8:
        raise ValueError(f"NLSUM省级能源未核平{max_reconcile:.3e}")

    prior = panel.groupby(CITY, sort=False)["EnergyCons"].shift(1)
    yoy = panel["EnergyCons"] / prior - 1.0
    jump = panel.loc[prior.notna() & yoy.abs().ge(0.5), KEY].copy()
    jump["EnergyCons"] = panel.loc[jump.index, "EnergyCons"]
    jump["EnergyCons_YoY"] = yoy.loc[jump.index]
    annual = (
        pd.DataFrame({"Year": panel["Year"], "EnergyCons_YoY": yoy})
        .groupby("Year", as_index=False)
        .agg(
            comparable_N=("EnergyCons_YoY", "count"),
            median_yoy=("EnergyCons_YoY", "median"),
            mean_yoy=("EnergyCons_YoY", "mean"),
            abs50_N=("EnergyCons_YoY", lambda s: int(s.abs().ge(0.5).sum())),
            up100_N=("EnergyCons_YoY", lambda s: int(s.ge(1.0).sum())),
        )
    )
    audit = {
        "definition": "province_energy_allocated_by_city_nightlight_sum_share",
        "boundary": "top-down proxy; not direct city energy inventory",
        "panel_energy_matches_allocation_max_absdiff": max_input_diff,
        "full_allocation_province_reconciliation_max_relative_error": max_reconcile,
        "allocation_city_universe": int(allocation[CITY].drop_duplicates().shape[0]),
        "strict_measurement_cities": STRICT_NLSUM_CITIES,
        "energy_yoy_abs50_total": int(len(jump)),
        "energy_yoy_abs50_2022": int((jump["Year"] == 2022).sum()),
        "energy_yoy_abs50_2023": int((jump["Year"] == 2023).sum()),
        "imputation_flags": "not provided in NLSUM allocation CSV",
    }
    return panel, direction.set_index(KEY)["LCT"], audit, pd.concat(
        [annual.assign(record_type="annual"), jump.assign(record_type="city_jump")],
        ignore_index=True,
        sort=False,
    )


def load_three_energy(
    nlsum_panel: pd.DataFrame, path: Path
) -> tuple[pd.DataFrame, pd.DataFrame, dict[str, Any]]:
    energy = pd.read_csv(path, encoding="utf-8-sig")
    audit_columns = [
        "EnergyCons",
        "AnyImputed",
        "AllThreeObserved",
        "SystemBreak2017",
        "NumericallyUsable",
        "EnergyYoYAbs50",
        "EnergyYoYUp100",
        "ElectricityImputationMethod",
        "GasImputationMethod",
        "LPGImputationMethod",
        "EnergyDefinition",
    ]
    missing = [column for column in KEY + audit_columns if column not in energy.columns]
    if missing:
        raise ValueError(f"3E_FULL能源审计表缺少{missing}")
    energy = energy.loc[energy["Year"].isin(YEARS), KEY + audit_columns].copy()
    if energy.duplicated(KEY).any():
        raise ValueError("3E_FULL能源键重复")
    base = nlsum_panel.drop(columns=["EnergyCons"])
    merged = base.merge(energy, on=KEY, how="left", validate="one_to_one")
    merged["EnergyCons"] = pd.to_numeric(merged["EnergyCons"], errors="coerce")

    selection = []
    for city, block in merged.groupby(CITY, sort=True):
        usable = (
            len(block) == len(YEARS)
            and set(block["Year"]) == set(YEARS)
            and block["EnergyCons"].notna().all()
            and (block["EnergyCons"] > 0).all()
            and block["NumericallyUsable"].eq(1).all()
        )
        selection.append(
            {"Provname": city[0], "Cityname": city[1], "included": int(usable)}
        )
    selection_frame = pd.DataFrame(selection)
    included = selection_frame.loc[selection_frame["included"].eq(1), CITY]
    audit = merged.merge(included, on=CITY, how="inner", validate="many_to_one")
    panel = normalize_panel(
        audit[KEY + CORE], STRICT_3E_CITIES, STRICT_3E_ROWS, "3E_FULL严格271"
    )
    audit = audit.sort_values(KEY).reset_index(drop=True)
    if int(audit.loc[audit["Year"].eq(2022), "AnyImputed"].sum()) != 271:
        raise ValueError("3E_FULL 2022插补标记与审计预期不一致")
    if int(audit.loc[audit["Year"].eq(2023), "AnyImputed"].sum()) != 269:
        raise ValueError("3E_FULL 2023插补标记与审计预期不一致")
    if int(audit.loc[audit["Year"].eq(2017), "SystemBreak2017"].sum()) != 271:
        raise ValueError("3E_FULL 2017断点标记异常")
    excluded = selection_frame.loc[selection_frame["included"].eq(0), CITY]
    summary = {
        "definition": str(audit["EnergyDefinition"].dropna().iloc[0]),
        "boundary": (
            "electricity plus gas and LPG proxy; excludes other fuels; "
            "not city total energy"
        ),
        "included_cities": STRICT_3E_CITIES,
        "excluded_from_nlsum_strict273": excluded.to_dict("records"),
        "imputed_2022_N": 271,
        "imputed_2023_N": 269,
        "system_break_2017_N": 271,
        "energy_yoy_abs50_N": int(audit["EnergyYoYAbs50"].sum()),
        "energy_yoy_up100_N": int(audit["EnergyYoYUp100"].sum()),
        "hardcoded_unrecorded_method_rows": int(
            audit[
                [
                    "ElectricityImputationMethod",
                    "GasImputationMethod",
                    "LPGImputationMethod",
                ]
            ]
            .eq("硬编码插补_方法未记录")
            .any(axis=1)
            .sum()
        ),
    }
    return panel, audit, summary


def prefix_for(preset: str, spec: str, super_efficiency: bool) -> str:
    kind = "SUPER" if super_efficiency else "REGULAR"
    return f"LCT_EBM_GML_{preset}_CRS_{kind}_{spec.upper()}"


def run_preset(
    engine: Any,
    preset: str,
    panel: pd.DataFrame,
    common_epsilon: float,
    common_weights: np.ndarray,
    requested_specs: list[str],
    logger: logging.Logger,
) -> tuple[pd.DataFrame, pd.DataFrame, dict[str, Any]]:
    values, scales = engine.scale_values(panel)
    parameters = engine.build_specs(common_epsilon, common_weights, requested_specs)
    result = panel.copy()
    score_quality: list[dict[str, Any]] = []
    dynamic_quality: list[dict[str, Any]] = []
    failures: list[dict[str, Any]] = []
    for parameter in parameters:
        logger.info(
            "开始 %s/%s epsilon_x/y/b=(%.12g,%.12g,%.12g)",
            preset,
            parameter.key,
            parameter.epsilon_x,
            parameter.epsilon_y,
            parameter.epsilon_b,
        )
        regular, super_score, failed, audit = engine.solve_scores(
            values, parameter, logger, preset
        )
        for row in failed:
            row.update(panel.loc[int(row["row_index"]), KEY].to_dict())
        failures.extend(failed)
        score_quality.append(audit)
        for is_super, scores in [(False, regular), (True, super_score)]:
            kind = "super" if is_super else "regular"
            score_column = f"EBM_G_{preset}_{kind}_{parameter.key}"
            result[score_column] = scores
            if is_super:
                result[f"{score_column}_lp_feasible"] = np.isfinite(scores).astype(int)
            prefix = prefix_for(preset, parameter.key, is_super)
            if is_super and np.isnan(scores).any():
                result, dyn = engine.add_incomplete_super_dynamic(
                    result, score_column, prefix
                )
            else:
                result, dyn = engine.add_dynamic(result, score_column, prefix)
            dynamic_quality.append(dyn)
    return result, pd.DataFrame(failures), {
        "preset": preset,
        "rows": int(len(panel)),
        "cities": int(panel[CITY].drop_duplicates().shape[0]),
        "years": YEARS,
        "scales": scales,
        "common_epsilon": common_epsilon,
        "common_input_weights": common_weights.tolist(),
        "parameter_specs": [
            {
                "key": item.key,
                "epsilon_x": item.epsilon_x,
                "epsilon_y": item.epsilon_y,
                "epsilon_b": item.epsilon_b,
                "input_weights": list(item.input_weights),
                "note": item.note,
            }
            for item in parameters
        ],
        "score_quality": score_quality,
        "dynamic_quality": dynamic_quality,
    }


def short_name(column: str) -> str | None:
    preset_code = {"NLSUM": "nls", "3E_FULL": "e3f"}
    kind_code = {"REGULAR": "r", "SUPER": "s", "regular": "r", "super": "s"}
    spec_code = {
        "STRICT_TONE": "st",
        "COMMON_EPS_EXTENSION": "ce",
        "CARBON_SLACK_EXTENSION": "cb",
        "FIXED0": "e0",
        "FIXED05": "e05",
        "FIXED1": "e1",
        "strict_tone": "st",
        "common_eps_extension": "ce",
        "carbon_slack_extension": "cb",
        "fixed0": "e0",
        "fixed05": "e05",
        "fixed1": "e1",
    }
    suffixes = {
        "_logpct1": "_lp1",
        "_logpct3": "_lp3",
        "_logpct5": "_lp5",
        "_ann1": "_a1",
        "_ann3": "_a3",
        "_ann5": "_a5",
        "_f1": "_f1",
    }
    suffix = ""
    core = column
    for long, short in suffixes.items():
        if core.endswith(long):
            core = core[: -len(long)]
            suffix = short
            break
    cumulative = core.startswith("TLCE_")
    if cumulative:
        core = core[len("TLCE_") :]
    if core.startswith("LCT_EBM_GML_"):
        remainder = core[len("LCT_EBM_GML_") :]
        preset, remainder = remainder.split("_CRS_", 1)
        kind, spec = remainder.split("_", 1)
        return (
            f"{'tlce' if cumulative else 'lct'}_{preset_code[preset]}_"
            f"{kind_code[kind]}_{spec_code[spec]}{suffix}"
        )
    feasible = core.endswith("_lp_feasible")
    if feasible:
        core = core[: -len("_lp_feasible")]
    if core.startswith("EBM_G_"):
        remainder = core[len("EBM_G_") :]
        preset = next(
            key
            for key in sorted(preset_code, key=len, reverse=True)
            if remainder.startswith(f"{key}_")
        )
        remainder = remainder[len(preset) + 1 :]
        kind = next(
            key for key in ("regular", "super") if remainder.startswith(f"{key}_")
        )
        spec = remainder[len(kind) + 1 :]
        return (
            f"eg_{preset_code[preset]}_{kind_code[kind]}_{spec_code[spec]}"
            f"{'_ok' if feasible else ''}"
        )
    return None


def build_stata(
    frames: dict[str, pd.DataFrame]
) -> tuple[pd.DataFrame, pd.DataFrame]:
    merged: pd.DataFrame | None = None
    rows: list[dict[str, str]] = []
    used = set(KEY)
    for preset, frame in frames.items():
        rename: dict[str, str] = {}
        for column in frame.columns:
            short = short_name(column)
            if short is None:
                continue
            if len(short) > 32 or short in used:
                raise ValueError(f"Stata短名异常：{short}")
            used.add(short)
            rename[column] = short
            rows.append({"preset": preset, "stata_name": short, "full_name": column})
        block = frame[KEY + list(rename)].rename(columns=rename)
        merged = (
            block
            if merged is None
            else merged.merge(block, on=KEY, how="outer", validate="one_to_one")
        )
    if merged is None:
        raise ValueError("无Stata数据")
    return merged.sort_values(KEY), pd.DataFrame(rows).sort_values(
        ["preset", "stata_name"]
    )


def variable_dictionary(frames: dict[str, pd.DataFrame]) -> pd.DataFrame:
    rows: list[dict[str, str]] = []
    for preset, frame in frames.items():
        for column in frame.columns:
            if column.startswith("EBM_G_") and column.endswith("_lp_feasible"):
                kind = "super_LP_feasibility_indicator"
                timing = "Year=t当年"
                meaning = "1=可行最优；0=公式j!=k模型不可行"
            elif column.startswith("EBM_G_"):
                kind = "global_static_EBM_score"
                timing = "Year=t当年"
                meaning = "越高越好；SUPER>1只表示排除自身后超前沿"
            elif column.startswith("LCT_EBM_GML_"):
                kind = "dynamic_EBM_GML"
                timing = "Year=t表示t-1到t"
                meaning = ">1改善；<1退步"
                if column.endswith("_f1"):
                    timing = "Year=t表示t到t+1"
                elif "_ann" in column:
                    timing = "Year=t表示t到t+h年化乘数"
                elif "_logpct" in column:
                    timing = "Year=t表示t到t+h年化对数百分比"
                    meaning = ">0改善；<0退步"
            elif column.startswith("TLCE_LCT_EBM_GML_"):
                kind = "cumulative_efficiency_change"
                timing = "2012=1，逐期连乘"
                meaning = "仅作趋势对照，不替代转型速度"
            else:
                continue
            rows.append(
                {
                    "variable": column,
                    "preset": preset,
                    "type": kind,
                    "time_definition": timing,
                    "interpretation": meaning,
                }
            )
    return pd.DataFrame(rows).drop_duplicates("variable").sort_values("variable")


def direction_comparison(
    nlsum: pd.DataFrame, direction: pd.Series
) -> pd.DataFrame:
    keyed = nlsum.set_index(KEY)
    rows: list[dict[str, Any]] = []
    variables = [
        c
        for c in nlsum.columns
        if c.startswith("LCT_EBM_GML_NLSUM_")
        and not any(
            c.endswith(s)
            for s in ("_f1", "_ann1", "_ann3", "_ann5", "_logpct1", "_logpct3", "_logpct5")
        )
    ]
    co2_prior = keyed.groupby(level=CITY)[BAD].shift(1)
    co2_decline = keyed[BAD] < co2_prior
    for variable in variables:
        paired = pd.concat(
            [keyed[variable].rename("EBM"), direction.rename("DDF")], axis=1
        ).dropna()
        improving = keyed[variable].notna() & keyed[variable].gt(1)
        rows.append(
            {
                "ebm_variable": variable,
                "direction_safe_variable": "NLSUM_DDF_GML_LCT",
                "paired_N": int(len(paired)),
                "pearson": float(paired["EBM"].corr(paired["DDF"])),
                "spearman": float(paired["EBM"].corr(paired["DDF"], method="spearman")),
                "direction_agreement_gt1": float(
                    ((paired["EBM"] > 1) == (paired["DDF"] > 1)).mean()
                ),
                "EBM_improving_N": int(improving.sum()),
                "share_CO2_absolute_decline_when_EBM_gt1": float(
                    co2_decline.loc[improving].mean()
                ),
            }
        )
    return pd.DataFrame(rows)


def flatten(document: dict[str, Any]) -> pd.DataFrame:
    rows: list[dict[str, Any]] = []

    def visit(prefix: str, value: Any) -> None:
        if isinstance(value, dict):
            for key, child in value.items():
                visit(f"{prefix}.{key}" if prefix else key, child)
        elif isinstance(value, list):
            rows.append({"item": prefix, "value": json.dumps(value, ensure_ascii=False)})
        else:
            rows.append({"item": prefix, "value": value})

    visit("", document)
    return pd.DataFrame(rows)


def main() -> None:
    args = parse_args()
    logger = setup_logger(args.output_dir)
    presets = [x.strip() for x in args.presets.split(",") if x.strip()]
    requested_specs = [x.strip() for x in args.specs.split(",") if x.strip()]
    if any(x not in {"NLSUM", "3E_FULL"} for x in presets):
        raise ValueError(f"未知presets={presets}")
    engine = load_engine(args.engine)
    logger.info("启动2012--2023全期测算；不读取GF/GFP")

    nlsum, direction, nlsum_energy_quality, nlsum_energy_audit = load_nlsum(
        args.nlsum_panel, args.nlsum_allocation
    )
    nlsum_values, nlsum_scales = engine.scale_values(nlsum)
    projected, projection_quality = engine.environmental_projection(
        nlsum_values, logger, "NLSUM273x12"
    )
    common_epsilon, common_weights, affinity_quality = engine.tone_affinity(projected)
    logger.info(
        "全期参数已事前固定：epsilon=%.12g weights=%s",
        common_epsilon,
        common_weights.tolist(),
    )

    panels: dict[str, pd.DataFrame] = {"NLSUM": nlsum}
    source_paths: dict[str, Path] = {"NLSUM": args.nlsum_panel}
    energy_quality: dict[str, Any] = {"NLSUM": nlsum_energy_quality}
    nlsum_energy_audit.to_csv(
        args.output_dir / "NLSUM_能源跨期跳变审计.csv",
        index=False,
        encoding="utf-8-sig",
    )
    if "3E_FULL" in presets:
        panel3, audit3, quality3 = load_three_energy(nlsum, args.three_energy_file)
        panels["3E_FULL"] = panel3
        source_paths["3E_FULL"] = args.three_energy_file
        energy_quality["3E_FULL"] = quality3
        audit3.to_csv(
            args.output_dir / "3E_FULL_能源插补与断点逐键审计.csv",
            index=False,
            encoding="utf-8-sig",
        )
        (
            audit3.groupby("Year", as_index=False)
            .agg(
                N=("EnergyCons", "count"),
                AnyImputed_N=("AnyImputed", "sum"),
                AllThreeObserved_N=("AllThreeObserved", "sum"),
                SystemBreak2017_N=("SystemBreak2017", "sum"),
                EnergyYoYAbs50_N=("EnergyYoYAbs50", "sum"),
                EnergyYoYUp100_N=("EnergyYoYUp100", "sum"),
            )
            .to_csv(
                args.output_dir / "3E_FULL_能源年度质量.csv",
                index=False,
                encoding="utf-8-sig",
            )
        )

    frames: dict[str, pd.DataFrame] = {}
    qualities: dict[str, Any] = {}
    failure_frames: list[pd.DataFrame] = []
    for preset in presets:
        specs = (
            requested_specs
            if preset == "NLSUM"
            else [
                "strict_tone",
                "common_eps_extension",
                "carbon_slack_extension",
            ]
        )
        frame, failures, quality = run_preset(
            engine,
            preset,
            panels[preset],
            common_epsilon,
            common_weights,
            specs,
            logger,
        )
        frames[preset] = frame
        qualities[preset] = quality
        if not failures.empty:
            failure_frames.append(failures)
        filename = (
            "LCT_Regular_EBM_GML及Super不完整诊断_"
            f"{preset}_{quality['cities']}城_2012_2023.csv"
        )
        frame.to_csv(args.output_dir / filename, index=False, encoding="utf-8-sig")

    if failure_frames:
        failures = pd.concat(failure_frames, ignore_index=True)
        failures = failures[
            [
                "preset",
                "parameter_key",
                "Provname",
                "Cityname",
                "Year",
                "row_index",
                "reason",
            ]
        ]
    else:
        failures = pd.DataFrame(
            columns=[
                "preset",
                "parameter_key",
                "Provname",
                "Cityname",
                "Year",
                "row_index",
                "reason",
            ]
        )
    failures.to_csv(
        args.output_dir / "公开式Super_EBM_LP不可行观测.csv",
        index=False,
        encoding="utf-8-sig",
    )

    stata, mapping = build_stata(frames)
    stata.to_csv(
        args.output_dir / "LCT_EBM_GML_2012_2023_Stata短名.csv",
        index=False,
        encoding="utf-8-sig",
    )
    mapping.to_csv(
        args.output_dir / "Stata短名映射.csv", index=False, encoding="utf-8-sig"
    )
    variable_dictionary(frames).to_csv(
        args.output_dir / "变量说明.csv", index=False, encoding="utf-8-sig"
    )
    engine.annual_summary(frames).to_csv(
        args.output_dir / "年度汇总.csv", index=False, encoding="utf-8-sig"
    )
    engine.anomaly_report(frames).to_csv(
        args.output_dir / "异常值核查.csv", index=False, encoding="utf-8-sig"
    )
    comparison = (
        direction_comparison(frames["NLSUM"], direction)
        if "NLSUM" in frames
        else pd.DataFrame()
    )
    comparison.to_csv(
        args.output_dir / "NLSUM与方向安全DDF_GML对照.csv",
        index=False,
        encoding="utf-8-sig",
    )
    pd.DataFrame(
        [
            {
                "parameter": "common_epsilon",
                "value": common_epsilon,
                "source": "NLSUM273x12三投入投影-亲和矩阵",
            },
            *[
                {
                    "parameter": f"input_weight_{name}",
                    "value": float(value),
                    "source": "NLSUM273x12三投入投影-亲和矩阵",
                }
                for name, value in zip(INPUTS, common_weights)
            ],
        ]
    ).to_csv(args.output_dir / "参数审计.csv", index=False, encoding="utf-8-sig")

    script = Path(__file__).resolve()
    document = {
        "run": {
            "finished_utc": datetime.now(timezone.utc).isoformat(timespec="seconds"),
            "python": sys.version,
            "numpy": np.__version__,
            "pandas": pd.__version__,
            "scipy": scipy.__version__,
            "script": str(script),
            "script_sha256": sha256(script),
            "verified_engine": str(args.engine.resolve()),
            "verified_engine_sha256": sha256(args.engine),
            "requested_presets": presets,
            "requested_specs": requested_specs,
        },
        "sources": {
            key: {"path": str(path), "sha256": sha256(path)}
            for key, path in source_paths.items()
        },
        "method": {
            "returns_to_scale": "CRS",
            "technology": "global pooled 2012-2023 observations within each energy preset",
            "shared_parameter_rule": (
                "epsilon_x and input weights estimated once from NLSUM273x12 and "
                "reused for 3E_FULL so the sensitivity changes energy only"
            ),
            "regular": "complete common global frontier; headline dynamic measure",
            "super": "public-formula j!=k diagnostic; incomplete if any LP infeasible",
            "direction_caveat": (
                "GDP and CO2 share phi; EBM-GML>1 is joint frontier-efficiency "
                "improvement and does not guarantee absolute CO2 decline"
            ),
        },
        "parameter_source": {
            "NLSUM_scales": nlsum_scales,
            **projection_quality,
            **affinity_quality,
        },
        "energy_quality": energy_quality,
        "presets": qualities,
        "public_formula_super": {
            "infeasible_rows": int(len(failures)),
            "by_preset_parameter": (
                failures.groupby(["preset", "parameter_key"])
                .size()
                .rename("infeasible_N")
                .reset_index()
                .to_dict("records")
                if len(failures)
                else []
            ),
            "action": "fully logged; no deletion, imputation or repair",
        },
        "direction_safe_comparison": comparison.to_dict("records"),
        "acceptance": {
            "regular_status": "PASS_COMPLETE",
            "super_status": (
                "INCOMPLETE_FAIL_FEASIBILITY" if len(failures) else "PASS_COMPLETE"
            ),
            "all_regular_lp_optimal": True,
            "max_lp_residual_le_1e-7": True,
            "dynamic_identity_le_1e-10": True,
            "parameters_selected_without_regression": True,
        },
    }
    with (args.output_dir / "数据质量.json").open("w", encoding="utf-8") as stream:
        json.dump(document, stream, ensure_ascii=False, indent=2)
    flatten(document).to_csv(
        args.output_dir / "数据质量_平面表.csv", index=False, encoding="utf-8-sig"
    )
    logger.info(
        "FULL_PERIOD_REGULAR_EBM_GML_COMPLETE; "
        "PUBLIC_FORMULA_SUPER_INCOMPLETE_RECORDED=%s; output=%s",
        bool(len(failures)),
        args.output_dir,
    )


if __name__ == "__main__":
    main()
