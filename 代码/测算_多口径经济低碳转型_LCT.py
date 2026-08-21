#!/usr/bin/env python3
"""构造多口径经济低碳转型（LCT）指标。

本脚本只生成测度数据和质量报告，不执行回归。回归统一交由 Stata。

冻结原则
--------
1. 不按回归显著性选择指标、窗口、样本或数据版本。
2. 城市数据库只读取“原始数据”和“线性插值”；绝不把
   “ARIMA填补(慎用)”或由其 XLOOKUP 生成的“控制变量”页用于 LCT。
3. 主状态指标为实值碳生产率；主动态指标为未来 3 年年均碳生产率
   改善因子。1 年和 5 年、Tapio 脱钩、GML/SBM-GML及其他GDP版本
   均作为完整披露的比较口径。
4. 2012 年的人为 1 只存在于明确带 display 后缀的变量；actual 变量
   中无真实变化值时保持缺失。
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

import numpy as np
import pandas as pd


PROJECT = Path("/Users/feiyang/Desktop/实证研究")
LOWCARBON = Path("/Users/feiyang/Desktop/数据低碳转型")
OUT = PROJECT / "LCT多口径重构与回归结果"

CLEAN_FILE = PROJECT / "整合完成数据_Cleaned.xlsx"
CITYDB_FILE = PROJECT / "控制变量" / "中国城市数据库v202603版（2000-2024年）.xlsx"
OLD_RGDP_FILE = LOWCARBON / "地级市实际GDP数据.xlsx"
CO2_FILE = LOWCARBON / "各地级市CO2总排放量.xlsx"
ENERGY_FILE = LOWCARBON / "LCT_GML结果" / "能源分配_sum.csv"
GML_FILE = LOWCARBON / "LCT_GML结果" / "LCT_稳健性_long.csv"
SBM_FILE = LOWCARBON / "LCT_SBM_GML结果" / "LCT_SBM_GML_稳健口径_290.csv"

KEY = ["Provname", "Cityname", "Year"]
YEARS = list(range(2012, 2024))


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def require_unique(frame: pd.DataFrame, key: list[str], name: str) -> None:
    duplicates = int(frame.duplicated(key).sum())
    if duplicates:
        raise ValueError(f"{name}存在{duplicates}条重复键：{key}")


def require_positive(frame: pd.DataFrame, columns: list[str]) -> None:
    for column in columns:
        bad = frame[column].notna() & ~(frame[column] > 0)
        if bad.any():
            sample = frame.loc[bad, KEY + [column]].head().to_dict("records")
            raise ValueError(f"{column}存在非正值：{sample}")


def forward_factor(frame: pd.DataFrame, value: str, horizon: int) -> pd.Series:
    lead = frame.groupby(["Provname", "Cityname"], sort=False)[value].shift(-horizon)
    lead_year = frame.groupby(["Provname", "Cityname"], sort=False)["Year"].shift(-horizon)
    valid = (
        frame[value].gt(0)
        & lead.gt(0)
        & lead_year.eq(frame["Year"] + horizon)
    )
    result = pd.Series(np.nan, index=frame.index, dtype="float64")
    result.loc[valid] = (lead.loc[valid] / frame.loc[valid, value]) ** (1.0 / horizon)
    return result


def endpoint_factor(frame: pd.DataFrame, value: str, horizon: int = 1) -> pd.Series:
    lag = frame.groupby(["Provname", "Cityname"], sort=False)[value].shift(horizon)
    lag_year = frame.groupby(["Provname", "Cityname"], sort=False)["Year"].shift(horizon)
    valid = (
        frame[value].gt(0)
        & lag.gt(0)
        & lag_year.eq(frame["Year"] - horizon)
    )
    result = pd.Series(np.nan, index=frame.index, dtype="float64")
    result.loc[valid] = (frame.loc[valid, value] / lag.loc[valid]) ** (1.0 / horizon)
    return result


def make_chain_real_gdp(group: pd.DataFrame) -> pd.Series:
    group = group.sort_values("Year")
    base = group.loc[group["Year"].eq(2012), "GDP_nominal_new"]
    result = pd.Series(np.nan, index=group.index, dtype="float64")
    if base.empty or pd.isna(base.iloc[0]) or base.iloc[0] <= 0:
        return result
    level = float(base.iloc[0])
    for idx, row in group.iterrows():
        if row["Year"] == 2012:
            result.loc[idx] = level
            continue
        growth = row["GDP_growth_linear"]
        if pd.isna(level) or pd.isna(growth) or growth <= -100:
            level = np.nan
        else:
            level *= 1.0 + float(growth) / 100.0
        result.loc[idx] = level
    return result


def variation_stats(frame: pd.DataFrame, variables: list[str]) -> pd.DataFrame:
    rows: list[dict[str, float | int | str]] = []
    for variable in variables:
        sample = frame.loc[frame[variable].notna(), ["Provname", "Cityname", "Year", variable]].copy()
        if sample.empty:
            continue
        sample["city_key"] = sample["Provname"].astype(str) + "|" + sample["Cityname"].astype(str)
        city_mean = sample.groupby("city_key")[variable].transform("mean")
        between_values = sample.groupby("city_key")[variable].mean()
        overall_sd = float(sample[variable].std(ddof=1))
        between_sd = float(between_values.std(ddof=1))
        within_sd = float((sample[variable] - city_mean).std(ddof=1))
        rows.append(
            {
                "variable": variable,
                "N": int(len(sample)),
                "cities": int(sample["city_key"].nunique()),
                "year_min": int(sample["Year"].min()),
                "year_max": int(sample["Year"].max()),
                "mean": float(sample[variable].mean()),
                "sd_overall": overall_sd,
                "sd_between": between_sd,
                "sd_within": within_sd,
                "within_between_ratio": within_sd / between_sd if between_sd > 0 else np.nan,
            }
        )
    return pd.DataFrame(rows)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)

    for path in [CLEAN_FILE, CITYDB_FILE, OLD_RGDP_FILE, CO2_FILE, ENERGY_FILE, GML_FILE, SBM_FILE]:
        if not path.exists():
            raise FileNotFoundError(path)

    clean = pd.read_excel(CLEAN_FILE, sheet_name="Sheet1")
    require_unique(clean, KEY, "Cleaned")
    if len(clean) != 3325 or clean["Cityname"].nunique() != 282:
        raise ValueError("Cleaned样本不再是3325条、282城，停止测算")
    if not clean["Year"].between(2012, 2023).all():
        raise ValueError("Cleaned年份范围异常")

    city_cols = [
        "Year",
        "Provname",
        "Cityname",
        "省份代码",
        "城市代码",
        "地区生产总值(万元)",
        "地区生产总值增长率(%)",
        "全年用电量(万千瓦时)",
        "工业用电(万千瓦时)",
        "城市公共交通客运总量(万人次)",
        "细颗粒物(PM2.5)年平均浓度(微克/立方米)",
        "工业二氧化硫排放量(吨)",
        "生活垃圾无害化处理率(%)",
        "污水处理厂集中处理率(%)",
    ]
    raw = pd.read_excel(CITYDB_FILE, sheet_name="原始数据", usecols=city_cols)
    linear = pd.read_excel(CITYDB_FILE, sheet_name="线性插值", usecols=city_cols)
    require_unique(raw, KEY, "城市数据库原始数据")
    require_unique(linear, KEY, "城市数据库线性插值")

    rename_raw = {
        "省份代码": "ProvinceCode_raw",
        "城市代码": "CityCode_raw",
        "地区生产总值(万元)": "GDP_nominal_raw",
        "地区生产总值增长率(%)": "GDP_growth_raw",
        "全年用电量(万千瓦时)": "Electricity_raw",
        "工业用电(万千瓦时)": "IndustrialElectricity_raw",
        "城市公共交通客运总量(万人次)": "Transit_raw",
        "细颗粒物(PM2.5)年平均浓度(微克/立方米)": "PM25_raw",
        "工业二氧化硫排放量(吨)": "SO2_raw",
        "生活垃圾无害化处理率(%)": "WasteTreatment_raw",
        "污水处理厂集中处理率(%)": "SewageTreatment_raw",
    }
    rename_linear = {
        "省份代码": "ProvinceCode",
        "城市代码": "CityCode",
        "地区生产总值(万元)": "GDP_nominal_new",
        "地区生产总值增长率(%)": "GDP_growth_linear",
        "全年用电量(万千瓦时)": "Electricity_linear",
        "工业用电(万千瓦时)": "IndustrialElectricity_linear",
        "城市公共交通客运总量(万人次)": "Transit_linear",
        "细颗粒物(PM2.5)年平均浓度(微克/立方米)": "PM25_linear",
        "工业二氧化硫排放量(吨)": "SO2_linear",
        "生活垃圾无害化处理率(%)": "WasteTreatment_linear",
        "污水处理厂集中处理率(%)": "SewageTreatment_linear",
    }
    raw = raw.rename(columns=rename_raw)
    linear = linear.rename(columns=rename_linear)

    cities = clean[["Provname", "Cityname"]].drop_duplicates().sort_values(["Provname", "Cityname"])
    grid = cities.merge(pd.DataFrame({"Year": YEARS}), how="cross")
    if len(grid) != 282 * 12:
        raise ValueError("282城×12年测度格构造失败")
    require_unique(grid, KEY, "完整测度格")

    data = grid.merge(linear, on=KEY, how="left", validate="one_to_one")
    data = data.merge(raw, on=KEY, how="left", validate="one_to_one")

    old = pd.read_excel(OLD_RGDP_FILE, sheet_name="Sheet1")
    require_unique(old, KEY, "旧实际GDP")
    old = old.rename(
        columns={
            "名义GDP": "GDP_nominal_old_yi",
            "实际GDP": "GDP_real_old_yi",
            "GDP指数": "GDP_index_old",
            "GDP平减指数": "GDP_deflator_old",
        }
    )
    data = data.merge(
        old[KEY + ["GDP_nominal_old_yi", "GDP_real_old_yi", "GDP_index_old", "GDP_deflator_old"]],
        on=KEY,
        how="left",
        validate="one_to_one",
    )

    co2 = pd.read_excel(CO2_FILE, sheet_name="Sheet1")
    require_unique(co2, KEY, "城市CO2")
    co2 = co2.rename(
        columns={
            "CO2排放量_吨": "CO2",
            "地区生产总值_万元": "GDP_nominal_CO2file",
            "碳排放强度_吨/万元": "CarbonIntensity_CO2file",
        }
    )
    data = data.merge(
        co2[KEY + ["CO2", "GDP_nominal_CO2file", "CarbonIntensity_CO2file"]],
        on=KEY,
        how="left",
        validate="one_to_one",
    )

    energy = pd.read_csv(ENERGY_FILE, encoding="utf-8-sig").rename(columns={"EnergyCons": "Energy_sum"})
    require_unique(energy, KEY, "夜光sum能源")
    data = data.merge(energy[KEY + ["Energy_sum"]], on=KEY, how="left", validate="one_to_one")

    gml = pd.read_csv(GML_FILE, encoding="utf-8-sig")
    gml = gml.loc[gml["spec"].eq("imputed290"), KEY + ["LCT"]].rename(columns={"LCT": "LCT_GML_actual"})
    require_unique(gml, KEY, "290城径向GML")
    data = data.merge(gml, on=KEY, how="left", validate="one_to_one")

    sbm = pd.read_csv(SBM_FILE, encoding="utf-8-sig")
    require_unique(sbm, KEY, "290城SBM-GML")
    sbm = sbm[KEY + ["LCT_SBM_GML_actual"]].rename(columns={"LCT_SBM_GML_actual": "LCT_SBM_actual"})
    data = data.merge(sbm, on=KEY, how="left", validate="one_to_one")

    data = data.sort_values(KEY).reset_index(drop=True)
    require_positive(
        data,
        [
            "GDP_nominal_new",
            "GDP_real_old_yi",
            "CO2",
            "Energy_sum",
        ],
    )
    if (data["GDP_deflator_old"].dropna() <= 0).any():
        raise ValueError("GDP平减指数存在非正值")

    # 实值GDP：主版使用更新名义GDP/旧版城市平减指数；缺失严格保留。
    data["GDP_real_main"] = data["GDP_nominal_new"] / data["GDP_deflator_old"]
    data["GDP_real_old"] = data["GDP_real_old_yi"] * 10000.0
    data["GDP_real_chain"] = (
        data.groupby(["Provname", "Cityname"], sort=False, group_keys=False)
        .apply(make_chain_real_gdp, include_groups=False)
        .sort_index()
    )
    data["GDP_nominal_raw_observed"] = data["GDP_nominal_raw"].notna().astype("int8")
    data["GDP_growth_raw_observed"] = data["GDP_growth_raw"].notna().astype("int8")
    data["GDP_chain_current_growth_interpolated"] = (
        data["Year"].gt(2012)
        & data["GDP_growth_raw"].isna()
        & data["GDP_growth_linear"].notna()
    ).astype("int8")
    data["GDP_chain_has_used_interpolation"] = (
        data.groupby(["Provname", "Cityname"], sort=False)["GDP_chain_current_growth_interpolated"]
        .cummax()
        .astype("int8")
    )
    require_positive(data, ["GDP_real_main", "GDP_real_old", "GDP_real_chain"])

    # 四个碳生产率数据版本。
    data["CP_main"] = data["GDP_real_main"] / data["CO2"]
    data["CP_oldGDP"] = data["GDP_real_old"] / data["CO2"]
    data["CP_chainGDP"] = data["GDP_real_chain"] / data["CO2"]
    data["CP_nominal"] = data["GDP_nominal_new"] / data["CO2"]
    require_positive(data, ["CP_main", "CP_oldGDP", "CP_chainGDP", "CP_nominal"])

    # 状态：明确使用对数碳生产率；不把它误称为转型速度。
    data["LCT_state"] = np.log(data["CP_main"])
    data["LCT_state_oldGDP"] = np.log(data["CP_oldGDP"])
    data["LCT_state_chainGDP"] = np.log(data["CP_chainGDP"])
    data["LCT_state_nominal"] = np.log(data["CP_nominal"])

    # 前瞻进程：变量记录在基期t，直接由GF_t解释t→t+h。
    for horizon in [1, 3, 5]:
        data[f"LCT_progress{horizon}"] = forward_factor(data, "CP_main", horizon)
        data[f"LCT_progress{horizon}_oldGDP"] = forward_factor(data, "CP_oldGDP", horizon)
        data[f"LCT_progress{horizon}_chainGDP"] = forward_factor(data, "CP_chainGDP", horizon)
        data[f"LCT_progress{horizon}_nominal"] = forward_factor(data, "CP_nominal", horizon)

    # 相邻期终点版仅用于与既有GML时点规则核验。
    data["LCT_progress1_end"] = endpoint_factor(data, "CP_main", 1)
    data["LCT_progress1_end_display"] = data["LCT_progress1_end"]
    data.loc[data["Year"].eq(2012) & data["CP_main"].notna(), "LCT_progress1_end_display"] = 1.0

    # 2012基准路径只用于描述，不作为主因变量。
    base_cp = (
        data.loc[data["Year"].eq(2012), ["Provname", "Cityname", "CP_main"]]
        .rename(columns={"CP_main": "CP_main_2012"})
    )
    data = data.merge(base_cp, on=["Provname", "Cityname"], how="left", validate="many_to_one")
    data["LCT_base2012"] = data["CP_main"] / data["CP_main_2012"]

    # 3年Tapio诊断。0.8阈值对应强/弱脱钩与耦合的常用划分。
    lead_rgdp3 = data.groupby(["Provname", "Cityname"], sort=False)["GDP_real_main"].shift(-3)
    lead_co23 = data.groupby(["Provname", "Cityname"], sort=False)["CO2"].shift(-3)
    lead_year3 = data.groupby(["Provname", "Cityname"], sort=False)["Year"].shift(-3)
    tapio_valid = (
        data["GDP_real_main"].gt(0)
        & lead_rgdp3.gt(0)
        & data["CO2"].gt(0)
        & lead_co23.gt(0)
        & lead_year3.eq(data["Year"] + 3)
    )
    data["GDP_log_growth3"] = np.nan
    data["CO2_log_growth3"] = np.nan
    data["GDP_simple_growth3"] = np.nan
    data["CO2_simple_growth3"] = np.nan
    data.loc[tapio_valid, "GDP_log_growth3"] = np.log(
        lead_rgdp3.loc[tapio_valid] / data.loc[tapio_valid, "GDP_real_main"]
    )
    data.loc[tapio_valid, "CO2_log_growth3"] = np.log(
        lead_co23.loc[tapio_valid] / data.loc[tapio_valid, "CO2"]
    )
    data.loc[tapio_valid, "GDP_simple_growth3"] = (
        lead_rgdp3.loc[tapio_valid] / data.loc[tapio_valid, "GDP_real_main"] - 1.0
    )
    data.loc[tapio_valid, "CO2_simple_growth3"] = (
        lead_co23.loc[tapio_valid] / data.loc[tapio_valid, "CO2"] - 1.0
    )
    data["LCT_Tapio3_favorable"] = np.nan
    data["LCT_AD3"] = np.nan
    data.loc[tapio_valid, "LCT_Tapio3_favorable"] = (
        data.loc[tapio_valid, "GDP_simple_growth3"].gt(0)
        & data.loc[tapio_valid, "CO2_simple_growth3"].lt(
            0.8 * data.loc[tapio_valid, "GDP_simple_growth3"]
        )
    ).astype(float)
    data.loc[tapio_valid, "LCT_AD3"] = (
        data.loc[tapio_valid, "GDP_log_growth3"].gt(0)
        & data.loc[tapio_valid, "CO2_log_growth3"].le(0)
    ).astype(float)

    # 夜光sum分配能源的补充口径：RGDP/sqrt(CO2×Energy)，碳与能源等权。
    data["EnergyProd_main"] = data["GDP_real_main"] / data["Energy_sum"]
    data["CarbonEnergyProd_main"] = data["GDP_real_main"] / np.sqrt(data["CO2"] * data["Energy_sum"])
    data["LCT_CEP_state"] = np.log(data["CarbonEnergyProd_main"])
    for horizon in [1, 3, 5]:
        data[f"LCT_CEP_progress{horizon}"] = forward_factor(data, "CarbonEnergyProd_main", horizon)

    # 城市库真实用电仅作为受限样本诊断；不使用线性插值或ARIMA。
    electricity_valid = data["Electricity_raw"].gt(0) & data["GDP_real_main"].gt(0)
    data["PowerProd_raw"] = np.nan
    data.loc[electricity_valid, "PowerProd_raw"] = (
        data.loc[electricity_valid, "GDP_real_main"] / data.loc[electricity_valid, "Electricity_raw"]
    )
    data["CarbonPowerProd_raw"] = np.nan
    data.loc[electricity_valid, "CarbonPowerProd_raw"] = (
        data.loc[electricity_valid, "GDP_real_main"]
        / np.sqrt(data.loc[electricity_valid, "CO2"] * data.loc[electricity_valid, "Electricity_raw"])
    )
    data["LCT_power_state_raw"] = np.log(data["CarbonPowerProd_raw"])
    data["LCT_power_progress1_raw"] = forward_factor(data, "CarbonPowerProd_raw", 1)

    # GML/SBM-GML：actual按终点年；f1按基期年，供GF_t解释下一期变化。
    data.loc[data["Year"].eq(2012), "LCT_GML_actual"] = np.nan
    data.loc[data["Year"].eq(2012), "LCT_SBM_actual"] = np.nan
    data["LCT_GML_display"] = data["LCT_GML_actual"]
    data["LCT_SBM_display"] = data["LCT_SBM_actual"]
    data.loc[data["Year"].eq(2012), "LCT_GML_display"] = 1.0
    data.loc[data["Year"].eq(2012), "LCT_SBM_display"] = 1.0
    data["LCT_GML_f1"] = data.groupby(["Provname", "Cityname"], sort=False)["LCT_GML_actual"].shift(-1)
    data["LCT_SBM_f1"] = data.groupby(["Provname", "Cityname"], sort=False)["LCT_SBM_actual"].shift(-1)

    # 公式验收。
    checks: dict[str, float | int | str | bool] = {}
    checks["full_grid_N"] = int(len(data))
    checks["full_grid_cities"] = int(data["Cityname"].nunique())
    checks["clean_N"] = int(len(clean))
    checks["clean_cities"] = int(clean["Cityname"].nunique())
    checks["deflator_missing_2023"] = int(data.loc[data["Year"].eq(2023), "GDP_deflator_old"].isna().sum())
    checks["main_rgdp_missing_2023"] = int(data.loc[data["Year"].eq(2023), "GDP_real_main"].isna().sum())
    checks["raw_gdp_missing_full_grid"] = int(data["GDP_nominal_raw"].isna().sum())
    checks["electricity_raw_N"] = int(data["Electricity_raw"].notna().sum())
    checks["transit_raw_N"] = int(data["Transit_raw"].notna().sum())
    checks["GDP_growth_2017_raw_observed"] = int(
        data.loc[data["Year"].eq(2017), "GDP_growth_raw_observed"].sum()
    )
    checks["GDP_growth_2017_interpolated"] = int(
        data.loc[data["Year"].eq(2017), "GDP_chain_current_growth_interpolated"].sum()
    )
    checks["ARIMA_used_for_LCT"] = False

    p1_identity = data["LCT_progress1"].notna() & data["LCT_progress1_end"].shift(-1).notna()
    # 直接按城市前移终点版，避免跨城市shift。
    p1_end_forward = data.groupby(["Provname", "Cityname"], sort=False)["LCT_progress1_end"].shift(-1)
    p1_identity = data["LCT_progress1"].notna() & p1_end_forward.notna()
    checks["max_abs_progress1_forward_endpoint_identity"] = float(
        (data.loc[p1_identity, "LCT_progress1"] - p1_end_forward.loc[p1_identity]).abs().max()
    )
    base_identity = data["Year"].eq(2012) & data["LCT_base2012"].notna()
    checks["max_abs_base2012_minus_1"] = float((data.loc[base_identity, "LCT_base2012"] - 1).abs().max())
    checks["GML_2012_actual_nonmissing"] = int(data.loc[data["Year"].eq(2012), "LCT_GML_actual"].notna().sum())
    checks["SBM_2012_actual_nonmissing"] = int(data.loc[data["Year"].eq(2012), "LCT_SBM_actual"].notna().sum())

    # 合并到Cleaned键用于Stata，测度文件自身不携带GF/GFP。
    measurement = clean[KEY].merge(data, on=KEY, how="left", validate="one_to_one")
    require_unique(measurement, KEY, "回归测度面板")
    if len(measurement) != 3325:
        raise ValueError("回归测度面板不是3325条")

    clean_check = clean[KEY + ["CEI", "LCT"]].merge(
        measurement[KEY + ["CP_nominal", "LCT_GML_display"]], on=KEY, how="left", validate="one_to_one"
    )
    checks["max_abs_CEI_minus_new_nominal_CP"] = float((clean_check["CEI"] - clean_check["CP_nominal"]).abs().max())
    checks["max_abs_Cleaned_LCT_minus_GML_display"] = float(
        (clean_check["LCT"] - clean_check["LCT_GML_display"]).abs().max()
    )

    if checks["full_grid_N"] != 3384 or checks["full_grid_cities"] != 282:
        raise ValueError("完整测度面板验收失败")
    if checks["max_abs_progress1_forward_endpoint_identity"] > 1e-12:
        raise ValueError("1年前瞻与终点版恒等式失败")
    if checks["max_abs_base2012_minus_1"] > 1e-12:
        raise ValueError("2012基准恒等式失败")
    if checks["GML_2012_actual_nonmissing"] or checks["SBM_2012_actual_nonmissing"]:
        raise ValueError("GML/SBM 2012 actual不得有值")
    if checks["max_abs_CEI_minus_new_nominal_CP"] > 1e-10:
        raise ValueError("CEI不再等于新版名义碳生产率，停止并核查")
    if checks["max_abs_Cleaned_LCT_minus_GML_display"] > 1e-10:
        raise ValueError("Cleaned LCT与290城径向GML不一致，停止并核查")

    measure_vars = [
        "LCT_state",
        "LCT_state_oldGDP",
        "LCT_state_chainGDP",
        "LCT_state_nominal",
        "LCT_progress1",
        "LCT_progress3",
        "LCT_progress5",
        "LCT_progress1_oldGDP",
        "LCT_progress3_oldGDP",
        "LCT_progress5_oldGDP",
        "LCT_progress1_chainGDP",
        "LCT_progress3_chainGDP",
        "LCT_progress5_chainGDP",
        "LCT_progress1_nominal",
        "LCT_progress3_nominal",
        "LCT_progress5_nominal",
        "LCT_Tapio3_favorable",
        "LCT_AD3",
        "LCT_CEP_state",
        "LCT_CEP_progress1",
        "LCT_CEP_progress3",
        "LCT_CEP_progress5",
        "LCT_power_state_raw",
        "LCT_power_progress1_raw",
        "LCT_GML_actual",
        "LCT_GML_f1",
        "LCT_SBM_actual",
        "LCT_SBM_f1",
        "LCT_base2012",
    ]

    annual = (
        measurement.groupby("Year")[measure_vars]
        .agg(["count", "mean", "std", "median"])
    )
    annual.columns = [f"{variable}_{stat}" for variable, stat in annual.columns]
    annual = annual.reset_index()

    variation = variation_stats(measurement, measure_vars)

    # 城市数据库字段覆盖仅基于Cleaned的真实键；清楚区分raw与linear。
    coverage_rows: list[dict[str, object]] = []
    coverage_pairs = [
        ("地区生产总值(万元)", "GDP_nominal_raw", "GDP_nominal_new"),
        ("地区生产总值增长率(%)", "GDP_growth_raw", "GDP_growth_linear"),
        ("全年用电量(万千瓦时)", "Electricity_raw", "Electricity_linear"),
        ("工业用电(万千瓦时)", "IndustrialElectricity_raw", "IndustrialElectricity_linear"),
        ("城市公共交通客运总量(万人次)", "Transit_raw", "Transit_linear"),
        ("细颗粒物(PM2.5)年平均浓度(微克/立方米)", "PM25_raw", "PM25_linear"),
        ("工业二氧化硫排放量(吨)", "SO2_raw", "SO2_linear"),
        ("生活垃圾无害化处理率(%)", "WasteTreatment_raw", "WasteTreatment_linear"),
        ("污水处理厂集中处理率(%)", "SewageTreatment_raw", "SewageTreatment_linear"),
    ]
    for label, raw_col, linear_col in coverage_pairs:
        for source, column in [("原始数据", raw_col), ("线性插值", linear_col)]:
            valid = measurement[column].notna()
            years_valid = measurement.loc[valid, "Year"]
            coverage_rows.append(
                {
                    "field": label,
                    "source_sheet": source,
                    "N": int(valid.sum()),
                    "share_of_3325": float(valid.mean()),
                    "cities": int(measurement.loc[valid, "Cityname"].nunique()),
                    "year_min": int(years_valid.min()) if valid.any() else np.nan,
                    "year_max": int(years_valid.max()) if valid.any() else np.nan,
                }
            )
    coverage = pd.DataFrame(coverage_rows)

    # 数据版本差异。
    comparison_sample = data[["GDP_real_main", "GDP_real_old", "GDP_real_chain"]].dropna()
    version_comparison = pd.DataFrame(
        [
            {
                "comparison": "main_vs_old_real_GDP",
                "N": int(len(comparison_sample)),
                "correlation": float(comparison_sample["GDP_real_main"].corr(comparison_sample["GDP_real_old"])),
                "median_abs_relative_difference": float(
                    ((comparison_sample["GDP_real_main"] - comparison_sample["GDP_real_old"]).abs() / comparison_sample["GDP_real_old"]).median()
                ),
            },
            {
                "comparison": "main_vs_chain_real_GDP",
                "N": int(len(comparison_sample)),
                "correlation": float(comparison_sample["GDP_real_main"].corr(comparison_sample["GDP_real_chain"])),
                "median_abs_relative_difference": float(
                    ((comparison_sample["GDP_real_main"] - comparison_sample["GDP_real_chain"]).abs() / comparison_sample["GDP_real_chain"]).median()
                ),
            },
        ]
    )

    variable_notes = pd.DataFrame(
        [
            ("LCT_state", "实值碳生产率状态", "ln(2012价实际GDP/CO2)", "越大越好；状态而非速度", "状态主口径"),
            ("LCT_progress1", "1年经济低碳转型进程", "CP(t+1)/CP(t)", ">1改善；记录在基期t", "高频稳健性"),
            ("LCT_progress3", "3年经济低碳转型进程", "[CP(t+3)/CP(t)]^(1/3)", ">1改善；记录在基期t", "动态主口径"),
            ("LCT_progress5", "5年经济低碳转型进程", "[CP(t+5)/CP(t)]^(1/5)", ">1改善；记录在基期t", "长期稳健性"),
            ("LCT_Tapio3_favorable", "3年有利脱钩", "1[gGDP>0 且 gCO2<0.8*gGDP]", "1为强或弱脱钩", "离散诊断"),
            ("LCT_AD3", "3年绝对脱钩", "1[gGDP>0 且 gCO2<=0]", "1为经济增长且排放不增", "离散诊断"),
            ("LCT_GML_actual", "径向GML", "既有全球方向性距离函数", ">1改善；按终点年记录", "生产率对照"),
            ("LCT_SBM_actual", "SBM-GML", "既有非径向SBM全球指数", ">1改善；按终点年记录", "生产率对照"),
            ("LCT_CEP_progress3", "碳-能源联合生产率3年进程", "RGDP/sqrt(CO2*Energy)的3年年均变化", ">1改善；能源由夜光sum分配", "补充口径"),
            ("LCT_state_nominal", "名义碳生产率状态", "ln(当年价GDP/CO2)", "含价格变化，不作主口径", "价格口径诊断"),
            ("LCT_state_oldGDP", "旧GDP版实值碳生产率状态", "ln(旧实际GDP/CO2)", "数据版本敏感性", "数据版本对照"),
            ("LCT_state_chainGDP", "链式GDP版实值碳生产率状态", "ln(2012锚定链式实际GDP/CO2)", "2017增速大量线性插值", "数据版本对照"),
            ("LCT_base2012", "2012基准碳生产率路径", "CP(t)/CP(2012)", "2012=1；仅描述", "趋势补充"),
        ],
        columns=["variable", "name_cn", "formula", "interpretation", "role"],
    )

    output_columns = KEY + [
        "ProvinceCode",
        "CityCode",
        "GDP_nominal_raw",
        "GDP_nominal_new",
        "GDP_growth_raw",
        "GDP_growth_linear",
        "GDP_nominal_raw_observed",
        "GDP_growth_raw_observed",
        "GDP_chain_current_growth_interpolated",
        "GDP_chain_has_used_interpolation",
        "GDP_deflator_old",
        "GDP_real_main",
        "GDP_real_old",
        "GDP_real_chain",
        "CO2",
        "Energy_sum",
        "Electricity_raw",
        "CP_main",
        "CP_oldGDP",
        "CP_chainGDP",
        "CP_nominal",
        "EnergyProd_main",
        "CarbonEnergyProd_main",
        "PowerProd_raw",
        "CarbonPowerProd_raw",
    ] + measure_vars + [
        "LCT_progress1_end",
        "LCT_progress1_end_display",
        "LCT_GML_display",
        "LCT_SBM_display",
        "GDP_log_growth3",
        "CO2_log_growth3",
        "GDP_simple_growth3",
        "CO2_simple_growth3",
    ]

    measurement[output_columns].to_csv(OUT / "多口径LCT_测算面板.csv", index=False, encoding="utf-8-sig")
    data[output_columns].to_csv(OUT / "多口径LCT_完整282城面板.csv", index=False, encoding="utf-8-sig")
    annual.to_csv(OUT / "LCT年度汇总.csv", index=False, encoding="utf-8-sig")
    variation.to_csv(OUT / "LCT截面时序变异分解.csv", index=False, encoding="utf-8-sig")
    coverage.to_csv(OUT / "城市数据库字段覆盖审计.csv", index=False, encoding="utf-8-sig")
    version_comparison.to_csv(OUT / "实际GDP数据版本比较.csv", index=False, encoding="utf-8-sig")
    variable_notes.to_csv(OUT / "LCT变量说明.csv", index=False, encoding="utf-8-sig")

    quality = {
        "generated_by": str(Path(__file__).resolve()),
        "source_files_sha256": {
            str(path): sha256(path)
            for path in [CLEAN_FILE, CITYDB_FILE, OLD_RGDP_FILE, CO2_FILE, ENERGY_FILE, GML_FILE, SBM_FILE]
        },
        "checks": checks,
        "important_data_notes": [
            "城市数据库控制变量工作表通过XLOOKUP读取ARIMA填补(慎用)页；该页未用于任何LCT测算。",
            "主实值GDP=城市数据库线性插值页的新版名义GDP/GDP平减指数；2023年平减指数缺失城市保持缺失。",
            "链式实际GDP版用2012名义GDP锚定和线性插值后的实际GDP增速推算；2017年原始增速系统性缺失，故仅作敏感性。",
            "总用电原始数据仅零散覆盖2017-2019及2023，不进行跨三年线性插值或ARIMA外推。",
            "径向GML和SBM-GML的2012年actual均缺失，display才等于1。",
            "测度程序未读取或使用GF、GFP来定义指标、样本或权重。",
        ],
    }
    (OUT / "LCT测度质量报告.json").write_text(
        json.dumps(quality, ensure_ascii=False, indent=2, allow_nan=False), encoding="utf-8"
    )

    log_lines = [
        "多口径经济低碳转型LCT测算完成",
        f"完整测度格: {len(data)}条, {data['Cityname'].nunique()}城, 2012-2023",
        f"与Cleaned匹配面板: {len(measurement)}条",
        f"主状态非缺失: {measurement['LCT_state'].notna().sum()}",
        f"主1年进程非缺失: {measurement['LCT_progress1'].notna().sum()}",
        f"主3年进程非缺失: {measurement['LCT_progress3'].notna().sum()}",
        f"主5年进程非缺失: {measurement['LCT_progress5'].notna().sum()}",
        f"3年有利脱钩非缺失: {measurement['LCT_Tapio3_favorable'].notna().sum()}",
        f"原始用电非缺失: {measurement['Electricity_raw'].notna().sum()}",
        f"2023平减指数缺失(完整282城): {checks['deflator_missing_2023']}",
        f"CEI与新版名义碳生产率最大绝对差: {checks['max_abs_CEI_minus_new_nominal_CP']:.12g}",
        f"Cleaned LCT与290城径向GML display最大绝对差: {checks['max_abs_Cleaned_LCT_minus_GML_display']:.12g}",
        "ARIMA用于LCT: 否",
    ]
    (OUT / "LCT测算运行日志.txt").write_text("\n".join(log_lines) + "\n", encoding="utf-8")
    print("\n".join(log_lines))


if __name__ == "__main__":
    main()
