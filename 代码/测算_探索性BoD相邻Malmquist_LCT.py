#!/usr/bin/env python3
"""探索性构造“结果导向低碳状态指数 + BoD相邻Malmquist”。

本程序借鉴 Gao, Zhou and Wen (2025) 的 modified BoD-Malmquist 架构，
但不照搬其指标体系。为避免被解释变量与 GF、GFP、控制变量及机制变量
机械重叠，状态指标只使用三个结果变量：

1. 实际碳生产率（2012价实际GDP/CO2）；
2. 人均CO2排放的倒数（年平均人口/CO2）；
3. 建成区绿化覆盖率。

重要边界：前两个指标共享 CO2 分母，且绿化数据存在明显跨期跳变，故结果
必须命名为“探索性BoD低碳状态变化”，不得替代主口径LCT，也不得按回归
显著性选择贡献界限、样本或数据处理方法。

时间规则：状态值覆盖2012-2022；相邻Malmquist记录在基期t，衡量t到t+1，
因此动态指标覆盖2012-2021。无2023绿化数据，不作外推或静默填补。
"""

from __future__ import annotations

import hashlib
import json
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable

import numpy as np
import pandas as pd
from scipy.optimize import linprog


PROJECT = Path("/Users/feiyang/Desktop/实证研究")
LOWCARBON = Path("/Users/feiyang/Desktop/数据低碳转型")
GREENFIN = Path("/Users/feiyang/Desktop/数据绿色金融")
OUT = PROJECT / "LCT探索性BoD相邻Malmquist结果"

CLEAN = PROJECT / "整合完成数据_Cleaned.xlsx"
RGDP = LOWCARBON / "地级市实际GDP数据.xlsx"
CO2 = LOWCARBON / "各地级市CO2总排放量.xlsx"
POP = GREENFIN / "绿色创新" / "绿色专利与人口.xlsx"
GREEN = GREENFIN / "政府引导" / "绿地面积及建成区绿化覆盖面积_市辖区.xlsx"
SOURCE_PDF = Path("/Users/feiyang/Downloads/1-s2.0-S019592552400266X-main.pdf")

KEY = ["Provname", "Cityname", "Year"]
STATE_YEARS = list(range(2012, 2023))
INDICATORS = ["CP_real", "InvPC_CO2", "Greening"]
INDICATOR_ORDER = {name: idx for idx, name in enumerate(INDICATORS)}


@dataclass(frozen=True)
class Band:
    name: str
    lower: float
    upper: float
    role: str


N_IND = len(INDICATORS)
BANDS = [
    Band("main_L020_U080", 0.6 / N_IND, 2.4 / N_IND, "预注册探索性主口径"),
    Band("sens_L0167_U0667", 0.5 / N_IND, 2.0 / N_IND, "贡献界限敏感性1"),
    Band("sens_L025_U050", 0.75 / N_IND, 1.5 / N_IND, "贡献界限敏感性2"),
]


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def require_unique(frame: pd.DataFrame, key: list[str], label: str) -> None:
    duplicates = int(frame.duplicated(key).sum())
    if duplicates:
        raise ValueError(f"{label}存在{duplicates}条重复键：{key}")


def add_row(A: list[np.ndarray], b: list[float], row: np.ndarray, rhs: float) -> None:
    A.append(np.asarray(row, dtype=float))
    b.append(float(rhs))


def lp_system(X: np.ndarray, c_index: int, lower: float, upper: float, mode: str):
    """构造Gao等式(1)-(4)的线性不等式系统。

    原文式(3)/(4)排版中的分母下标有歧义。本程序按“被评价城市c的总得分”
    解释贡献份额，即 w_i I_ci / sum_k(w_k I_ck)，这与pie-share约束和
    每一指标对被评价城市总得分的贡献含义一致。
    """
    x = X[c_index]
    A: list[np.ndarray] = []
    b: list[float] = []

    if mode == "best":
        # sum_i w_i I_ji <= 1, for every reference city j.
        for row in X:
            add_row(A, b, row, 1.0)
    elif mode == "worst":
        # sum_i w_i I_ji >= 1.
        for row in X:
            add_row(A, b, -row, -1.0)
    else:
        raise ValueError(mode)

    # L <= w_i I_ci / z_c <= U, z_c=sum_k w_k I_ck.
    for i in range(X.shape[1]):
        row_lower = lower * x.copy()
        row_lower[i] -= x[i]
        add_row(A, b, row_lower, 0.0)

        row_upper = -upper * x.copy()
        row_upper[i] += x[i]
        add_row(A, b, row_upper, 0.0)

    return np.vstack(A), np.asarray(b), x


