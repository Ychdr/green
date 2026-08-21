#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""依据公开公式构造含 CO2 非期望产出的超效率 EBM-GML 动态指标。

本脚本的约束边界
==================
1. 生产系统固定为投入 K/L/E、期望产出实际 GDP、非期望产出 CO2。
2. 主能源为 Figshare 城市终端能源消费的 top-down 估算值，
   严格 273 城、2012--2021 年；用户三能源严格 271 城只作敏感性。
3. 超效率的定义是在评价第 k 个城市-年观测时，全局技术参考集
   排除该观测（j != k）；非超效率对照保留该观测。规模报酬为 CRS。
4. 因只有一个 GDP 与一个 CO2，Tone--Tsutsui 原始 EPS 算法对单维
   块会令 epsilon_y=epsilon_b=0。本脚本并列报告三个不可按回归结果
   事后取舍的构念口径：
   A. ``strict_tone``：epsilon_x 和投入权重由三投入投影-亲和矩阵
      估计，epsilon_y=epsilon_b=0；CO2仍通过与期望产出共享的 phi
      及约束进入技术集，但碳松弛不进入目标函数。
   B. ``common_eps_extension``：将同一 epsilon_x 事前复制给 GDP 和 CO2
      松弛（单维权重均1），避免单一bad-output退化。这是依据严文
      公开式(7)的非退化扩展，不是对文章未披露 epsilon/omega 的严格复刻。
   C. ``carbon_slack_extension``：epsilon_x仍由三投入数据估计，
      epsilon_y=0，epsilon_b=1，使单一CO2松弛完整进入分母。
      这是构念驱动、事前固定的碳中心扩展，不是Tone原法或严文参数。
5. 事前固定同时计算三个共同 epsilon=0、0.5、1 的敏感性，不读取 GF/GFP
   或回归结果，不按符号或显著性选参。

