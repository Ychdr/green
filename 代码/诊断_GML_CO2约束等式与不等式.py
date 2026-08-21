#!/usr/bin/env python3
"""只改变 CO2 约束，比较 290 城径向 GML 的等式与不等式版本。

输入、样本、能源分配、方向、规模报酬和全局技术集均与正式 290 城
imputed290 口径相同。诊断版本仅将

    sum(lambda * CO2_ref) + beta * CO2_i = CO2_i

改为自由处置不等式

    sum(lambda * CO2_ref) + beta * CO2_i <= CO2_i

所有新结果只写入“GML约束差异诊断”，不覆盖正式测度。
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

import numpy as np
import pandas as pd
from scipy.optimize import linprog


LOWCARBON = Path("/Users/feiyang/Desktop/数据低碳转型")
PROJECT = Path("/Users/feiyang/Desktop/实证研究")
FILLED = LOWCARBON / "整合低碳转型数据_填补后.xlsx"
ENERGY = LOWCARBON / "LCT_GML结果" / "能源分配_sum.csv"
EQUALITY = LOWCARBON / "LCT_GML结果" / "LCT_稳健性_long.csv"
EQUALITY_MAIN = LOWCARBON / "LCT_GML结果" / "LCT_主口径_273.csv"
CLEANED = PROJECT / "整合完成数据_Cleaned.xlsx"
OUT = PROJECT / "GML约束差异诊断"

KEY = ["Provname", "Cityname", "Year"]
CITY = ["Provname", "Cityname"]
CORE = ["FixedCapital", "Employed", "EnergyCons", "GDP", "CO2"]
YEARS = list(range(2012, 2024))


def file_hash(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def require_unique(frame: pd.DataFrame, keys: list[str], label: str) -> None:
    duplicates = int(frame.duplicated(keys).sum())
    if duplicates:
        raise ValueError(f"{label}存在{duplicates}条重复键")


class InequalityDDF:
    """CRS、投入固定、(+GDP,-CO2)方向、CO2自由处置不等式。"""

    def __init__(self, reference: np.ndarray):
        self.reference = np.asarray(reference, dtype=float)
        self.n = self.reference.shape[0]
        self.x = self.reference[:, :3]
        self.y = self.reference[:, 3]
        self.b = self.reference[:, 4]
        self.c = np.zeros(self.n + 1)
        self.c[-1] = -1.0
        self.bounds = [(0.0, None)] * self.n + [(0.0, 1.0)]

        self.a_ub = np.zeros((5, self.n + 1))
        self.a_ub[:3, : self.n] = self.x.T
        self.a_ub[3, : self.n] = -self.y
        self.a_ub[4, : self.n] = self.b

    def solve(self, observation: np.ndarray) -> tuple[float, float]:
        x_i = observation[:3]
        y_i = float(observation[3])
        b_i = float(observation[4])
        a_ub = self.a_ub.copy()
        a_ub[3, -1] = y_i
        a_ub[4, -1] = b_i
        b_ub = np.r_[x_i, -y_i, b_i]
        result = linprog(
            self.c,
            A_ub=a_ub,
            b_ub=b_ub,
            bounds=self.bounds,
            method="highs",
            options={"presolve": True},
        )
        if not result.success:
            raise RuntimeError(
                f"LP非最优：status={result.status}, message={result.message}"
            )
        beta = max(0.0, float(result.x[-1]))
        slack = float(b_i - (self.b @ result.x[: self.n] + beta * b_i))
        return beta, slack


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for path in [FILLED, ENERGY, EQUALITY, EQUALITY_MAIN, CLEANED]:
        if not path.exists():
            raise FileNotFoundError(path)

    filled = pd.read_excel(FILLED, sheet_name="Sheet1")
    filled = filled.loc[filled["Year"].isin(YEARS), KEY + CORE].copy()
    require_unique(filled, KEY, "290城填补面板")
    if len(filled) != 3480 or filled[CITY].drop_duplicates().shape[0] != 290:
        raise ValueError("填补样本不再是290城×12年")

    energy = pd.read_csv(ENERGY, encoding="utf-8-sig")
    require_unique(energy, KEY, "夜光sum能源")
    panel = filled.drop(columns=["EnergyCons"]).merge(
        energy[
            KEY
            + [
                "EnergyCons",
                "sum",
                "ProvinceLight",
                "LightShare",
                "ProvinceEnergy",
            ]
        ],
        on=KEY,
        how="left",
        validate="one_to_one",
    )
    panel = panel.sort_values(KEY).reset_index(drop=True)
    if panel[CORE].isna().any().any() or (panel[CORE] <= 0).any().any():
        raise ValueError("同口径290城投入产出存在缺失或非正值")
    if not (panel.groupby(CITY)["Year"].nunique() == len(YEARS)).all():
        raise ValueError("同口径290城面板不平衡")

    scale = panel[CORE].mean()
    values = panel[CORE].div(scale).to_numpy(dtype=float)
    solver = InequalityDDF(values)
    distances = np.empty(len(panel), dtype=float)
    slacks = np.empty(len(panel), dtype=float)
    for position, observation in enumerate(values):
        distances[position], slacks[position] = solver.solve(observation)
        if (position + 1) % 250 == 0 or position + 1 == len(panel):
            print(f"D_global_inequality: {position + 1}/{len(panel)}", flush=True)

    panel["D_global_inequality"] = distances
    panel["CO2_disposal_slack_scaled"] = slacks
    panel["LCT_GML_inequality_actual"] = np.nan
    for _, group in panel.groupby(CITY, sort=False):
        indexes = group.sort_values("Year").index.to_numpy()
        previous = indexes[:-1]
        current = indexes[1:]
        panel.loc[current, "LCT_GML_inequality_actual"] = (
            1.0 + panel.loc[previous, "D_global_inequality"].to_numpy()
        ) / (1.0 + panel.loc[current, "D_global_inequality"].to_numpy())
    panel["LCT_GML_inequality_f1"] = panel.groupby(CITY, sort=False)[
        "LCT_GML_inequality_actual"
    ].shift(-1)

    equality = pd.read_csv(EQUALITY, encoding="utf-8-sig")
    equality = equality.loc[
        equality["spec"].eq("imputed290"), KEY + ["D_global", "LCT"]
    ].rename(
        columns={"D_global": "D_global_equality", "LCT": "LCT_GML_equality_actual"}
    )
    require_unique(equality, KEY, "正式290城等式GML")
    panel = panel.merge(equality, on=KEY, how="left", validate="one_to_one")
    panel["LCT_GML_equality_f1"] = panel.groupby(CITY, sort=False)[
        "LCT_GML_equality_actual"
    ].shift(-1)

    # 已正式测算的预设GML稳健口径，统一改为基期t记录，供同一Stata模型比较。
    variants: list[tuple[str, pd.DataFrame]] = []
    main273 = pd.read_csv(EQUALITY_MAIN, encoding="utf-8-sig")
    variants.append(("main273", main273[KEY + ["LCT"]].copy()))
    robust_all = pd.read_csv(EQUALITY, encoding="utf-8-sig")
    for specification in ["input_output", "vrs", "mean_energy"]:
        variants.append(
            (
                specification,
                robust_all.loc[
                    robust_all["spec"].eq(specification), KEY + ["LCT"]
                ].copy(),
            )
        )
    for specification, variant in variants:
        require_unique(variant, KEY, f"{specification}正式GML")
        variant = variant.sort_values(KEY)
        variant[f"LCT_GML_{specification}_f1"] = variant.groupby(CITY, sort=False)[
            "LCT"
        ].shift(-1)
        panel = panel.merge(
            variant[KEY + [f"LCT_GML_{specification}_f1"]],
            on=KEY,
            how="left",
            validate="one_to_one",
        )
    for variable in CORE:
        next_value = panel.groupby(CITY, sort=False)[variable].shift(-1)
        panel[f"next_growth_{variable}"] = next_value / panel[variable] - 1.0
    for variable in ["sum", "ProvinceLight", "LightShare", "ProvinceEnergy"]:
        next_value = panel.groupby(CITY, sort=False)[variable].shift(-1)
        panel[f"next_growth_{variable}"] = next_value / panel[variable] - 1.0
    panel["energy_growth_decomposition_residual"] = (
        1.0 + panel["next_growth_EnergyCons"]
        - (1.0 + panel["next_growth_ProvinceEnergy"])
        * (1.0 + panel["next_growth_LightShare"])
    )
    panel["distance_difference_ineq_minus_eq"] = (
        panel["D_global_inequality"] - panel["D_global_equality"]
    )
    panel["LCT_difference_ineq_minus_eq"] = (
        panel["LCT_GML_inequality_actual"] - panel["LCT_GML_equality_actual"]
    )
    panel["improvement_class_equal"] = (
        (panel["LCT_GML_inequality_actual"] > 1)
        == (panel["LCT_GML_equality_actual"] > 1)
    ).where(panel["LCT_GML_inequality_actual"].notna())

    actual = panel.dropna(
        subset=["LCT_GML_inequality_actual", "LCT_GML_equality_actual"]
    )
    distance_diff = panel["distance_difference_ineq_minus_eq"].abs()
    lct_diff = actual["LCT_difference_ineq_minus_eq"].abs()
    report = {
        "design": {
            "sample": "290城填补平衡面板",
            "years": "2012-2023",
            "inputs": ["FixedCapital", "Employed", "EnergyCons_sum"],
            "good_output": "GDP",
            "bad_output": "CO2",
            "direction": "inputs fixed, +GDP, -CO2",
            "returns_to_scale": "CRS",
            "global_reference": "all 2012-2023 observations",
            "only_change": "CO2 weak-disposability equality -> free-disposability inequality",
        },
        "input_hashes": {
            str(path): file_hash(path)
            for path in [FILLED, ENERGY, EQUALITY, EQUALITY_MAIN, CLEANED]
        },
        "quality": {
            "rows": int(len(panel)),
            "cities": int(panel[CITY].drop_duplicates().shape[0]),
            "lp_nonoptimal": 0,
            "distance_min": float(panel["D_global_inequality"].min()),
            "distance_max": float(panel["D_global_inequality"].max()),
            "co2_slack_scaled_max": float(panel["CO2_disposal_slack_scaled"].max()),
            "co2_slack_positive_gt_1e_10": int(
                (panel["CO2_disposal_slack_scaled"] > 1e-10).sum()
            ),
            "actual_lct_rows": int(len(actual)),
        },
        "comparison": {
            "distance_mean_abs_difference": float(distance_diff.mean()),
            "distance_max_abs_difference": float(distance_diff.max()),
            "distance_equal_within_1e_12_share": float((distance_diff < 1e-12).mean()),
            "lct_mean_equality": float(actual["LCT_GML_equality_actual"].mean()),
            "lct_mean_inequality": float(actual["LCT_GML_inequality_actual"].mean()),
            "lct_sd_equality": float(actual["LCT_GML_equality_actual"].std()),
            "lct_sd_inequality": float(actual["LCT_GML_inequality_actual"].std()),
            "lct_pearson": float(
                actual[["LCT_GML_equality_actual", "LCT_GML_inequality_actual"]]
                .corr()
                .iloc[0, 1]
            ),
            "lct_mean_abs_difference": float(lct_diff.mean()),
            "lct_max_abs_difference": float(lct_diff.max()),
            "lct_equal_within_1e_12_share": float((lct_diff < 1e-12).mean()),
            "improvement_class_agreement_share": float(
                actual["improvement_class_equal"].mean()
            ),
        },
    }

    variant_columns = [f"LCT_GML_{specification}_f1" for specification, _ in variants]
    energy_components = ["sum", "ProvinceLight", "LightShare", "ProvinceEnergy"]
    output_columns = KEY + CORE + energy_components + [
        "D_global_equality",
        "D_global_inequality",
        "CO2_disposal_slack_scaled",
        "distance_difference_ineq_minus_eq",
        "LCT_GML_equality_actual",
        "LCT_GML_inequality_actual",
        "LCT_GML_equality_f1",
        "LCT_GML_inequality_f1",
        "LCT_difference_ineq_minus_eq",
        "improvement_class_equal",
    ] + variant_columns + [
        f"next_growth_{variable}" for variable in CORE + energy_components
    ] + ["energy_growth_decomposition_residual"]
    panel[output_columns].to_csv(
        OUT / "GML等式与不等式_290城逐键比较.csv",
        index=False,
        encoding="utf-8-sig",
    )

    # 2022基期对应2023终点；仅列Cleaned共同面板且GML连接有效的城市。
    clean_gf = pd.read_excel(CLEANED, sheet_name="Sheet1", usecols=KEY + ["GF"])
    jump = panel.loc[
        panel["Year"].eq(2022)
        & panel["LCT_GML_equality_f1"].notna()
        & panel["next_growth_EnergyCons"].abs().ge(0.50),
        KEY
        + [
            "EnergyCons",
            "next_growth_EnergyCons",
            "LightShare",
            "next_growth_LightShare",
            "ProvinceEnergy",
            "next_growth_ProvinceEnergy",
            "sum",
            "next_growth_sum",
            "ProvinceLight",
            "next_growth_ProvinceLight",
            "energy_growth_decomposition_residual",
            "LCT_GML_equality_f1",
            "LCT_GML_inequality_f1",
        ],
    ].merge(clean_gf, on=KEY, how="inner", validate="one_to_one")
    jump["EnergyCons_2023"] = jump["EnergyCons"] * (
        1.0 + jump["next_growth_EnergyCons"]
    )
    jump["LightShare_2023"] = jump["LightShare"] * (
        1.0 + jump["next_growth_LightShare"]
    )
    jump["ProvinceEnergy_2023"] = jump["ProvinceEnergy"] * (
        1.0 + jump["next_growth_ProvinceEnergy"]
    )
    jump = jump.rename(columns={"EnergyCons": "EnergyCons_2022"})
    jump = jump.rename(
        columns={
            "LightShare": "LightShare_2022",
            "ProvinceEnergy": "ProvinceEnergy_2022",
            "sum": "NightLightSum_2022",
            "ProvinceLight": "ProvinceLight_2022",
        }
    )
    jump = jump.sort_values(
        "next_growth_EnergyCons", key=lambda series: series.abs(), ascending=False
    )
    jump.to_csv(
        OUT / "2023能源跳变城市清单.csv", index=False, encoding="utf-8-sig"
    )
    province_jump = (
        jump.groupby("Provname", as_index=False)
        .agg(
            cities=("Cityname", "nunique"),
            mean_abs_energy_growth=("next_growth_EnergyCons", lambda values: values.abs().mean()),
            province_energy_growth=("next_growth_ProvinceEnergy", "first"),
            mean_light_share_growth=("next_growth_LightShare", "mean"),
            mean_GF_2022=("GF", "mean"),
            mean_GML_2022_to_2023=("LCT_GML_equality_f1", "mean"),
        )
        .sort_values(["cities", "Provname"], ascending=[False, True])
    )
    province_jump.to_csv(
        OUT / "2023能源跳变省份汇总.csv", index=False, encoding="utf-8-sig"
    )
    province_change = (
        energy[["Provname", "Year", "ProvinceLight", "ProvinceEnergy"]]
        .drop_duplicates()
        .sort_values(["Provname", "Year"])
    )
    province_change["ProvinceLight_growth"] = province_change.groupby("Provname")[
        "ProvinceLight"
    ].pct_change(fill_method=None)
    province_change["ProvinceEnergy_growth"] = province_change.groupby("Provname")[
        "ProvinceEnergy"
    ].pct_change(fill_method=None)
    province_change.loc[province_change["Year"].isin([2022, 2023])].to_csv(
        OUT / "2022_2023省级夜光与能源变化.csv",
        index=False,
        encoding="utf-8-sig",
    )
    (OUT / "GML等式与不等式_质量报告.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