def solve_primary(
    X: np.ndarray,
    c_index: int,
    lower: float,
    upper: float,
    mode: str,
):
    A, b, x = lp_system(X, c_index, lower, upper, mode)
    objective = -x if mode == "best" else x
    result = linprog(
        objective,
        A_ub=A,
        b_ub=b,
        bounds=[(0.0, None)] * X.shape[1],
        method="highs",
    )
    if not result.success:
        raise RuntimeError(
            f"{mode} LP失败 city_index={c_index}: status={result.status}, {result.message}"
        )
    z = float(x @ result.x)
    return result.x.astype(float), z, A, b, x


def lexicographic_tie_break(
    X: np.ndarray,
    c_index: int,
    lower: float,
    upper: float,
    mode: str,
    order: Iterable[int],
):
    """先固定最优得分，再按给定顺序逐一最小化权重，得到确定性唯一解。"""
    primary_w, z_star, A, b, x = solve_primary(X, c_index, lower, upper, mode)
    A_work = [row.copy() for row in A]
    b_work = [float(value) for value in b]
    # HiGHS在连续逐层固定时需要略高于其内部可行性容差；该容差仍远低于
    # 后续1e-6的主目标验收阈值。
    z_tol = max(2e-6, 2e-6 * abs(z_star))
    add_row(A_work, b_work, x, z_star + z_tol)
    add_row(A_work, b_work, -x, -z_star + z_tol)

    current = primary_w.copy()
    for idx in order:
        objective = np.zeros(X.shape[1])
        objective[idx] = 1.0
        result = linprog(
            objective,
            A_ub=np.vstack(A_work),
            b_ub=np.asarray(b_work),
            bounds=[(0.0, None)] * X.shape[1],
            method="highs",
        )
        if not result.success:
            raise RuntimeError(
                f"{mode} lexicographic LP失败 city_index={c_index}, weight={idx}: "
                f"status={result.status}, {result.message}"
            )
        current = result.x.astype(float)
        value = float(current[idx])
        w_tol = max(2e-7, 2e-6 * (1.0 + abs(value)))
        unit = np.zeros(X.shape[1])
        unit[idx] = 1.0
        add_row(A_work, b_work, unit, value + w_tol)
        add_row(A_work, b_work, -unit, -value + w_tol)

    z_final = float(x @ current)
    shares = current * x / z_final
    diagnostics = {
        "primary_z": z_star,
        "final_z": z_final,
        "abs_z_change": abs(z_final - z_star),
        "max_ineq_violation": max(0.0, float(np.max(A @ current - b))),
        "share_min": float(shares.min()),
        "share_max": float(shares.max()),
        "weight_l1": float(np.sum(np.abs(current))),
    }
    return current, primary_w, diagnostics


def solve_year(X: np.ndarray, band: Band, year: int):
    rows = []
    reverse_weights: dict[tuple[int, str], np.ndarray] = {}
    for c_index in range(X.shape[0]):
        result: dict[str, object] = {"row_index": c_index, "Year": year, "spec": band.name}
        for mode in ["best", "worst"]:
            w, primary_w, diag = lexicographic_tie_break(
                X,
                c_index,
                band.lower,
                band.upper,
                mode,
                order=range(X.shape[1]),
            )
            result[f"w_{mode}"] = w
            result[f"w_{mode}_primary"] = primary_w
            for key, value in diag.items():
                result[f"{mode}_{key}"] = value

            # 仅主贡献带宽做反向顺序审计，识别权重非唯一性对PC的影响。
            if band.name == BANDS[0].name:
                w_rev, _, _ = lexicographic_tie_break(
                    X,
                    c_index,
                    band.lower,
                    band.upper,
                    mode,
                    order=reversed(range(X.shape[1])),
                )
                reverse_weights[(c_index, mode)] = w_rev
        rows.append(result)
    return rows, reverse_weights