分式 EBM 通过 Charnes--Cooper 变换转为 LP。全局效率分数是“含
CO2非期望产出约束的联合EBM前沿效率”；严文式(7)让GDP与CO2共用
phi，因而相邻 GML = E_G(t)/E_G(t-1)>1 只表示综合前沿效率改善，
不保证CO2绝对下降。超效率的静态分数>1仅表示该观测在排除自身后
仍位于参考前沿之外；不等于 GML>1 的动态改善含义。
另外，超效率每个观测的leave-one-out参考集略有不同，存在严格的
公共全局前沿可比性风险；因此非超效率regular GML与既有方向安全
GDP增加/CO2减少的DDF-GML均必须作对照。
"""

from __future__ import annotations

import argparse
import hashlib
import json
import logging
import math
import os
import sys
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Iterable

import numpy as np
import pandas as pd
import scipy
from scipy.optimize import linprog


BASE = Path(os.environ.get("LCT_DATA_ROOT", str(Path.cwd() / "data"))).resolve()
HQ = BASE / "LCT高质量GML重测" / "结果"
DEFAULT_FEC = HQ / "FEC_2012_2021" / "strict273" / "最终测度样本.csv"
DEFAULT_THREE = HQ / "3E_2012_2021" / "strict271" / "最终测度样本.csv"
DEFAULT_THREE_POST = (
    HQ / "3Epost_2017_2021" / "strict271" / "最终测度样本.csv"
)
DEFAULT_OUT = BASE / "LCT超效率EBM_GML重测" / "结果"
DEFAULT_DIRECTION_SAFE = HQ / "LCT_高质量GML_严格样本_汇总.csv"

KEY = ["Provname", "Cityname", "Year"]
CITY = ["Provname", "Cityname"]
INPUTS = ["FixedCapital", "Employed", "EnergyCons"]
GOOD = "GDP"
BAD = "CO2"
CORE = INPUTS + [GOOD, BAD]

YEAR_START = 2012
YEAR_END = 2021
YEARS = list(range(YEAR_START, YEAR_END + 1))
RESIDUAL_TOL = 1e-7
IDENTITY_TOL = 1e-10
SCORE_TOL = 1e-8


@dataclass(frozen=True)
class ParameterSpec:
    key: str
    epsilon_x: float
    epsilon_y: float
    epsilon_b: float
    input_weights: tuple[float, float, float]
    note: str


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="含CO2的CRS超效率EBM-GML（严格样本）"
    )
    parser.add_argument("--fec-panel", type=Path, default=DEFAULT_FEC)
    parser.add_argument("--three-energy-panel", type=Path, default=DEFAULT_THREE)
    parser.add_argument("--three-energy-post-panel", type=Path, default=DEFAULT_THREE_POST)
    parser.add_argument("--output-dir", type=Path, default=DEFAULT_OUT)
    parser.add_argument("--direction-safe-file", type=Path, default=DEFAULT_DIRECTION_SAFE)
    parser.add_argument(
        "--presets",
        default="FEC,3E,3EPOST",
        help="逗号分隔：FEC,3E,3EPOST；默认三者均运行",
    )
    parser.add_argument(
        "--specs",
        default=(
            "strict_tone,common_eps_extension,carbon_slack_extension,"
            "fixed0,fixed05,fixed1"
        ),
        help=(
            "逗号分隔：strict_tone,common_eps_extension,"
            "carbon_slack_extension,"
            "fixed0,fixed05,fixed1"
        ),
    )
    return parser.parse_args()


def setup_logger(output_dir: Path) -> logging.Logger:
    output_dir.mkdir(parents=True, exist_ok=True)
    logger = logging.getLogger("super_ebm_gml")
    logger.handlers.clear()
    logger.setLevel(logging.INFO)
    formatter = logging.Formatter("%(asctime)s | %(levelname)s | %(message)s")
    fh = logging.FileHandler(output_dir / "运行日志.txt", mode="w", encoding="utf-8")
    fh.setFormatter(formatter)
    sh = logging.StreamHandler(sys.stdout)
    sh.setFormatter(formatter)
    logger.addHandler(fh)
    logger.addHandler(sh)
    return logger


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def require_columns(frame: pd.DataFrame, columns: Iterable[str], label: str) -> None:
    missing = [column for column in columns if column not in frame.columns]
    if missing:
        raise ValueError(f"{label}缺少字段：{missing}")


def load_panel(
    path: Path,
    expected_cities: int,
    label: str,
    expected_years: list[int] | None = None,
) -> pd.DataFrame:
    years = YEARS if expected_years is None else expected_years
    if not path.exists():
        raise FileNotFoundError(path)
    frame = pd.read_csv(path, encoding="utf-8-sig")
    require_columns(frame, KEY + CORE, label)
    frame = frame[KEY + CORE].copy()
    for column in CITY:
        if frame[column].isna().any():
            raise ValueError(f"{label} {column}存在缺失")
        frame[column] = frame[column].astype(str).str.strip()
        if frame[column].eq("").any():
            raise ValueError(f"{label} {column}存在空值")
    frame["Year"] = pd.to_numeric(frame["Year"], errors="coerce")
    if frame["Year"].isna().any() or not np.allclose(frame["Year"], np.round(frame["Year"])):
        raise ValueError(f"{label} Year非整数")
    frame["Year"] = frame["Year"].astype(int)
    for column in CORE:
        frame[column] = pd.to_numeric(frame[column], errors="coerce")
    if frame.duplicated(KEY).any():
        raise ValueError(f"{label}存在重复键")
    if frame[CORE].isna().any().any() or not np.isfinite(frame[CORE]).all().all():
        raise ValueError(f"{label}投入产出存在缺失或非有限值")
    if (frame[CORE] <= 0).any().any():
        raise ValueError(f"{label}投入产出存在非正值")
    frame = frame.sort_values(KEY).reset_index(drop=True)
    cities = frame[CITY].drop_duplicates().shape[0]
    if cities != expected_cities:
        raise ValueError(f"{label}城市数 {cities} != {expected_cities}")
    if sorted(frame["Year"].unique().tolist()) != years:
        raise ValueError(f"{label}年份不是 {min(years)}--{max(years)}")
    expected_rows = expected_cities * len(years)
    if len(frame) != expected_rows:
        raise ValueError(f"{label}行数 {len(frame)} != {expected_rows}")
    counts = frame.groupby(CITY, sort=False)["Year"].nunique()
    if not counts.eq(len(years)).all():
        raise ValueError(f"{label}不是严格平衡面板")
    return frame


def scale_values(panel: pd.DataFrame) -> tuple[np.ndarray, dict[str, float]]:
    scales = panel[CORE].mean()
    if scales.isna().any() or (scales <= 0).any():
        raise ValueError("缩放因子异常")
    values = panel[CORE].div(scales).to_numpy(dtype=float)
    return values, {key: float(value) for key, value in scales.items()}


def environmental_projection(
    values: np.ndarray, logger: logging.Logger, label: str
) -> tuple[np.ndarray, dict[str, Any]]:
    """用VRS环境加性/SBM投影得到投入前沿投影。

    该步骤仅用于Tone--Tsutsui亲和参数估计，不是最终CRS效率模型。
    """
    n = len(values)
    x = values[:, :3]
    y = values[:, 3]
    b = values[:, 4]
    nvar = n + 5
    base = np.zeros((6, nvar), dtype=float)
    base[:3, :n] = x.T
    base[:3, n : n + 3] = np.eye(3)
    base[3, :n] = y
    base[3, n + 3] = -1.0
    base[4, :n] = b
    base[4, n + 4] = 1.0
    base[5, :n] = 1.0

    projected = np.empty((n, 3), dtype=float)
    max_residual = 0.0
    min_projected = math.inf
    for index, obs in enumerate(values):
        objective = np.zeros(nvar, dtype=float)
        objective[n : n + 3] = -1.0 / (3.0 * obs[:3])
        objective[n + 3] = -0.5 / obs[3]
        objective[n + 4] = -0.5 / obs[4]
        rhs = np.r_[obs, 1.0]
        result = linprog(
            objective,
            A_eq=base,
            b_eq=rhs,
            bounds=(0.0, None),
            method="highs",
            options={"presolve": True},
        )
        if not result.success:
            raise RuntimeError(
                f"{label}投影LP非最优 index={index}, status={result.status}, "
                f"message={result.message}"
            )
        residual = float(np.abs(base @ result.x - rhs).max(initial=0.0))
        max_residual = max(max_residual, residual)
        proj = x[index] - result.x[n : n + 3]
        projected[index] = proj
        min_projected = min(min_projected, float(proj.min()))
        completed = index + 1
        if completed % 250 == 0 or completed == n:
            logger.info("%s 亲和参数投影 %d/%d", label, completed, n)

    if max_residual > RESIDUAL_TOL:
        raise ValueError(f"{label}投影LP最大残差 {max_residual:.3e}超限")
    if not np.isfinite(projected).all() or (projected <= 1e-12).any():
        raise ValueError(
            f"{label}投影输入出现非正/非有限值，min={min_projected:.3e}"
        )
    return projected, {
        "projection_lp_solutions": int(n),
        "projection_lp_nonoptimal": 0,
        "projection_max_equality_residual": max_residual,
        "projection_min_input": min_projected,
    }


def tone_affinity(projected_x: np.ndarray) -> tuple[float, np.ndarray, dict[str, Any]]:
    m = projected_x.shape[1]
    if m != 3:
        raise ValueError(f"预期3项投入，实际{m}")
    diversity = np.zeros((m, m), dtype=float)
    affinity = np.eye(m, dtype=float)
    for i in range(m):
        for j in range(i + 1, m):
            c = np.log(projected_x[:, i] / projected_x[:, j])
            span = float(c.max() - c.min())
            d = 0.0 if span <= 1e-4 else float(np.mean(np.abs(c - c.mean())) / span)
            s = max(0.0, 1.0 - 2.0 * d)
            diversity[i, j] = diversity[j, i] = d
            affinity[i, j] = affinity[j, i] = s

    eigenvalues, eigenvectors = np.linalg.eigh(affinity)
    position = int(np.argmax(eigenvalues))
    principal = float(eigenvalues[position])
    vector = np.abs(eigenvectors[:, position])
    if not np.isfinite(vector).all() or vector.sum() <= 0:
        raise ValueError("亲和矩阵主特征向量异常")
    weights = vector / vector.sum()
    epsilon = float((m - principal) / (m - 1))
    epsilon = min(1.0, max(0.0, epsilon))
    if not math.isclose(float(weights.sum()), 1.0, abs_tol=1e-12):
        raise ValueError("投入权重和不为1")
    return epsilon, weights, {
        "diversity_matrix": diversity.tolist(),
        "affinity_matrix": affinity.tolist(),
        "principal_eigenvalue": principal,
        "input_epsilon": epsilon,
        "input_weights": weights.tolist(),
    }


class EBMFractionalLPSolver:
    """严文式(7)的CRS分式EBM，用Charnes--Cooper后的LP求解。"""

    def __init__(
        self,
        values: np.ndarray,
        epsilon_x: float,
        epsilon_y: float,
        epsilon_b: float,
        weights: np.ndarray,
    ):
        self.values = np.asarray(values, dtype=float)
        self.epsilon_x = float(epsilon_x)
        self.epsilon_y = float(epsilon_y)
        self.epsilon_b = float(epsilon_b)
        self.weights = np.asarray(weights, dtype=float)
        self.n = len(self.values)
        if any(
            not 0.0 <= value <= 1.0
            for value in (self.epsilon_x, self.epsilon_y, self.epsilon_b)
        ):
            raise ValueError("epsilon_x/y/b必须在[0,1]")
        if self.weights.shape != (3,) or (self.weights < 0).any():
            raise ValueError("投入权重异常")

    def solve(self, index: int, super_efficiency: bool) -> tuple[float, dict[str, float]]:
        obs = self.values[index]
        if super_efficiency:
            reference = np.concatenate((self.values[:index], self.values[index + 1 :]))
        else:
            reference = self.values
        nref = len(reference)
        # 变量：Lambda(nref), Theta, Phi, Sx(3), Sy, Sb。
        theta = nref
        phi = nref + 1
        sx0 = nref + 2
        sy = nref + 5
        sb = nref + 6
        nvar = nref + 7

        objective = np.zeros(nvar, dtype=float)
        objective[theta] = 1.0
        objective[sx0 : sx0 + 3] = -self.epsilon_x * self.weights / obs[:3]

        matrix = np.zeros((6, nvar), dtype=float)
        matrix[:3, :nref] = reference[:, :3].T
        matrix[:3, theta] = -obs[:3]
        matrix[:3, sx0 : sx0 + 3] = np.eye(3)
        matrix[3, :nref] = reference[:, 3]
        matrix[3, phi] = -obs[3]
        matrix[3, sy] = -1.0
        matrix[4, :nref] = reference[:, 4]
        matrix[4, phi] = -obs[4]
        matrix[4, sb] = 1.0
        # 分母归一：Phi + epsilon_y*Sy/y + epsilon_b*Sb/b = 1。
        matrix[5, phi] = 1.0
        matrix[5, sy] = self.epsilon_y / obs[3]
        matrix[5, sb] = self.epsilon_b / obs[4]
        rhs = np.r_[np.zeros(5), 1.0]

        result = linprog(
            objective,
            A_eq=matrix,
            b_eq=rhs,
            bounds=(0.0, None),
            method="highs",
            options={"presolve": True},
        )
        if not result.success:
            kind = "super" if super_efficiency else "regular"
            raise RuntimeError(
                f"EBM {kind} LP非最优 index={index}, "
                f"epsilon_x/y/b=({self.epsilon_x:.12g},{self.epsilon_y:.12g},"
                f"{self.epsilon_b:.12g}), "
                f"status={result.status}, message={result.message}"
            )
        score = float(result.fun)
        residual = float(np.abs(matrix @ result.x - rhs).max(initial=0.0))
        denominator = float(
            result.x[phi]
            + self.epsilon_y * result.x[sy] / obs[3]
            + self.epsilon_b * result.x[sb] / obs[4]
        )
        objective_direct = float(
            result.x[theta]
            - self.epsilon_x
            * np.sum(self.weights * result.x[sx0 : sx0 + 3] / obs[:3])
        )
        return score, {
            "max_equality_residual": residual,
            "denominator_normalization_error": abs(denominator - 1.0),
            "objective_identity_error": abs(score - objective_direct),
        }


def solve_scores(
    values: np.ndarray,
    parameter: ParameterSpec,
    logger: logging.Logger,
    label: str,
) -> tuple[np.ndarray, np.ndarray, list[dict[str, Any]], dict[str, Any]]:
    solver = EBMFractionalLPSolver(
        values,
        parameter.epsilon_x,
        parameter.epsilon_y,
        parameter.epsilon_b,
        np.asarray(parameter.input_weights),
    )
    regular = np.empty(len(values), dtype=float)
    super_score = np.full(len(values), np.nan, dtype=float)
    failures: list[dict[str, Any]] = []
    max_residual = 0.0
    max_norm = 0.0
    max_objective = 0.0
    for index in range(len(values)):
        # regular是全样本动态指标的必须求解，任一失败立即中止。
        score, audit = solver.solve(index, False)
        regular[index] = score
        max_residual = max(max_residual, audit["max_equality_residual"])
        max_norm = max(max_norm, audit["denominator_normalization_error"])
        max_objective = max(max_objective, audit["objective_identity_error"])

        # 公开式的j!=k超效率可能结构性不可行；逐键记录，不静默删除。
        try:
            score, audit = solver.solve(index, True)
            super_score[index] = score
            max_residual = max(max_residual, audit["max_equality_residual"])
            max_norm = max(max_norm, audit["denominator_normalization_error"])
            max_objective = max(max_objective, audit["objective_identity_error"])
        except RuntimeError as exc:
            failures.append(
                {
                    "row_index": index,
                    "preset": label,
                    "parameter_key": parameter.key,
                    "reason": str(exc),
                }
            )
        completed = index + 1
        if completed % 100 == 0 or completed == len(values):
            logger.info(
                "%s %s regular+super LP %d/%d",
                label,
                parameter.key,
                completed,
                len(values),
            )

    if max(max_residual, max_norm, max_objective) > RESIDUAL_TOL:
        raise ValueError(
            f"{label}/{parameter.key} LP残差超限：eq={max_residual:.3e}, "
            f"norm={max_norm:.3e}, obj={max_objective:.3e}"
        )
    if not np.isfinite(regular).all() or (regular <= 0).any():
        raise ValueError(
            f"{label}/{parameter.key}/regular分数非正或非有限："
            f"min={np.nanmin(regular):.6g}, max={np.nanmax(regular):.6g}"
        )
    feasible_super = np.isfinite(super_score)
    if feasible_super.any() and (super_score[feasible_super] <= 0).any():
        raise ValueError(f"{label}/{parameter.key}/super可行分数中出现非正值")
    if (regular > 1.0 + SCORE_TOL).any():
        raise ValueError(
            f"{label}/{parameter.key}非超效率分数超过1：max={regular.max():.12g}"
        )
    dominance_violation = regular[feasible_super] - super_score[feasible_super]
    max_dominance_violation = (
        float(dominance_violation.max()) if feasible_super.any() else math.nan
    )
    if max_dominance_violation > SCORE_TOL:
        raise ValueError(
            f"{label}/{parameter.key}超效率分数低于非超效率："
            f"max violation={max_dominance_violation:.3e}"
        )
    return regular, super_score, failures, {
        "parameter_key": parameter.key,
        "epsilon_x": parameter.epsilon_x,
        "epsilon_y": parameter.epsilon_y,
        "epsilon_b": parameter.epsilon_b,
        "input_weights": list(parameter.input_weights),
        "regular_lp_solutions": int(len(values)),
        "regular_lp_nonoptimal": 0,
        "super_lp_attempts": int(len(values)),
        "super_lp_optimal": int(feasible_super.sum()),
        "super_lp_infeasible": int((~feasible_super).sum()),
        "super_infeasible_share": float((~feasible_super).mean()),
        "max_equality_residual": max_residual,
        "max_denominator_normalization_error": max_norm,
        "max_objective_identity_error": max_objective,
        "max_regular_minus_super": max_dominance_violation,
        "regular_min": float(regular.min()),
        "regular_mean": float(regular.mean()),
        "regular_max": float(regular.max()),
        "super_min": float(np.nanmin(super_score)) if feasible_super.any() else math.nan,
        "super_mean": float(np.nanmean(super_score)) if feasible_super.any() else math.nan,
        "super_max": float(np.nanmax(super_score)) if feasible_super.any() else math.nan,
        "regular_share_near_1": float(np.isclose(regular, 1.0, atol=1e-8).mean()),
        "super_share_gt_1_among_feasible": (
            float((super_score[feasible_super] > 1.0 + 1e-8).mean())
            if feasible_super.any()
            else math.nan
        ),
    }


def add_dynamic(
    panel: pd.DataFrame, score_column: str, prefix: str
) -> tuple[pd.DataFrame, dict[str, Any]]:
    result = panel.copy()
    grouped = result.groupby(CITY, sort=False)[score_column]
    previous = grouped.shift(1)
    result[prefix] = result[score_column] / previous
    result[f"{prefix}_f1"] = grouped.shift(-1) / result[score_column]
    first = grouped.transform("first")
    result[f"TLCE_{prefix}"] = result[score_column] / first
    for horizon in (1, 3, 5):
        future = grouped.shift(-horizon)
        result[f"{prefix}_ann{horizon}"] = (future / result[score_column]) ** (1.0 / horizon)
        result[f"{prefix}_logpct{horizon}"] = (
            100.0 / horizon * np.log(future / result[score_column])
        )

    year_start = int(result["Year"].min())
    year_end = int(result["Year"].max())
    first_year = result["Year"].eq(year_start)
    last_year = result["Year"].eq(year_end)
    if result.loc[first_year, prefix].notna().any():
        raise ValueError(f"{prefix}首年端点指数应缺失")
    if result.loc[last_year, f"{prefix}_f1"].notna().any():
        raise ValueError(f"{prefix}_f1末年应缺失")
    if not np.allclose(result.loc[first_year, f"TLCE_{prefix}"], 1.0, atol=1e-12):
        raise ValueError(f"TLCE_{prefix}基期不为1")

    endpoint_identity = result[score_column] / previous
    actual = result[prefix].notna()
    endpoint_error = float(
        (result.loc[actual, prefix] - endpoint_identity.loc[actual]).abs().max()
    )
    forward_identity = result.groupby(CITY, sort=False)[prefix].shift(-1)
    forward_error = float(
        (
            result[f"{prefix}_f1"].fillna(0.0)
            - forward_identity.fillna(0.0)
        )
        .abs()
        .max()
    )
    ann1_error = float(
        (
            result[f"{prefix}_ann1"].fillna(0.0)
            - result[f"{prefix}_f1"].fillna(0.0)
        )
        .abs()
        .max()
    )
    cumulative_direct = result[score_column] / first
    cumulative_error = float(
        (result[f"TLCE_{prefix}"] - cumulative_direct).abs().max()
    )
    if max(endpoint_error, forward_error, ann1_error, cumulative_error) > IDENTITY_TOL:
        raise ValueError(
            f"{prefix}动态恒等式超限：endpoint={endpoint_error:.3e}, "
            f"forward={forward_error:.3e}, ann1={ann1_error:.3e}, "
            f"cum={cumulative_error:.3e}"
        )
    links = result.loc[actual, prefix]
    if not np.isfinite(links).all() or (links <= 0).any():
        raise ValueError(f"{prefix}动态指数非正或非有限")
    return result, {
        "prefix": prefix,
        "actual_links": int(actual.sum()),
        "max_endpoint_ratio_error": endpoint_error,
        "max_forward_alignment_error": forward_error,
        "max_ann1_forward_error": ann1_error,
        "max_cumulative_identity_error": cumulative_error,
        "lct_mean": float(links.mean()),
        "lct_geomean": float(math.exp(np.log(links).mean())),
        "lct_median": float(links.median()),
        "lct_sd": float(links.std()),
        "lct_min": float(links.min()),
        "lct_max": float(links.max()),
        "share_gt_1": float((links > 1.0).mean()),
    }


def add_incomplete_super_dynamic(
    panel: pd.DataFrame, score_column: str, prefix: str
) -> tuple[pd.DataFrame, dict[str, Any]]:
    """仅为可行超效率观测构造可观测的相邻比，不冒充完整面板。"""
    result = panel.copy()
    grouped = result.groupby(CITY, sort=False)[score_column]
    previous = grouped.shift(1)
    future = grouped.shift(-1)
    result[prefix] = result[score_column] / previous
    result[f"{prefix}_f1"] = future / result[score_column]
    for horizon in (1, 3, 5):
        future_h = grouped.shift(-horizon)
        result[f"{prefix}_ann{horizon}"] = (
            future_h / result[score_column]
        ) ** (1.0 / horizon)
        result[f"{prefix}_logpct{horizon}"] = (
            100.0 / horizon * np.log(future_h / result[score_column])
        )
    feasible_scores = int(result[score_column].notna().sum())
    feasible_links = int(result[prefix].notna().sum())
    values = result[prefix].dropna()
    return result, {
        "prefix": prefix,
        "status": "INCOMPLETE_SUPER_DIAGNOSTIC_NOT_HEADLINE",
        "feasible_static_scores": feasible_scores,
        "missing_static_scores": int(len(result) - feasible_scores),
        "feasible_adjacent_links": feasible_links,
        "expected_complete_links": int(
            result[CITY].drop_duplicates().shape[0]
            * (result["Year"].nunique() - 1)
        ),
        "lct_mean_feasible_links": float(values.mean()) if len(values) else math.nan,
        "lct_min_feasible_links": float(values.min()) if len(values) else math.nan,
        "lct_max_feasible_links": float(values.max()) if len(values) else math.nan,
    }


def build_specs(
    epsilon: float, weights: np.ndarray, requested: list[str]
) -> list[ParameterSpec]:
    mapping = {
        "strict_tone": ParameterSpec(
            "strict_tone",
            float(epsilon),
            0.0,
            0.0,
            tuple(float(v) for v in weights),
            (
                "Tone-Tsutsui严格参数规则：三投入epsilon_x与权重由"
                "投影-亲和矩阵估计；单一GDP/CO2使epsilon_y=epsilon_b=0"
            ),
        ),
        "common_eps_extension": ParameterSpec(
            "common_eps_extension",
            float(epsilon),
            float(epsilon),
            float(epsilon),
            tuple(float(v) for v in weights),
            (
                "严文公开式的单一bad-output非退化扩展：将三投入"
                "估计的epsilon_x事前复制为epsilon_y与epsilon_b"
            ),
        ),
        "carbon_slack_extension": ParameterSpec(
            "carbon_slack_extension",
            float(epsilon),
            0.0,
            1.0,
            tuple(float(v) for v in weights),
            (
                "碳中心非退化扩展：epsilon_x由三投入估计，"
                "单GDP取epsilon_y=0，单CO2取epsilon_b=1"
            ),
        ),
        "fixed0": ParameterSpec(
            "fixed0",
            0.0,
            0.0,
            0.0,
            tuple(float(v) for v in weights),
            "预设共同epsilon_x=epsilon_y=epsilon_b=0：径向端点",
        ),
        "fixed05": ParameterSpec(
            "fixed05",
            0.5,
            0.5,
            0.5,
            tuple(float(v) for v in weights),
            "预设共同epsilon_x=epsilon_y=epsilon_b=0.5：中点敏感性",
        ),
        "fixed1": ParameterSpec(
            "fixed1",
            1.0,
            1.0,
            1.0,
            tuple(float(v) for v in weights),
            "预设共同epsilon_x=epsilon_y=epsilon_b=1：非径向端点",
        ),
    }
    unknown = [key for key in requested if key not in mapping]
    if unknown:
        raise ValueError(f"未知specs={unknown}")
    if len(set(requested)) != len(requested):
        raise ValueError("specs存在重复")
    return [mapping[key] for key in requested]


def prefix_for(preset: str, spec: str, super_efficiency: bool) -> str:
    energy = {"FEC": "FEC", "3E": "3E", "3EPOST": "3EPOST"}[preset]
    kind = "SUPER" if super_efficiency else "REGULAR"
    return f"LCT_EBM_GML_{energy}_CRS_{kind}_{spec.upper()}"


def run_preset(
    preset: str,
    panel: pd.DataFrame,
    common_epsilon: float,
    common_weights: np.ndarray,
    requested_specs: list[str],
    logger: logging.Logger,
) -> tuple[pd.DataFrame, pd.DataFrame, dict[str, Any]]:
    values, scales = scale_values(panel)
    parameters = build_specs(common_epsilon, common_weights, requested_specs)
    result = panel.copy()
    score_quality: list[dict[str, Any]] = []
    dynamic_quality: list[dict[str, Any]] = []
    all_failures: list[dict[str, Any]] = []
    for parameter in parameters:
        logger.info(
            "开始 %s/%s: epsilon_x/y/b=(%.12g,%.12g,%.12g), weights=%s",
            preset,
            parameter.key,
            parameter.epsilon_x,
            parameter.epsilon_y,
            parameter.epsilon_b,
            parameter.input_weights,
        )
        regular, super_score, failures, audit = solve_scores(
            values, parameter, logger, preset
        )
        for failure in failures:
            row = panel.loc[int(failure["row_index"]), KEY].to_dict()
            failure.update(row)
        all_failures.extend(failures)
        score_quality.append(audit)
        for is_super, scores in [(False, regular), (True, super_score)]:
            kind = "super" if is_super else "regular"
            score_column = f"EBM_G_{preset}_{kind}_{parameter.key}"
            result[score_column] = scores
            if is_super:
                result[f"{score_column}_lp_feasible"] = np.isfinite(scores).astype(int)
            prefix = prefix_for(preset, parameter.key, is_super)
            if is_super and np.isnan(scores).any():
                result, dyn_audit = add_incomplete_super_dynamic(
                    result, score_column, prefix
                )
            else:
                result, dyn_audit = add_dynamic(result, score_column, prefix)
            dynamic_quality.append(dyn_audit)

    quality = {
        "preset": preset,
        "rows": int(len(panel)),
        "cities": int(panel[CITY].drop_duplicates().shape[0]),
        "years": sorted(panel["Year"].unique().tolist()),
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
    failures_frame = pd.DataFrame(all_failures)
    return result, failures_frame, quality


def annual_summary(frames: dict[str, pd.DataFrame]) -> pd.DataFrame:
    rows: list[dict[str, Any]] = []
    for preset, frame in frames.items():
        prefixes = [
            column
            for column in frame.columns
            if column.startswith("LCT_EBM_GML_")
            and not any(
                column.endswith(suffix)
                for suffix in ("_f1", "_ann1", "_ann3", "_ann5", "_logpct1", "_logpct3", "_logpct5")
            )
        ]
        for variable in prefixes:
            for year, block in frame.groupby("Year", sort=True):
                values = block[variable].dropna()
                if values.empty:
                    continue
                rows.append(
                    {
                        "preset": preset,
                        "variable": variable,
                        "Year": int(year),
                        "N": int(len(values)),
                        "mean": float(values.mean()),
                        "geomean": float(math.exp(np.log(values).mean())),
                        "median": float(values.median()),
                        "sd": float(values.std()),
                        "min": float(values.min()),
                        "p25": float(values.quantile(0.25)),
                        "p75": float(values.quantile(0.75)),
                        "max": float(values.max()),
                        "share_gt_1": float((values > 1.0).mean()),
                    }
                )
    return pd.DataFrame(rows)


def anomaly_report(frames: dict[str, pd.DataFrame]) -> pd.DataFrame:
    rows: list[pd.DataFrame] = []
    for preset, frame in frames.items():
        for variable in CORE:
            prev = frame.groupby(CITY, sort=False)[variable].shift(1)
            change = frame[variable] / prev - 1.0
            flag = prev.notna() & change.abs().ge(0.50)
            if flag.any():
                block = frame.loc[flag, KEY].copy()
                block["preset"] = preset
                block["flag_type"] = "source_yoy_abs_ge_50pct"
                block["variable"] = variable
                block["value"] = frame.loc[flag, variable].to_numpy()
                block["comparison"] = change.loc[flag].to_numpy()
                rows.append(block)
        for variable in [
            column
            for column in frame.columns
            if column.startswith("LCT_EBM_GML_")
            and not any(
                column.endswith(suffix)
                for suffix in ("_f1", "_ann1", "_ann3", "_ann5", "_logpct1", "_logpct3", "_logpct5")
            )
        ]:
            flag = frame[variable].notna() & (
                frame[variable].lt(0.80) | frame[variable].gt(1.25)
            )
            if flag.any():
                block = frame.loc[flag, KEY].copy()
                block["preset"] = preset
                block["flag_type"] = "LCT_outside_0.80_1.25"
                block["variable"] = variable
                block["value"] = frame.loc[flag, variable].to_numpy()
                block["comparison"] = frame.loc[flag, variable].to_numpy() - 1.0
                rows.append(block)
    columns = KEY + ["preset", "flag_type", "variable", "value", "comparison"]
    if not rows:
        return pd.DataFrame(columns=columns)
    return pd.concat(rows, ignore_index=True)[columns]


def variable_dictionary(frames: dict[str, pd.DataFrame]) -> pd.DataFrame:
    rows: list[dict[str, Any]] = []
    for preset, frame in frames.items():
        for column in frame.columns:
            if column.startswith("EBM_G_") and column.endswith("_lp_feasible"):
                rows.append(
                    {
                        "variable": column,
                        "preset": preset,
                        "type": "super_LP_feasibility_indicator",
                        "time_definition": "当年公开式j!=k超效率LP是否可行",
                        "interpretation": "1=最优可行；0=不可行，非效率分数",
                    }
                )
            elif column.startswith("EBM_G_"):
                rows.append(
                    {
                        "variable": column,
                        "preset": preset,
                        "type": "global_static_efficiency_score",
                        "time_definition": "当年全局EBM效率分数；SUPER为j!=k，REGULAR为j含k",
                        "interpretation": "越高越好；SUPER>1仅表示排除自身后超前沿",
                    }
                )
            elif column.startswith("LCT_EBM_GML_"):
                timing = "Year=t表示t-1到t；首年缺失"
                if column.endswith("_f1"):
                    timing = "Year=t表示t到t+1；末年缺失"
                elif "_ann" in column:
                    timing = "Year=t表示t到t+h的年化乘数"
                elif "_logpct" in column:
                    timing = "Year=t表示t到t+h的100/h年化对数变化"
                if "_logpct" in column:
                    interpretation = ">0表示年化对数改善；<0表示退步"
                elif "_ann" in column:
                    interpretation = ">1表示年化效率改善；<1表示退步"
                else:
                    interpretation = ">1表示相邻效率改善；<1表示退步"
                rows.append(
                    {
                        "variable": column,
                        "preset": preset,
                        "type": "dynamic_EBM_GML",
                        "time_definition": timing,
                        "interpretation": interpretation,
                    }
                )
            elif column.startswith("TLCE_LCT_EBM_GML_"):
                rows.append(
                    {
                        "variable": column,
                        "preset": preset,
                        "type": "cumulative_TLCE",
                        "time_definition": (
                            "FEC/3E为2012=1；3EPOST为2017=1；相邻GML逐年连乘"
                        ),
                        "interpretation": "仅作累计水平对照，不替代当期转型速度",
                    }
                )
    return pd.DataFrame(rows).drop_duplicates("variable").sort_values("variable")


def stata_short_name(column: str) -> str | None:
    """将测度字段转为不超过32字符的Stata唯一短名。"""
    preset_code = {"FEC": "fec", "3E": "e3", "3EPOST": "e3p"}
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
    for long_suffix, short_suffix in suffixes.items():
        if core.endswith(long_suffix):
            core = core[: -len(long_suffix)]
            suffix = short_suffix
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
            key for key in sorted(preset_code, key=len, reverse=True)
            if remainder.startswith(f"{key}_")
        )
        remainder = remainder[len(preset) + 1 :]
        kind = next(key for key in ("regular", "super") if remainder.startswith(f"{key}_"))
        spec = remainder[len(kind) + 1 :]
        return (
            f"eg_{preset_code[preset]}_{kind_code[kind]}_{spec_code[spec]}"
            f"{'_ok' if feasible else ''}"
        )
    return None


def build_stata_short_table(
    frames: dict[str, pd.DataFrame],
) -> tuple[pd.DataFrame, pd.DataFrame]:
    """输出明示映射的Stata安全短名表，避免导入时截断冲突。"""
    merged: pd.DataFrame | None = None
    mappings: list[dict[str, Any]] = []
    used: set[str] = set(KEY)
    for preset, frame in frames.items():
        rename: dict[str, str] = {}
        for column in frame.columns:
            short = stata_short_name(column)
            if short is None:
                continue
            if len(short) > 32:
                raise ValueError(f"Stata短名超过32字符：{short}")
            if short in used:
                raise ValueError(f"Stata短名冲突：{short}")
            used.add(short)
            rename[column] = short
            mappings.append(
                {"preset": preset, "stata_name": short, "full_name": column}
            )
        block = frame[KEY + list(rename)].rename(columns=rename)
        merged = block if merged is None else merged.merge(
            block, on=KEY, how="outer", validate="one_to_one"
        )
    if merged is None:
        raise ValueError("无Stata短名输出")
    mapping_frame = pd.DataFrame(mappings).sort_values(["preset", "stata_name"])
    if mapping_frame["stata_name"].duplicated().any():
        raise ValueError("Stata映射表存在重复短名")
    return merged.sort_values(KEY), mapping_frame


def direction_safe_comparison(
    frames: dict[str, pd.DataFrame], source_path: Path
) -> pd.DataFrame:
    """与既有GDP增加/CO2减少方向明确的DDF-GML比较。"""
    if not source_path.exists():
        raise FileNotFoundError(source_path)
    source = pd.read_csv(source_path, encoding="utf-8-sig")
    if source.duplicated(KEY).any():
        raise ValueError("方向安全GML对照表存在重复键")
    mapping = {
        "FEC": "GML_FEC_CRS",
        "3E": "GML_3E_CRS",
        "3EPOST": "GML_3Epost_CRS",
    }
    rows: list[dict[str, Any]] = []
    for preset, frame in frames.items():
        reference = mapping[preset]
        require_columns(source, KEY + [reference], "方向安全GML对照表")
        merged = frame.merge(
            source[KEY + [reference]], on=KEY, how="left", validate="one_to_one"
        )
        co2_prev = merged.groupby(CITY, sort=False)[BAD].shift(1)
        co2_decline = merged[BAD] < co2_prev
        variables = [
            column
            for column in merged.columns
            if column.startswith("LCT_EBM_GML_")
            and not any(
                column.endswith(suffix)
                for suffix in (
                    "_f1",
                    "_ann1",
                    "_ann3",
                    "_ann5",
                    "_logpct1",
                    "_logpct3",
                    "_logpct5",
                )
            )
        ]
        for variable in variables:
            paired = merged[[variable, reference]].dropna()
            improving = merged[variable].notna() & merged[variable].gt(1.0)
            rows.append(
                {
                    "preset": preset,
                    "ebm_variable": variable,
                    "direction_safe_variable": reference,
                    "paired_N": int(len(paired)),
                    "pearson": float(paired[variable].corr(paired[reference])),
                    "spearman": float(
                        paired[variable].corr(paired[reference], method="spearman")
                    ),
                    "direction_agreement_gt1": float(
                        ((paired[variable] > 1.0) == (paired[reference] > 1.0)).mean()
                    ),
                    "mean_abs_difference": float(
                        (paired[variable] - paired[reference]).abs().mean()
                    ),
                    "EBM_improving_N": int(improving.sum()),
                    "share_CO2_absolute_decline_when_EBM_gt1": (
                        float(co2_decline.loc[improving].mean())
                        if improving.any()
                        else math.nan
                    ),
                }
            )
    return pd.DataFrame(rows)


def flatten_quality(document: dict[str, Any]) -> pd.DataFrame:
    rows: list[dict[str, Any]] = []

    def visit(prefix: str, value: Any) -> None:
        if isinstance(value, dict):
            for key, child in value.items():
                visit(f"{prefix}.{key}" if prefix else str(key), child)
        elif isinstance(value, list):
            rows.append({"item": prefix, "value": json.dumps(value, ensure_ascii=False)})
        else:
            rows.append({"item": prefix, "value": value})

    visit("", document)
    return pd.DataFrame(rows)


def main() -> None:
    args = parse_args()
    logger = setup_logger(args.output_dir)
    requested_presets = [x.strip() for x in args.presets.split(",") if x.strip()]
    requested_specs = [x.strip() for x in args.specs.split(",") if x.strip()]
    if any(preset not in {"FEC", "3E", "3EPOST"} for preset in requested_presets):
        raise ValueError(f"未知presets={requested_presets}")
    logger.info("启动超效率EBM-GML；不读取GF/GFP或回归结果")

    fec = load_panel(args.fec_panel, 273, "FEC严格样本")
    fec_values, fec_scales = scale_values(fec)
    projected, projection_quality = environmental_projection(
        fec_values, logger, "FEC273"
    )
    common_epsilon, common_weights, affinity_quality = tone_affinity(projected)
    logger.info(
        "主口径参数已固定：common epsilon=%.12g, weights=%s",
        common_epsilon,
        common_weights.tolist(),
    )

    panels: dict[str, pd.DataFrame] = {"FEC": fec}
    source_paths: dict[str, Path] = {"FEC": args.fec_panel}
    if "3E" in requested_presets:
        panels["3E"] = load_panel(args.three_energy_panel, 271, "三能源严格样本")
        source_paths["3E"] = args.three_energy_panel
    if "3EPOST" in requested_presets:
        panels["3EPOST"] = load_panel(
            args.three_energy_post_panel,
            271,
            "三能源断点后严格样本",
            list(range(2017, 2022)),
        )
        source_paths["3EPOST"] = args.three_energy_post_panel

    frames: dict[str, pd.DataFrame] = {}
    preset_quality: dict[str, Any] = {}
    failure_frames: list[pd.DataFrame] = []
    for preset in requested_presets:
        frame, failures, quality = run_preset(
            preset,
            panels[preset],
            common_epsilon,
            common_weights,
            requested_specs
            if preset == "FEC"
            else [
                "strict_tone",
                "common_eps_extension",
                "carbon_slack_extension",
            ],
            logger,
        )
        frames[preset] = frame
        preset_quality[preset] = quality
        if not failures.empty:
            failure_frames.append(failures)
        filename = {
            "FEC": "LCT_超效率EBM_GML_FEC_严格273.csv",
            "3E": "LCT_超效率EBM_GML_三能源_严格271.csv",
            "3EPOST": "LCT_超效率EBM_GML_三能源_断点后_严格271.csv",
        }[preset]
        frame.to_csv(args.output_dir / filename, index=False, encoding="utf-8-sig")
        clear_filename = {
            "FEC": "LCT_Regular_EBM_GML及Super不完整诊断_FEC_严格273.csv",
            "3E": "LCT_Regular_EBM_GML及Super不完整诊断_三能源_严格271.csv",
            "3EPOST": "LCT_Regular_EBM_GML及Super不完整诊断_三能源_断点后_严格271.csv",
        }[preset]
        frame.to_csv(
            args.output_dir / clear_filename, index=False, encoding="utf-8-sig"
        )

    failure_columns = [
        "preset",
        "parameter_key",
        "Provname",
        "Cityname",
        "Year",
        "row_index",
        "reason",
    ]
    if failure_frames:
        all_failures = pd.concat(failure_frames, ignore_index=True)[failure_columns]
    else:
        all_failures = pd.DataFrame(columns=failure_columns)
    all_failures.to_csv(
        args.output_dir / "公开式超效率LP不可行观测.csv",
        index=False,
        encoding="utf-8-sig",
    )

    # Stata专用表只保留键、效率分数与动态指标，多能源外连接。
    stata: pd.DataFrame | None = None
    for preset, frame in frames.items():
        columns = KEY + [
            column
            for column in frame.columns
            if column.startswith(("EBM_G_", "LCT_EBM_GML_", "TLCE_LCT_EBM_GML_"))
        ]
        block = frame[columns]
        stata = block if stata is None else stata.merge(
            block, on=KEY, how="outer", validate="one_to_one"
        )
    if stata is None:
        raise ValueError("没有可写出的preset")
    stata.sort_values(KEY).to_csv(
        args.output_dir / "LCT_超效率EBM_GML_Stata合并.csv",
        index=False,
        encoding="utf-8-sig",
    )
    stata_short, stata_mapping = build_stata_short_table(frames)
    stata_short.to_csv(
        args.output_dir / "LCT_超效率EBM_GML_Stata短名.csv",
        index=False,
        encoding="utf-8-sig",
    )
    stata_mapping.to_csv(
        args.output_dir / "Stata短名映射.csv", index=False, encoding="utf-8-sig"
    )

    annual_summary(frames).to_csv(
        args.output_dir / "年度汇总.csv", index=False, encoding="utf-8-sig"
    )
    anomaly_report(frames).to_csv(
        args.output_dir / "异常值核查.csv", index=False, encoding="utf-8-sig"
    )
    variable_dictionary(frames).to_csv(
        args.output_dir / "变量说明.csv", index=False, encoding="utf-8-sig"
    )
    direction_comparison = direction_safe_comparison(
        frames, args.direction_safe_file
    )
    direction_comparison.to_csv(
        args.output_dir / "与方向安全DDF_GML对照.csv",
        index=False,
        encoding="utf-8-sig",
    )
    pd.DataFrame(
        [
            {
                "parameter": "common_epsilon",
                "value": common_epsilon,
                "source": "FEC273三投入Tone-Tsutsui投影-亲和矩阵",
            },
            *[
                {
                    "parameter": f"input_weight_{name}",
                    "value": float(value),
                    "source": "FEC273三投入Tone-Tsutsui投影-亲和矩阵",
                }
                for name, value in zip(INPUTS, common_weights)
            ],
            {
                "parameter": "good_output_weight",
                "value": 1.0,
                "source": "单一GDP维度固定权重",
            },
            {
                "parameter": "bad_output_weight",
                "value": 1.0,
                "source": "单一CO2维度固定权重",
            },
        ]
    ).to_csv(args.output_dir / "参数审计.csv", index=False, encoding="utf-8-sig")

    script_path = Path(__file__).resolve()
    quality_document = {
        "run": {
            "started_and_finished_utc": datetime.now(timezone.utc).isoformat(
                timespec="seconds"
            ),
            "python": sys.version,
            "numpy": np.__version__,
            "pandas": pd.__version__,
            "scipy": scipy.__version__,
            "script": str(script_path),
            "script_sha256": sha256(script_path),
            "requested_presets": requested_presets,
            "requested_specs": requested_specs,
        },
        "sources": {
            key: {"path": str(path), "sha256": sha256(path)}
            for key, path in source_paths.items()
        },
        "method": {
            "returns_to_scale": "CRS",
            "technology": "global pooled 2012-2021 observations",
            "super_efficiency": "leave evaluated city-year observation out: j != k",
            "undesirable_output": "CO2; explicit bad-output equality with slack in Yan-Jie equation (7)",
            "fractional_linearization": "Charnes-Cooper denominator normalization",
            "strict_tone_singletons": (
                "eps_x is data-derived; eps_y=eps_b=0 because GDP and CO2 are singleton "
                "blocks. CO2 remains in the shared-phi technology constraint, but its "
                "slack does not enter the objective."
            ),
            "common_eps_extension": (
                "The data-derived eps_x is also applied ex ante to singleton GDP and "
                "CO2 slacks. This is a disclosed non-degenerate extension, not a strict "
                "replication of undisclosed parameters in Yan and Jie."
            ),
            "carbon_slack_extension": (
                "The data-derived eps_x is retained, eps_y=0 and eps_b=1 so that the "
                "singleton CO2 slack fully enters the denominator. This is a "
                "construct-driven carbon-centered sensitivity specified before "
                "regression, not a Tone or Yan-Jie parameter."
            ),
            "direction_caveat": (
                "GDP and CO2 share phi in the public equation. EBM-GML>1 means joint "
                "frontier-efficiency improvement and does not imply absolute CO2 decline."
            ),
            "super_comparability_caveat": (
                "Leave-one-out super scores use slightly different reference sets across "
                "observations; regular GML is retained as a common-frontier comparison."
            ),
            "gml": "global EBM score_t / global EBM score_t-1",
            "cumulative": "2012=1 and successive adjacent GML product; comparison only",
        },
        "affinity_parameter_source": {
            "FEC_scales": fec_scales,
            **projection_quality,
            **affinity_quality,
        },
        "presets": preset_quality,
        "public_formula_super_infeasibility": {
            "rows": int(len(all_failures)),
            "by_preset_and_parameter": (
                all_failures.groupby(["preset", "parameter_key"])
                .size()
                .rename("infeasible_N")
                .reset_index()
                .to_dict("records")
                if len(all_failures)
                else []
            ),
            "interpretation": (
                "No city-year was silently deleted or imputed. Public-equation super "
                "scores are diagnostic and cannot form a complete dynamic panel when "
                "any leave-one-out LP is infeasible."
            ),
        },
        "direction_safe_comparison": direction_comparison.to_dict("records"),
        "acceptance": {
            "overall_status": (
                "REGULAR_COMPLETE_SUPER_INCOMPLETE_RECORDED"
                if len(all_failures)
                else "REGULAR_AND_SUPER_COMPLETE"
            ),
            "regular_status": "PASS_COMPLETE",
            "public_formula_super_status": (
                "INCOMPLETE_FAIL_FEASIBILITY"
                if len(all_failures)
                else "PASS_COMPLETE"
            ),
            "all_inputs_outputs_positive": True,
            "all_regular_lp_optimal": True,
            "public_formula_super_infeasibility_fully_logged": True,
            "max_lp_residual_le_1e-7": True,
            "dynamic_identity_le_1e-10": True,
            "parameters_selected_without_regressions": True,
        },
    }
    with (args.output_dir / "数据质量.json").open("w", encoding="utf-8") as stream:
        json.dump(quality_document, stream, ensure_ascii=False, indent=2)
    flatten_quality(quality_document).to_csv(
        args.output_dir / "数据质量_平面表.csv", index=False, encoding="utf-8-sig"
    )
    logger.info(
        "REGULAR_EBM_GML_COMPLETE; "
        "PUBLIC_FORMULA_SUPER_INCOMPLETE_RECORDED=%s; output=%s",
        bool(len(all_failures)),
        args.output_dir,
    )


if __name__ == "__main__":
    main()
