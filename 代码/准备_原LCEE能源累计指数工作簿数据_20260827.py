#!/usr/bin/env python3
"""为artifact-tool工作簿准备JSON数据，不负责XLSX写入。"""

from __future__ import annotations

import json
from pathlib import Path

import numpy as np
import pandas as pd


W = Path("/Users/feiyang/.codex/worktrees/7f46/实证研究")
OUT = W / "outputs/原LCEE能源累计动态LCT与全指数回归相关性_20260827"
TOOLS = OUT / "tools/workbook"


def records(path: Path, columns: list[str] | None = None) -> dict:
    d = pd.read_csv(path)
    if columns is not None:
        d = d[columns]
    d = d.replace({np.nan: None, np.inf: None, -np.inf: None})
    return {"headers": list(d.columns), "rows": d.values.tolist()}


def main() -> None:
    TOOLS.mkdir(parents=True, exist_ok=True)
    reg = pd.read_csv(OUT / "全累计动态LCT回归结果_完整精度_20260827.csv")
    corr = pd.read_csv(OUT / "所有累计指数与原LCEE相关性_20260827.csv")
    desc = pd.read_csv(OUT / "全累计动态LCT测度描述统计_20260827.csv")
    energy_audit = pd.read_csv(OUT / "原LCEE能源口径逐值审计_20260827.csv")[[
        "definition", "energy_label", "old_lcee_rows",
        "max_abs_diff_vs_old_LCEE_E", "max_abs_diff_vs_allocation_output",
        "max_abs_Amount_minus_mean", "max_abs_Amount_minus_sum", "status",
    ]].rename(columns={
        "definition": "能源定义", "energy_label": "能源标签", "old_lcee_rows": "核对观测数",
        "max_abs_diff_vs_old_LCEE_E": "与原LCEE_E最大差异",
        "max_abs_diff_vs_allocation_output": "与夜光分配结果最大差异",
        "max_abs_Amount_minus_mean": "Amount与mean最大差异",
        "max_abs_Amount_minus_sum": "Amount与sum最大差异", "status": "状态",
    })
    energy_audit["能源定义"] = "省级综合能源消费量按城市平均夜间灯光亮度mean占比分配"

    formal = reg.loc[
        reg["sample_role"].eq("formal_core") & reg["sample_scope"].eq("own_full")
        & (
            (reg["model"].eq("main") & reg["term"].eq("GF"))
            | (reg["model"].eq("moderation") & reg["term"].isin(["GF_at_mean_GFP", "GFP_at_mean_GF", "GFxGFP"]))
        )
    ].copy()
    formal["stars"] = formal["p"].map(lambda p: "***" if p < .01 else "**" if p < .05 else "*" if p < .10 else "")
    formal = formal[["method", "energy", "sample", "model", "term", "b", "se", "p", "ci_low", "ci_high", "N", "cities", "r2_within", "stars"]]

    corr_formal = corr.loc[
        corr["sample_role"].eq("formal_core")
        & corr["sample_scope"].eq("pairwise_available")
        & corr["comparison"].eq("cumulative_vs_LCEE_change")
    ].copy()[["method", "energy", "sample", "N", "cities", "pearson", "spearman", "kendall"]]

    summary = [
        ["测度范围", "2012—2023年；普通GML与径向DDF-GML为同一算法，不重复报告。"],
        ["新增能源口径", "NLMEAN：原LCEE使用的省级综合能源消费量按城市平均夜间灯光亮度占比分配。"],
        ["NLMEAN-DDF主效应", "GF=10.3888，p=0.0906；5%水平不显著，10%水平弱显著。"],
        ["NLMEAN-DDF协同", "GF×GFP=27.0811，p=0.0410，正向显著。"],
        ["NLMEAN-NDDF主效应", "GF=8.1318，p=0.1516，不显著。"],
        ["NLMEAN-NDDF协同", "GF×GFP=26.4169，p=0.0044，正向显著。"],
        ["跨能源结论", "3E下GF与交互项正显著；FEC主要是NDDF交互显著；NLSUM均不显著；CP交互不显著。"],
        ["相关性结论", "NLMEAN-NDDF与原LCEE累计变化相关最高（Pearson=0.7374，Spearman=0.8041），但含共同数据和公式结构。"],
        ["复现状态", "测度、汇总、Stata回归和相关性均A/B独立重跑，关键数值逐值差异为0。"],
        ["解释边界", "不能仅凭一个能源版本或交互项宣称绿色金融普遍促进转型；应表述为能源边界敏感的条件性协同证据。"],
    ]

    dictionary = [
        ["CumM", "以2012年为1的相邻动态指数连乘累计值"],
        ["LnCumM", "100×ln(CumM)，累计动态LCT回归因变量"],
        ["AnnualLogM", "100×ln(相邻期动态指数)，年度动态速度"],
        ["DDF-GML", "径向、固定投入、+实际GDP/-CO2、CRS全球技术集"],
        ["NDDF-GML", "加权非径向非导向，联合计入K/L/E冗余、GDP不足和CO2冗余"],
        ["CP", "实际GDP/CO2相对2012年的累计变化；不使用能源"],
        ["FEC", "Yang口径城市终端能源消费估算及2022—2023延伸"],
        ["NLSUM", "省级综合能源消费按城市夜间灯光总量sum分配"],
        ["NLMEAN", "原LCEE能源：省级综合能源消费按城市平均夜间灯光mean分配"],
        ["3E", "城市电力、煤气/天然气和液化石油气折标代理，2012—2023版"],
        ["GF", "含GreenInvest的四指标全局熵值法，epsilon=0.001冻结版"],
        ["GFP", "TF-IDF绿色金融政策关注度"],
        ["GF_at_mean_GFP", "GFP位于估计样本均值时GF的条件斜率"],
        ["GFxGFP", "均值中心化GF与GFP的交互项"],
        ["LCEE_original", "原论文保存的NDDF效率水平EEP；仅作静态对照"],
        ["LnCumLCEE", "100×[ln(LCEE_t)-ln(LCEE_2012)]，仅用于与累计动态指标比较"],
    ]

    data = {
        "summary": {"headers": ["项目", "结论"], "rows": summary},
        "formal_core": {"headers": list(formal.columns), "rows": formal.replace({np.nan: None}).values.tolist()},
        "all_regression": records(OUT / "全累计动态LCT回归结果_完整精度_20260827.csv", [
            "method", "energy", "sample", "sample_role", "sample_scope", "source_period", "model", "term",
            "b", "se", "t", "p", "ci_low", "ci_high", "N", "cities", "r2_within", "year_min", "year_max",
            "GF_mean", "GFP_mean", "city_FE", "year_FE", "city_clustered_SE"
        ]),
        "corr_core": {"headers": list(corr_formal.columns), "rows": corr_formal.replace({np.nan: None}).values.tolist()},
        "all_correlation": records(OUT / "所有累计指数与原LCEE相关性_20260827.csv"),
        "description": {"headers": list(desc.columns), "rows": desc.replace({np.nan: None}).values.tolist()},
        "quality": records(OUT / "累计链质量核验_20260827.csv"),
        "energy_audit": {"headers": list(energy_audit.columns), "rows": energy_audit.replace({np.nan: None}).values.tolist()},
        "method_audit": records(OUT / "方法名称审计_20260827.csv"),
        "ab_check": records(OUT / "A_B独立运行逐值核验_20260827.csv", [
            "component", "rows_A", "rows_B", "matched_rows", "max_abs_numeric_diff", "tolerance", "status"
        ]),
        "dictionary": {"headers": ["变量/口径", "定义"], "rows": dictionary},
        "source_notes": {
            "headers": ["文件", "用途"],
            "rows": [
                ["全累计动态LCT测度面板_20260827.csv", "全部19个2012—2023累计指标规格的长面板"],
                ["全累计动态LCT回归结果_完整精度_20260827.csv", "Stata完整系数结果，560行"],
                ["所有累计指数与原LCEE相关性_20260827.csv", "累计、年度和2023终点相关性，140行"],
                ["城市低碳转型效率NDDF.xlsx", "原LCEE静态对照"],
                ["整合低碳转型数据_填补后.xlsx", "K/L/实际GDP/CO2及原LCEE EnergyCons"],
            ],
        },
    }
    (TOOLS / "workbook_data.json").write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    print(TOOLS / "workbook_data.json")


if __name__ == "__main__":
    main()