def weighted_score(weights: np.ndarray, values: np.ndarray) -> float:
    return float(np.dot(weights, values))


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    sources = [CLEAN, RGDP, CO2, POP, GREEN, SOURCE_PDF]
    for path in sources:
        if not path.exists():
            raise FileNotFoundError(path)

    clean = pd.read_excel(CLEAN, sheet_name="Sheet1", usecols=KEY)
    require_unique(clean, KEY, "Cleaned键")
    clean = clean.loc[clean["Year"].isin(STATE_YEARS)].copy()

    rgdp = pd.read_excel(RGDP, sheet_name="Sheet1", usecols=KEY + ["实际GDP"])
    require_unique(rgdp, KEY, "实际GDP")
    rgdp = rgdp.rename(columns={"实际GDP": "RGDP_2012price_100m"})

    co2 = pd.read_excel(CO2, sheet_name="Sheet1", usecols=KEY + ["CO2排放量_吨"])
    require_unique(co2, KEY, "CO2")
    co2 = co2.rename(columns={"CO2排放量_吨": "CO2_ton"})

    # 只读取“人口”sheet，不读取或使用该工作簿中的绿色专利sheet。
    pop = pd.read_excel(POP, sheet_name="人口", usecols=KEY + ["年平均人口(万人)"])
    require_unique(pop, KEY, "年平均人口")
    pop = pop.rename(columns={"年平均人口(万人)": "AveragePopulation_10k"})

    green = pd.read_excel(GREEN, sheet_name="绿地面积及建成区绿化覆盖面积_市辖区")
    require_unique(green, KEY, "绿化覆盖率")
    green = green.rename(columns={"Greening": "Greening"})

    merged = (
        clean.merge(rgdp, on=KEY, how="left", validate="one_to_one")
        .merge(co2, on=KEY, how="left", validate="one_to_one")
        .merge(pop, on=KEY, how="left", validate="one_to_one")
        .merge(green, on=KEY, how="left", validate="one_to_one")
    )
    merged["CP_real"] = merged["RGDP_2012price_100m"] * 10000.0 / merged["CO2_ton"]
    merged["InvPC_CO2"] = merged["AveragePopulation_10k"] * 10000.0 / merged["CO2_ton"]

    for column in ["RGDP_2012price_100m", "CO2_ton", "AveragePopulation_10k"] + INDICATORS:
        bad = merged[column].notna() & ~(merged[column] > 0)
        if bad.any():
            raise ValueError(f"{column}存在非正值：{merged.loc[bad, KEY + [column]].head().to_dict('records')}")

    complete = merged[INDICATORS].notna().all(axis=1)
    city_counts = merged.loc[complete].groupby(["Provname", "Cityname"])["Year"].nunique()
    balanced_cities = city_counts[city_counts.eq(len(STATE_YEARS))].index
    balanced_keys = set(balanced_cities.tolist())
    data = merged.loc[
        [(p, c) in balanced_keys for p, c in zip(merged["Provname"], merged["Cityname"])]
    ].copy()
    data = data.sort_values(KEY).reset_index(drop=True)
    require_unique(data, KEY, "207城平衡状态面板")
    if len(data) != 207 * 11 or data["Cityname"].nunique() != 207:
        raise ValueError(
            f"预注册平衡样本不再是207城×11年：N={len(data)}, cities={data['Cityname'].nunique()}"
        )
    if data[INDICATORS].isna().any().any():
        raise ValueError("平衡样本仍含指标缺失")

    # 预注册处理：在完整平衡样本上做pooled p1/p99 winsor；不逐年min-max。
    transform_rows = []
    for column in INDICATORS:
        p01 = float(data[column].quantile(0.01))
        p99 = float(data[column].quantile(0.99))
        winsor = data[column].clip(p01, p99)
        median = float(winsor.median())
        if not (p01 > 0 and p99 > p01 and median > 0):
            raise ValueError(f"{column}变换参数异常")
        data[f"{column}_winsor"] = winsor
        data[f"{column}_scaled"] = winsor / median
        transform_rows.append(
            {
                "indicator": column,
                "orientation": "positive_benefit",
                "raw_min": float(data[column].min()),
                "pooled_p01": p01,
                "pooled_p99": p99,
                "raw_max": float(data[column].max()),
                "winsor_median_scale": median,
                "clipped_low_N": int((data[column] < p01).sum()),
                "clipped_high_N": int((data[column] > p99).sum()),
                "transformation": "clip pooled p1/p99, then divide by pooled winsor median",
            }
        )
    transform = pd.DataFrame(transform_rows)

    # 绿化异常与跨期跳变单列，不删除城市/年份。
    all_green_outliers = merged.loc[merged["Greening"].gt(100), KEY + ["Greening"]].copy()
    data["Greening_change_pp"] = data.groupby(["Provname", "Cityname"])["Greening"].diff()
    green_jumps = data.loc[
        data["Greening_change_pp"].abs().gt(10),
        KEY + ["Greening", "Greening_change_pp"],
    ].copy()

    scaled_cols = [f"{column}_scaled" for column in INDICATORS]
    state_parts: list[pd.DataFrame] = []
    lp_audit_rows: list[dict[str, object]] = []
    reverse_store: dict[tuple[str, int, int, str], np.ndarray] = {}

    for band in BANDS:
        if not (N_IND * band.lower <= 1 + 1e-12 and N_IND * band.upper >= 1 - 1e-12):
            raise ValueError(f"贡献界限不可行：{band}")
        for year in STATE_YEARS:
            year_data = data.loc[data["Year"].eq(year)].sort_values(["Provname", "Cityname"]).copy()
            if len(year_data) != 207:
                raise ValueError(f"{year}年参考集不是207城")
            X = year_data[scaled_cols].to_numpy(float)
            solved, reverse = solve_year(X, band, year)
            if len(solved) != 207:
                raise ValueError("LP结果数异常")

            output = year_data[KEY + INDICATORS + [f"{c}_winsor" for c in INDICATORS] + scaled_cols].copy()
            output["spec"] = band.name
            output["contribution_L"] = band.lower
            output["contribution_U"] = band.upper
            output["reference_cities"] = len(X)
            for mode in ["best", "worst"]:
                W = np.vstack([row[f"w_{mode}"] for row in solved])
                WP = np.vstack([row[f"w_{mode}_primary"] for row in solved])
                for i, indicator in enumerate(INDICATORS):
                    output[f"w_{mode}_{indicator}"] = W[:, i]
                    output[f"w_{mode}_primary_{indicator}"] = WP[:, i]
                output[f"score_{mode}"] = np.einsum("ij,ij->i", W, X)
                output[f"score_{mode}_primary"] = np.einsum("ij,ij->i", WP, X)

            W_best = output[[f"w_best_{c}" for c in INDICATORS]].to_numpy(float)
            W_worst = output[[f"w_worst_{c}" for c in INDICATORS]].to_numpy(float)
            W_combined = np.sqrt(W_best * W_worst)
            for i, indicator in enumerate(INDICATORS):
                output[f"w_combined_{indicator}"] = W_combined[:, i]
            output["BoD_state_CI"] = np.einsum("ij,ij->i", W_combined, X)
            output["share_sum_best"] = (
                (W_best * X).sum(axis=1) / output["score_best"].to_numpy(float)
            )
            output["share_sum_worst"] = (
                (W_worst * X).sum(axis=1) / output["score_worst"].to_numpy(float)
            )
            state_parts.append(output)

            for c_index, row in enumerate(solved):
                audit = {
                    "spec": band.name,
                    "Year": year,
                    "Provname": output.iloc[c_index]["Provname"],
                    "Cityname": output.iloc[c_index]["Cityname"],
                }
                for mode in ["best", "worst"]:
                    for key in [
                        "primary_z",
                        "final_z",
                        "abs_z_change",
                        "max_ineq_violation",
                        "share_min",
                        "share_max",
                        "weight_l1",
                    ]:
                        audit[f"{mode}_{key}"] = row[f"{mode}_{key}"]
                lp_audit_rows.append(audit)
            if band.name == BANDS[0].name:
                for (c_index, mode), weight in reverse.items():
                    reverse_store[(band.name, year, c_index, mode)] = weight

    states = pd.concat(state_parts, ignore_index=True)
    lp_audit = pd.DataFrame(lp_audit_rows)

    # 相邻Fisher/Malmquist：PC(t,t+1)记录在基期t。
    dynamic_rows: list[dict[str, object]] = []
    for band in BANDS:
        state_spec = states.loc[states["spec"].eq(band.name)].sort_values(KEY).copy()
        for year in range(2012, 2022):
            current = state_spec.loc[state_spec["Year"].eq(year)].sort_values(["Provname", "Cityname"]).reset_index(drop=True)
            future = state_spec.loc[state_spec["Year"].eq(year + 1)].sort_values(["Provname", "Cityname"]).reset_index(drop=True)
            if not current[["Provname", "Cityname"]].equals(future[["Provname", "Cityname"]]):
                raise ValueError(f"{year}->{year+1}城市顺序不一致")
            X_t = current[scaled_cols].to_numpy(float)
            X_f = future[scaled_cols].to_numpy(float)
            W_t = current[[f"w_combined_{c}" for c in INDICATORS]].to_numpy(float)
            W_f = future[[f"w_combined_{c}" for c in INDICATORS]].to_numpy(float)
            ratio_t = np.einsum("ij,ij->i", W_t, X_f) / np.einsum("ij,ij->i", W_t, X_t)
            ratio_f = np.einsum("ij,ij->i", W_f, X_f) / np.einsum("ij,ij->i", W_f, X_t)
            pc = np.sqrt(ratio_t * ratio_f)
            ci_ratio = future["BoD_state_CI"].to_numpy(float) / current["BoD_state_CI"].to_numpy(float)
            greening_change = X_f[:, INDICATOR_ORDER["Greening"]] * 0.0 + (
                future["Greening"].to_numpy(float) - current["Greening"].to_numpy(float)
            )

            if not (np.isfinite(pc).all() and (pc > 0).all()):
                raise ValueError(f"{band.name} {year} PC存在非正或非有限值")
            for idx in range(len(current)):
                record = {
                    "Provname": current.iloc[idx]["Provname"],
                    "Cityname": current.iloc[idx]["Cityname"],
                    "Year": year,
                    "EndYear": year + 1,
                    "spec": band.name,
                    "contribution_L": band.lower,
                    "contribution_U": band.upper,
                    "BoD_AM": float(pc[idx]),
                    "BoD_AM_logpct": float(100.0 * np.log(pc[idx])),
                    "ratio_using_t_weights": float(ratio_t[idx]),
                    "ratio_using_t1_weights": float(ratio_f[idx]),
                    "simple_CI_ratio": float(ci_ratio[idx]),
                    "BoD_state_CI_t": float(current.iloc[idx]["BoD_state_CI"]),
                    "BoD_state_CI_t1": float(future.iloc[idx]["BoD_state_CI"]),
                    "Greening_change_t_to_t1": float(greening_change[idx]),
                }
                if band.name == BANDS[0].name:
                    wgb_t = reverse_store[(band.name, year, idx, "best")]
                    wwb_t = reverse_store[(band.name, year, idx, "worst")]
                    wgb_f = reverse_store[(band.name, year + 1, idx, "best")]
                    wwb_f = reverse_store[(band.name, year + 1, idx, "worst")]
                    wr_t = np.sqrt(wgb_t * wwb_t)
                    wr_f = np.sqrt(wgb_f * wwb_f)
                    rr_t = weighted_score(wr_t, X_f[idx]) / weighted_score(wr_t, X_t[idx])
                    rr_f = weighted_score(wr_f, X_f[idx]) / weighted_score(wr_f, X_t[idx])
                    pc_rev = float(np.sqrt(rr_t * rr_f))
                    record["BoD_AM_reverse_lex"] = pc_rev
                    record["abs_main_reverse_diff"] = abs(float(pc[idx]) - pc_rev)
                dynamic_rows.append(record)

    dynamic_long = pd.DataFrame(dynamic_rows)
    main = dynamic_long.loc[dynamic_long["spec"].eq(BANDS[0].name)].copy()
    sens1 = dynamic_long.loc[dynamic_long["spec"].eq(BANDS[1].name), KEY + ["BoD_AM", "BoD_AM_logpct"]].rename(
        columns={"BoD_AM": "BoD_AM_sens1", "BoD_AM_logpct": "BoD_AM_logpct_sens1"}
    )
    sens2 = dynamic_long.loc[dynamic_long["spec"].eq(BANDS[2].name), KEY + ["BoD_AM", "BoD_AM_logpct"]].rename(
        columns={"BoD_AM": "BoD_AM_sens2", "BoD_AM_logpct": "BoD_AM_logpct_sens2"}
    )
    stata = main.merge(sens1, on=KEY, how="left", validate="one_to_one").merge(
        sens2, on=KEY, how="left", validate="one_to_one"
    )
    stata["BoD_AM_reverse_logpct"] = 100.0 * np.log(stata["BoD_AM_reverse_lex"])
    stata = stata.rename(
        columns={
            "BoD_AM": "LCT_BoD_AM_explore",
            "BoD_AM_logpct": "LCT_BoD_AM_logpct_explore",
            "BoD_AM_sens1": "LCT_BoD_AM_sens1",
            "BoD_AM_logpct_sens1": "LCT_BoD_AM_logpct_sens1",
            "BoD_AM_sens2": "LCT_BoD_AM_sens2",
            "BoD_AM_logpct_sens2": "LCT_BoD_AM_logpct_sens2",
            "BoD_AM_reverse_logpct": "LCT_BoD_AM_reverse_logpct",
        }
    )

    reverse_diff_counts = {
        "abs_diff_gt_1e-4_N": int(stata["abs_main_reverse_diff"].gt(1e-4).sum()),
        "abs_diff_gt_1e-3_N": int(stata["abs_main_reverse_diff"].gt(1e-3).sum()),
        "abs_diff_gt_1e-2_N": int(stata["abs_main_reverse_diff"].gt(1e-2).sum()),
    }
    main_jump = stata["Greening_change_t_to_t1"].abs().gt(10)
    abs_logpc = stata["LCT_BoD_AM_logpct_explore"].abs()
    top1_n = int(np.ceil(len(stata) * 0.01))
    top5_n = int(np.ceil(len(stata) * 0.05))
    greening_pc_diagnostics = {
        "abs_greening_change_gt10_N": int(main_jump.sum()),
        "abs_greening_change_gt10_share": float(main_jump.mean()),
        "correlation_greening_change_logPC": float(
            stata["Greening_change_t_to_t1"].corr(stata["LCT_BoD_AM_logpct_explore"])
        ),
        "mean_abs_logPC_jump_gt10": float(abs_logpc.loc[main_jump].mean()),
        "mean_abs_logPC_other": float(abs_logpc.loc[~main_jump].mean()),
        "top1pct_abs_logPC_N": top1_n,
        "top1pct_abs_logPC_jump_gt10_N": int(
            main_jump.loc[abs_logpc.nlargest(top1_n).index].sum()
        ),
        "top5pct_abs_logPC_N": top5_n,
        "top5pct_abs_logPC_jump_gt10_N": int(
            main_jump.loc[abs_logpc.nlargest(top5_n).index].sum()
        ),
    }

    # 公式与约束验收。
    quality = {
        "generated_by": str(Path(__file__).resolve()),
        "construct_label": "探索性BoD低碳状态变化（非主LCT）",
        "paper_architecture": "Gao, Zhou and Wen (2025), modified BoD adjacent Fisher-Malmquist",
        "source_files_sha256": {str(path): sha256(path) for path in sources},
        "sample": {
            "state_rows": int(len(data)),
            "state_cities": int(data["Cityname"].nunique()),
            "state_year_min": int(data["Year"].min()),
            "state_year_max": int(data["Year"].max()),
            "adjacent_main_rows": int(len(stata)),
            "adjacent_year_min": int(stata["Year"].min()),
            "adjacent_year_max": int(stata["Year"].max()),
            "all_keys_unique": bool(not stata.duplicated(KEY).any()),
        },
        "data_quality": {
            "all_matched_greening_over_100_N": int(len(all_green_outliers)),
            "balanced_sample_greening_over_100_N": int(data["Greening"].gt(100).sum()),
            "balanced_sample_abs_greening_jump_gt10_N": int(len(green_jumps)),
            "missing_in_balanced_indicators": int(data[INDICATORS].isna().sum().sum()),
            "pooled_winsor_used": True,
            "year_specific_minmax_used": False,
            "imputation_or_extrapolation_used": False,
            **greening_pc_diagnostics,
        },
        "lp_checks": {
            "all_primary_and_tiebreak_LPs_optimal": True,
            "max_abs_primary_final_score_change": float(
                lp_audit[["best_abs_z_change", "worst_abs_z_change"]].to_numpy().max()
            ),
            "max_inequality_violation": float(
                lp_audit[["best_max_ineq_violation", "worst_max_ineq_violation"]].to_numpy().max()
            ),
            "min_contribution_share": float(
                lp_audit[["best_share_min", "worst_share_min"]].to_numpy().min()
            ),
            "max_contribution_share": float(
                lp_audit[["best_share_max", "worst_share_max"]].to_numpy().max()
            ),
            "lexicographic_main_order": INDICATORS,
            "reverse_lex_max_abs_PC_difference": float(main["abs_main_reverse_diff"].max()),
            "reverse_lex_mean_abs_PC_difference": float(main["abs_main_reverse_diff"].mean()),
            **reverse_diff_counts,
        },
        "pc_checks": {
            "all_positive": bool((dynamic_long["BoD_AM"] > 0).all()),
            "all_finite": bool(np.isfinite(dynamic_long["BoD_AM"]).all()),
            "main_mean": float(stata["LCT_BoD_AM_explore"].mean()),
            "main_share_gt1": float(stata["LCT_BoD_AM_explore"].gt(1).mean()),
        },
        "mechanical_overlap_exclusions": [
            "GF及其GreenCredit/GreenBond/GreenInvest/Agrins构成",
            "GFP及政府报告政策词频",
            "GTI及绿色专利/R&D",
            "ADV及产业结构",
            "GTE/LCEE/EEP效率指标",
            "PCR及污染-碳协同指标",
            "完整八项回归控制变量（包括Waste_rate/Solid_rate/Sewage_rate）",
        ],
        "limitations": [
            "实际碳生产率和倒数人均CO2共享CO2分母，碳维度被重复表达。",
            "绿化覆盖率存在大量大于10个百分点的相邻期跳变；仅做pooled winsor，未按结果删除。",
            "状态样本因绿化完整性收缩为207城，且无2023绿化数据。",
            "三指标不能复刻Gao等五维十二指标体系，只能作为结果导向探索性版本。",
            "权重可能非唯一；主结果使用预先固定的lexicographic tie-break，并报告反向顺序敏感度。",
        ],
    }

    if quality["lp_checks"]["max_inequality_violation"] > 1e-7:
        raise ValueError("LP约束残差超过1e-7")
    if quality["lp_checks"]["max_abs_primary_final_score_change"] > 1e-5:
        raise ValueError("tie-break改变主目标超过1e-5")
    if not quality["pc_checks"]["all_positive"] or not quality["pc_checks"]["all_finite"]:
        raise ValueError("相邻Malmquist验收失败")
    if len(stata) != 2070 or stata["Cityname"].nunique() != 207:
        raise ValueError("Stata合并文件不再是207城×10期")

    bands = pd.DataFrame(
        [
            {
                "spec": b.name,
                "lower": b.lower,
                "upper": b.upper,
                "n_times_lower": N_IND * b.lower,
                "n_times_upper": N_IND * b.upper,
                "role": b.role,
            }
            for b in BANDS
        ]
    )
    annual = (
        dynamic_long.groupby(["spec", "Year"])["BoD_AM"]
        .agg(N="size", mean="mean", sd="std", median="median", min="min", max="max")
        .reset_index()
    )
    sample_audit = pd.DataFrame(
        [
            {"item": "Cleaned 2012-2022 keys", "value": len(clean)},
            {"item": "Complete raw indicator rows", "value": int(complete.sum())},
            {"item": "Cities with complete 11-year state indicators", "value": len(balanced_cities)},
            {"item": "Balanced state rows", "value": len(data)},
            {"item": "Adjacent main rows", "value": len(stata)},
            {"item": "Greening >100 in all matched data", "value": len(all_green_outliers)},
            {"item": "Abs adjacent greening jump >10pp in balanced sample", "value": len(green_jumps)},
        ]
    )

    data.to_csv(OUT / "探索性BoD状态指标_207城_2012_2022.csv", index=False, encoding="utf-8-sig")
    states.to_csv(OUT / "探索性BoD状态得分与权重_long.csv", index=False, encoding="utf-8-sig")
    dynamic_long.to_csv(OUT / "探索性BoD相邻Malmquist_全部口径_long.csv", index=False, encoding="utf-8-sig")
    stata.to_csv(OUT / "探索性BoD相邻Malmquist_Stata合并.csv", index=False, encoding="utf-8-sig")
    transform.to_csv(OUT / "指标变换与Winsor参数.csv", index=False, encoding="utf-8-sig")
    bands.to_csv(OUT / "贡献界限说明.csv", index=False, encoding="utf-8-sig")
    lp_audit.to_csv(OUT / "LP逐城市质量审计.csv", index=False, encoding="utf-8-sig")
    green_jumps.to_csv(OUT / "绿化覆盖率跨期跳变审计.csv", index=False, encoding="utf-8-sig")
    all_green_outliers.to_csv(OUT / "绿化覆盖率大于100原始记录.csv", index=False, encoding="utf-8-sig")
    annual.to_csv(OUT / "探索性BoD相邻Malmquist年度汇总.csv", index=False, encoding="utf-8-sig")
    sample_audit.to_csv(OUT / "样本与构念审计.csv", index=False, encoding="utf-8-sig")
    (OUT / "探索性BoD测度质量报告.json").write_text(
        json.dumps(quality, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    log_lines = [
        "探索性BoD相邻Malmquist测算完成",
        f"状态样本: {len(data)} = 207城 × 11年（2012-2022）",
        f"相邻变化: {len(stata)} = 207城 × 10期（基期2012-2021）",
        f"主PC均值: {quality['pc_checks']['main_mean']:.10f}",
        f"主PC>1比例: {quality['pc_checks']['main_share_gt1']:.10f}",
        f"LP最大不等式残差: {quality['lp_checks']['max_inequality_violation']:.3e}",
        f"tie-break最大目标变化: {quality['lp_checks']['max_abs_primary_final_score_change']:.3e}",
        f"正反lexicographic PC最大差: {quality['lp_checks']['reverse_lex_max_abs_PC_difference']:.3e}",
        f"正反lex差>1e-4/1e-3/1e-2: {reverse_diff_counts['abs_diff_gt_1e-4_N']}/"
        f"{reverse_diff_counts['abs_diff_gt_1e-3_N']}/{reverse_diff_counts['abs_diff_gt_1e-2_N']}",
        f"平衡样本绿化跨期跳变>10个百分点: {len(green_jumps)}",
        "结论边界: 本指标为探索性广义低碳状态变化，不是主LCT，未使用GF/GFP或回归显著性调参。",
    ]
    (OUT / "探索性BoD测算运行日志.txt").write_text("\n".join(log_lines) + "\n", encoding="utf-8")
    print("\n".join(log_lines))


if __name__ == "__main__":
    main()
