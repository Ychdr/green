import fs from "node:fs/promises";
import path from "node:path";
import { SpreadsheetFile, Workbook } from "@oai/artifact-tool";

const PROJECT = "/Users/feiyang/Desktop/实证研究";
const DATA = "/Users/feiyang/Desktop/数据低碳转型";
const OUT = path.join(PROJECT, "outputs", "019fa683-b9de-7e60-98f6-b8b5fe7d55c7");
const FINAL = path.join(OUT, "EBM_GML与区域异质性_最终核验版.xlsx");
const PREVIEWS = path.join(OUT, "rendered_final");

function parseCsv(text) {
  const rows = [];
  let row = [];
  let value = "";
  let quoted = false;
  for (let i = 0; i < text.length; i += 1) {
    const ch = text[i];
    if (quoted) {
      if (ch === '"' && text[i + 1] === '"') {
        value += '"';
        i += 1;
      } else if (ch === '"') {
        quoted = false;
      } else {
        value += ch;
      }
    } else if (ch === '"') {
      quoted = true;
    } else if (ch === ",") {
      row.push(value);
      value = "";
    } else if (ch === "\n") {
      row.push(value.replace(/\r$/, ""));
      rows.push(row);
      row = [];
      value = "";
    } else {
      value += ch;
    }
  }
  if (value.length || row.length) {
    row.push(value.replace(/\r$/, ""));
    rows.push(row);
  }
  return rows.filter((r) => r.some((v) => v !== ""));
}

function coerce(value) {
  if (value === "") return null;
  const trimmed = value.trim();
  if (/^-?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?$/.test(trimmed)) {
    const num = Number(trimmed);
    if (Number.isFinite(num)) return num;
  }
  return value;
}

async function readCsv(file) {
  const text = (await fs.readFile(file, "utf8")).replace(/^\uFEFF/, "");
  return parseCsv(text).map((r) => r.map(coerce));
}

function objects(rows) {
  const [header, ...body] = rows;
  return body.map((r) => Object.fromEntries(header.map((h, i) => [h, r[i] ?? null])));
}

function rowsFromObjects(items, columns) {
  return [columns, ...items.map((x) => columns.map((c) => x[c] ?? null))];
}

function colLetter(n) {
  let s = "";
  let x = n;
  while (x > 0) {
    x -= 1;
    s = String.fromCharCode(65 + (x % 26)) + s;
    x = Math.floor(x / 26);
  }
  return s;
}

const TITLE = "#0F4C5C";
const HEADER = "#2F6F80";
const LIGHT = "#EAF3F5";
const WARNING = "#FFF4CE";
const RISK = "#FCE8E6";
const GOOD = "#E6F4EA";
const BORDER = "#CBD5E1";

function styleTitle(sheet, title, subtitle, width) {
  const end = colLetter(width);
  sheet.getRange(`A1:${end}1`).merge();
  sheet.getRange("A1").values = [[title]];
  sheet.getRange(`A1:${end}1`).format = {
    fill: TITLE,
    font: { bold: true, color: "#FFFFFF", size: 15 },
    rowHeight: 28,
    verticalAlignment: "center",
  };
  sheet.getRange(`A2:${end}2`).merge();
  sheet.getRange("A2").values = [[subtitle]];
  sheet.getRange(`A2:${end}2`).format = {
    fill: LIGHT,
    font: { color: "#334155", italic: true },
    wrapText: true,
    rowHeight: 32,
  };
}

function setWidths(sheet, rows, startRow = 4) {
  const width = rows[0].length;
  for (let j = 0; j < width; j += 1) {
    let max = 8;
    for (let i = 0; i < Math.min(rows.length, 250); i += 1) {
      const v = rows[i][j];
      const length = v == null ? 0 : String(v).length;
      max = Math.max(max, length);
    }
    const px = Math.min(260, Math.max(72, max * 8 + 18));
    sheet.getRangeByIndexes(startRow - 1, j, Math.max(rows.length, 1), 1).format.columnWidthPx = px;
  }
}

function applyFormats(sheet, rows, startRow = 4) {
  const headers = rows[0].map(String);
  const lastRow = startRow + rows.length - 1;
  headers.forEach((h, j) => {
    const col = colLetter(j + 1);
    const range = sheet.getRange(`${col}${startRow + 1}:${col}${lastRow}`);
    if (/^(Year|year_min|year_max)$/.test(h)) {
      range.format.numberFormat = "0";
    } else if (/^(N|cities|rank|tests|wild_reps|available_N|available_cities)$/.test(h)) {
      range.format.numberFormat = "#,##0";
    } else if (/share|ratio|rate|中位数/i.test(h)) {
      range.format.numberFormat = "0.0000";
    } else if (/^(b|se|t|p|p_value|p_wild|q_|q_value|coefficient|std_error|ci_|marginal_effect|gfp_value|mean|median|sd|min|max|p25|p75|geomean)/i.test(h)) {
      range.format.numberFormat = "0.0000";
    }
  });
}

function addDataSheet(workbook, name, title, subtitle, rows, tableName) {
  const sheet = workbook.worksheets.add(name);
  sheet.showGridLines = false;
  const width = rows[0].length;
  const normalizedRows = rows.map((row) => [
    ...row.slice(0, width),
    ...Array(Math.max(0, width - row.length)).fill(null),
  ]);
  styleTitle(sheet, title, subtitle, width);
  const end = colLetter(width);
  const last = 3 + normalizedRows.length;
  sheet.getRange(`A4:${end}${last}`).values = normalizedRows;
  sheet.getRange(`A4:${end}4`).format = {
    fill: HEADER,
    font: { bold: true, color: "#FFFFFF" },
    wrapText: true,
    rowHeight: 28,
    borders: { preset: "outside", style: "thin", color: BORDER },
  };
  if (normalizedRows.length > 1) {
    sheet.getRange(`A5:${end}${last}`).format = {
      borders: { insideHorizontal: { style: "thin", color: "#E2E8F0" } },
      verticalAlignment: "center",
    };
    const table = sheet.tables.add(`A4:${end}${last}`, true, tableName);
    table.style = "TableStyleMedium2";
  }
  sheet.freezePanes.freezeRows(4);
  setWidths(sheet, normalizedRows, 4);
  applyFormats(sheet, normalizedRows, 4);
  return sheet;
}

const paths = {
  nlsCore: path.join(PROJECT, "超效率EBM_GML_LCT_GF_GFP结果", "BH预设M3检验_四位小数.csv"),
  nlsMargins: path.join(PROJECT, "超效率EBM_GML_LCT_GF_GFP结果", "调节边际效应_四位小数.csv"),
  nlsQa: path.join(PROJECT, "超效率EBM_GML_LCT_GF_GFP结果", "数据与样本核验_四位小数.csv"),
  e3All: path.join(PROJECT, "3E_FULL_EBM_GML_LCT_GF_GFP结果", "runB", "回归结果_四位小数.csv"),
  e3Core: path.join(PROJECT, "3E_FULL_EBM_GML_LCT_GF_GFP结果", "runB", "核心回归结果_四位小数.csv"),
  e3Margins: path.join(PROJECT, "3E_FULL_EBM_GML_LCT_GF_GFP结果", "runB", "调节边际效应_四位小数.csv"),
  e3Qa: path.join(PROJECT, "3E_FULL_EBM_GML_LCT_GF_GFP结果", "runB", "数据与样本核验_四位小数.csv"),
  nlsAnnual: path.join(DATA, "LCT超效率EBM_GML重测", "结果_2012_2023", "NLSUM主候选", "年度汇总.csv"),
  e3Annual: path.join(DATA, "LCT超效率EBM_GML重测", "结果_2012_2023", "3E_FULL敏感性", "年度汇总.csv"),
  nlsSuper: path.join(DATA, "LCT超效率EBM_GML重测", "结果_2012_2023", "NLSUM主候选", "公开式Super_EBM_LP不可行观测.csv"),
  e3Super: path.join(DATA, "LCT超效率EBM_GML重测", "结果_2012_2023", "3E_FULL敏感性", "公开式Super_EBM_LP不可行观测.csv"),
  params: path.join(DATA, "LCT超效率EBM_GML重测", "结果_2012_2023", "NLSUM主候选", "参数审计.csv"),
  nlsVars: path.join(DATA, "LCT超效率EBM_GML重测", "结果_2012_2023", "NLSUM主候选", "变量说明.csv"),
  e3Vars: path.join(DATA, "LCT超效率EBM_GML重测", "结果_2012_2023", "3E_FULL敏感性", "变量说明.csv"),
  nlsEnergy: path.join(DATA, "LCT超效率EBM_GML重测", "结果_2012_2023", "NLSUM主候选", "NLSUM_能源跨期跳变审计.csv"),
  e3Energy: path.join(DATA, "LCT超效率EBM_GML重测", "结果_2012_2023", "3E_FULL敏感性", "3E_FULL_能源年度质量.csv"),
  subgroup: path.join(PROJECT, "所有既有LCT_区域与重点城市异质性结果", "分组子样本结果_四位小数_A.csv"),
  contrast: path.join(PROJECT, "所有既有LCT_区域与重点城市异质性结果", "正式组间斜率差_四位小数_A.csv"),
  regionMargins: path.join(PROJECT, "所有既有LCT_区域与重点城市异质性结果", "分组条件边际效应_四位小数_A.csv"),
  regionCoverage: path.join(PROJECT, "所有既有LCT_区域与重点城市异质性结果", "分组样本覆盖_A.csv"),
  mapping: path.join(PROJECT, "所有既有LCT_区域与重点城市异质性结果", "城市分组映射_A.csv"),
  regionQa: path.join(PROJECT, "所有既有LCT_区域与重点城市异质性结果", "运行与映射核验_A.csv"),
};

for (const [label, file] of Object.entries(paths)) {
  try {
    await fs.access(file);
  } catch {
    throw new Error(`缺少工作簿来源文件 ${label}: ${file}`);
  }
}

const nlsCoreRows = await readCsv(paths.nlsCore);
const nlsMarginRows = await readCsv(paths.nlsMargins);
const nlsQaRows = await readCsv(paths.nlsQa);
const e3AllRows = await readCsv(paths.e3All);
const e3CoreRows = await readCsv(paths.e3Core);
const e3MarginRows = await readCsv(paths.e3Margins);
const e3QaRows = await readCsv(paths.e3Qa);

const nlsCore = objects(nlsCoreRows);
const e3Core = objects(e3CoreRows);
const e3All = objects(e3AllRows);

function pick(items, method, equation, term) {
  const found = items.find((x) => x.method === method && x.equation === equation && x.term === term);
  if (!found) throw new Error(`未找到结果 ${method}/${equation}/${term}`);
  return found;
}

const methods = [
  ["strict_tone", "strict Tone"],
  ["common_eps_extension", "common epsilon"],
  ["carbon_slack_extension", "carbon slack"],
];
const summaryRows = [["能源口径", "参数口径", "效应", "系数", "p值", "BH q值", "显著性（公式）", "结论边界"]];
for (const [method, label] of methods) {
  const nMain = pick(nlsCore, method, "main", "GF");
  const nInt = pick(nlsCore, method, "moderation", "c.GF#c.GFP");
  summaryRows.push(["NLSUM", label, "GF", nMain.coefficient, nMain.p_value, nMain.q_value, null, "完整期主候选"]);
  summaryRows.push(["NLSUM", label, "GF×GFP", nInt.coefficient, nInt.p_value, nInt.q_value, null, "完整期主候选"]);
  const eMain = pick(e3Core, method, "main", "GF");
  const eInt = pick(e3Core, method, "moderation", "c.GF#c.GFP");
  summaryRows.push(["3E_FULL", label, "GF", eMain.coefficient, eMain.p_value, eMain.q_value, null, "插值三能源敏感性"]);
  summaryRows.push(["3E_FULL", label, "GF×GFP", eInt.coefficient, eInt.p_value, eInt.q_value, null, "插值三能源敏感性"]);
}

const workbook = Workbook.create();
const summary = workbook.worksheets.add("结论摘要");
summary.showGridLines = false;
styleTitle(summary, "EBM-GML与区域异质性最终核验", "动态端点完整覆盖至2023；回归以基期t解释t→t+1，因此使用2012—2022基期。所有结论均不按显著性筛选。", 8);
summary.getRange("A4:H4").values = [summaryRows[0]];
summary.getRange("A4:H4").format = { fill: HEADER, font: { bold: true, color: "#FFFFFF" }, wrapText: true, rowHeight: 28 };
summary.getRange(`A5:H${3 + summaryRows.length}`).values = summaryRows.slice(1);
summary.getRange(`D5:F${3 + summaryRows.length}`).format.numberFormat = "0.0000";
summary.getRange("G5").formulas = [["=IF(F5<0.01,\"***\",IF(F5<0.05,\"**\",IF(F5<0.1,\"*\",\"不显著\")))"]];
summary.getRange(`G5:G${3 + summaryRows.length}`).fillDown();
summary.getRange(`A4:H${3 + summaryRows.length}`).format.borders = { preset: "outside", style: "thin", color: BORDER };
summary.getRange(`A5:H${3 + summaryRows.length}`).format.borders = { insideHorizontal: { style: "thin", color: "#E2E8F0" } };

const noteStart = 6 + summaryRows.length;
summary.getRange(`A${noteStart}:H${noteStart}`).merge();
summary.getRange(`A${noteStart}`).values = [["结论与使用边界"]];
summary.getRange(`A${noteStart}:H${noteStart}`).format = { fill: TITLE, font: { bold: true, color: "#FFFFFF" }, rowHeight: 24 };
const notes = [
  ["主结果", "NLSUM三种regular口径的GF与GF×GFP均不显著，未发现绿色金融促进完整期EBM-GML转型或政策关注度稳定调节的证据。"],
  ["3E敏感性", "3E_FULL完整期GF为负显著，但2017—2022后期样本转为不显著；该口径大量依赖插值且2017存在断点，不能解释为稳健抑制效应。"],
  ["超效率", "公开式leave-one-out super EBM在深圳2023结构性不可行；主动态面板使用regular共同全局前沿，super仅作不完整诊断。"],
  ["区域", "没有发现跨测度、跨检验族稳定集中于沿海、中心、试验区承载或环保重点城市的正向GF效应。局部信号须结合条件边际、小簇wild与宽家族BH解读。"],
  ["能源", "NLSUM是省级能源按城市夜光份额分配的代理；3E_FULL是电力+市辖区燃气/LPG插值代理，二者均不等于真实城市终端能源消费。"],
];
summary.getRange(`A${noteStart + 1}:B${noteStart + notes.length}`).values = notes;
summary.getRange(`A${noteStart + 1}:A${noteStart + notes.length}`).format = { fill: LIGHT, font: { bold: true } };
summary.getRange(`B${noteStart + 1}:B${noteStart + notes.length}`).format = { wrapText: true };
summary.getRange(`A${noteStart + 1}:B${noteStart + notes.length}`).format.borders = { preset: "outside", style: "thin", color: BORDER };
summary.getRange("A:A").format.columnWidthPx = 120;
summary.getRange("B:B").format.columnWidthPx = 400;
summary.getRange("C:C").format.columnWidthPx = 110;
summary.getRange("D:F").format.columnWidthPx = 90;
summary.getRange("G:G").format.columnWidthPx = 110;
summary.getRange("H:H").format.columnWidthPx = 160;
summary.freezePanes.freezeRows(4);

const coreColumns = [
  "energy_source", "analysis_set", "method", "outcome", "timing", "model",
  "equation", "control_set", "term", "effect_role", "report_tier",
  "coefficient", "std_error", "p_value", "ci_low", "ci_high", "N", "cities",
  "r2_within", "year_min", "year_max", "city_fe", "year_fe", "se_cluster",
  "sample_definition", "bh_family", "bh_rank", "bh_tests", "q_value",
];
const mainRows = rowsFromObjects([
  ...nlsCore.map((x) => ({ energy_source: "NLSUM", ...x })),
  ...e3Core.map((x) => ({
    energy_source: "3E_FULL",
    timing: "base_t_to_t1",
    model: "M3",
    control_set: "full",
    effect_role: x.effect_role ?? x.role,
    city_fe: "Yes",
    year_fe: "Yes",
    se_cluster: "City",
    sample_definition: "own_available",
    ...x,
  })),
], coreColumns);
addDataSheet(workbook, "EBM主回归", "EBM-GML核心主回归", "八项控制、城市与年份固定效应、城市聚类标准误；q值在各能源口径的预设三参数族内校正。", mainRows, "EbmMainTable");

const nlsMargins = objects(nlsMarginRows);
const e3Margins = objects(e3MarginRows);
const marginColumns = ["energy_source", ...new Set([...nlsMarginRows[0], ...e3MarginRows[0]])];
const marginRows = rowsFromObjects([
  ...nlsMargins.map((x) => ({ energy_source: "NLSUM", ...x })),
  ...e3Margins.map((x) => ({ energy_source: "3E_FULL", ...x })),
], marginColumns);
addDataSheet(workbook, "调节边际", "GF条件边际效应", "仅在GFP实际支持区间内报告0、P75、P90、P95；交互项本身不替代条件边际效应。", marginRows, "EbmMarginTable");

const diagColumns = ["analysis_set", "method", "outcome", "equation", "term", "coefficient", "std_error", "p_value", "ci_low", "ci_high", "N", "cities", "year_min", "year_max"];
const diagItems = e3All.filter((x) => x.analysis_set === "exclude_break2016" || x.analysis_set === "postbreak2017_22");
addDataSheet(workbook, "时期诊断", "3E_FULL时期与断点诊断", "删除2016基期即排除2016→2017链接；后期样本只保留2017—2022基期。", rowsFromObjects(diagItems, diagColumns), "PeriodDiagTable");

const nlsAnnual = objects(await readCsv(paths.nlsAnnual)).map((x) => ({ energy_source: "NLSUM", ...x }));
const e3Annual = objects(await readCsv(paths.e3Annual)).map((x) => ({ energy_source: "3E_FULL", ...x }));
const annualColumns = ["energy_source", "preset", "variable", "Year", "N", "mean", "geomean", "median", "sd", "min", "p25", "p75", "max", "share_gt_1"];
const annualRows = rowsFromObjects([...nlsAnnual, ...e3Annual], annualColumns);
const annualSheet = addDataSheet(workbook, "年度汇总", "EBM-GML年度分布", "Year为转型终点年；2013—2023为真实相邻变化，2012不人为设为1。", annualRows, "AnnualTable");
annualSheet.getRange("C:C").format.columnWidthPx = 480;
annualSheet.getRange(`C5:C${3 + annualRows.length}`).format.wrapText = true;
annualSheet.getRange(`A5:N${3 + annualRows.length}`).format.rowHeight = 34;

const nlsSuper = objects(await readCsv(paths.nlsSuper)).map((x) => ({ energy_source: "NLSUM", ...x }));
const e3Super = objects(await readCsv(paths.e3Super)).map((x) => ({ energy_source: "3E_FULL", ...x }));
const superColumns = ["energy_source", "preset", "parameter_key", "Provname", "Cityname", "Year", "row_index", "reason"];
const superRows = rowsFromObjects([...nlsSuper, ...e3Super], superColumns);
const superSheet = addDataSheet(workbook, "超效率可行性", "公开式Super EBM不可行诊断", "每个参数口径均在深圳2023不可行；不可行观测未删除、未填补、未改换求解模型。", superRows, "SuperFailTable");
superSheet.getRange("H:H").format.columnWidthPx = 560;
superSheet.getRange(`H5:H${3 + superRows.length}`).format.wrapText = true;
superSheet.getRange(`A5:H${3 + superRows.length}`).format.rowHeight = 72;

const paramsRows = await readCsv(paths.params);
const paramSheet = addDataSheet(workbook, "EBM参数", "EBM参数与投入权重", "参数由NLSUM 273城×12年三投入的Tone-Tsutsui投影—亲和矩阵预先确定；3E敏感性沿用以实现一次只改能源口径。", paramsRows, "ParamTable");
paramSheet.getRange("C:C").format.columnWidthPx = 440;
paramSheet.getRange(`C5:C${3 + paramsRows.length}`).format.wrapText = true;
paramSheet.getRange(`A5:C${3 + paramsRows.length}`).format.rowHeight = 28;

const nlsQa = objects(nlsQaRows).map((x) => ({ energy_source: "NLSUM", ...x }));
const e3Qa = objects(e3QaRows).map((x) => ({ energy_source: "3E_FULL", ...x }));
addDataSheet(workbook, "样本核验", "测度与回归样本核验", "城市—年份键、测度覆盖、合并匹配、前向链接、超效率缺失和GFP支持区间。", rowsFromObjects([...nlsQa, ...e3Qa], ["energy_source", "check", "value", "note"]), "SampleQaTable");

const nlsEnergy = objects(await readCsv(paths.nlsEnergy)).map((x) => ({ energy_source: "NLSUM", ...x }));
const e3Energy = objects(await readCsv(paths.e3Energy)).map((x) => ({ energy_source: "3E_FULL", ...x }));
const energyRows = [
  ["能源口径", "Year", "N/可比N", "插值N", "三项全观测N", "断点标记N", "同比绝对变化≥50% N", "同比翻倍N", "同比中位数", "记录类型", "说明"],
  ...nlsEnergy.filter((x) => x.record_type === "annual" || x.record_type === "annual_summary").map((x) => ["NLSUM", x.Year, x.comparable_N, null, null, null, x.abs50_N, x.up100_N, x.median_yoy, x.record_type, "夜光份额分配的省级能源代理"]),
  ...e3Energy.map((x) => ["3E_FULL", x.Year, x.N, x.AnyImputed_N, x.AllThreeObserved_N, x.SystemBreak2017_N, x.EnergyYoYAbs50_N, x.EnergyYoYUp100_N, "未输出", "annual_summary", "电力+市辖区燃气/LPG插值代理"]),
];
const energySheet = addDataSheet(workbook, "能源质量", "能源代理质量审计", "NLSUM需关注2022—2023夜光份额波动；3E_FULL需关注2017系统断点及2022—2023大量插值。", energyRows, "EnergyQaTable");
energySheet.getRange("K:K").format.columnWidthPx = 360;
energySheet.getRange(`K5:K${3 + energyRows.length}`).format.wrapText = true;
energySheet.getRange(`A5:K${3 + energyRows.length}`).format.rowHeight = 28;

const subgroupRows = await readCsv(paths.subgroup);
const subgroupSheet = addDataSheet(workbook, "区域GF", "区域与重点城市分组结果", "包含全部预设LCT口径；应同时查看p、small-cluster wild p、局部BH与宽家族global BH。", subgroupRows, "RegionalGfTable");
subgroupSheet.getRange("D:D").format.columnWidthPx = 400;
subgroupSheet.getRange("E:E").format.columnWidthPx = 300;
subgroupSheet.getRange("G:G").format.columnWidthPx = 240;

const contrastRows = await readCsv(paths.contrast);
const contrastSheet = addDataSheet(workbook, "正式组间差异", "正式组间斜率差", "组内一边显著、另一边不显著不等于组间差显著；正式差异来自全样本交互模型。", contrastRows, "RegionalContrastTable");
contrastSheet.getRange("D:D").format.columnWidthPx = 400;
contrastSheet.getRange("E:E").format.columnWidthPx = 300;
contrastSheet.getRange("H:H").format.columnWidthPx = 320;

const regionMarginRows = await readCsv(paths.regionMargins);
const regionMarginSheet = addDataSheet(workbook, "区域条件边际", "分组内GF条件边际效应", "支持点必须位于各组实际GFP支持范围；小簇组同时报告wild推断。", regionMarginRows, "RegionalMarginTable");
regionMarginSheet.getRange("D:D").format.columnWidthPx = 400;
regionMarginSheet.getRange("E:E").format.columnWidthPx = 300;
regionMarginSheet.getRange("G:G").format.columnWidthPx = 240;
regionMarginSheet.getRange("AD:AD").format.columnWidthPx = 300;

const regionCoverageRows = await readCsv(paths.regionCoverage);
const regionCoverageSheet = addDataSheet(workbook, "区域样本覆盖", "分组样本与GFP支持范围", "覆盖数量按每个预设LCT、分组维度和组别分别统计；用于核对小簇与条件边际效应支持区间。", regionCoverageRows, "RegionalCoverageTable");
regionCoverageSheet.getRange("B:B").format.columnWidthPx = 300;
regionCoverageSheet.getRange("C:C").format.columnWidthPx = 300;
const mappingRows = await readCsv(paths.mapping);
const mappingSheet = addDataSheet(workbook, "分组映射", "城市分组映射", "沿海为11个沿海省级行政区代理；pilot10为试验区承载城市代理，不是DID处理组；envkey基于官方113城母表。", mappingRows, "MappingTable");
mappingSheet.getRange("E:H").format.columnWidthPx = 300;
mappingSheet.getRange(`E5:H${3 + mappingRows.length}`).format.wrapText = true;
mappingSheet.getRange(`A5:H${3 + mappingRows.length}`).format.rowHeight = 34;
addDataSheet(workbook, "区域运行核验", "区域程序运行与映射核验", "正式A/B重复运行、映射数量和检验边界的程序记录。", await readCsv(paths.regionQa), "RegionQaTable");

const nlsVars = objects(await readCsv(paths.nlsVars)).map((x) => ({ energy_source: "NLSUM", ...x }));
const e3Vars = objects(await readCsv(paths.e3Vars)).map((x) => ({ energy_source: "3E_FULL", ...x }));
const variableColumns = ["energy_source", "variable", "preset", "type", "time_definition", "interpretation"];
const variableRows = rowsFromObjects([...nlsVars, ...e3Vars], variableColumns);
const varSheet = addDataSheet(workbook, "变量说明", "变量定义与时间口径", "regular为完整动态主输出；super仅是不完整可行性诊断。方法来源链接列于表尾。", variableRows, "VariableTable");
varSheet.getRange("B:B").format.columnWidthPx = 300;
varSheet.getRange("F:F").format.columnWidthPx = 520;
varSheet.getRange(`B5:B${3 + variableRows.length}`).format.wrapText = true;
varSheet.getRange(`F5:F${3 + variableRows.length}`).format.wrapText = true;
varSheet.getRange(`A5:F${3 + variableRows.length}`).format.rowHeight = 34;
const sourceRow = 5 + variableRows.length;
varSheet.getRange(`A${sourceRow}:F${sourceRow + 3}`).values = [
  ["方法来源", "Tone & Tsutsui (2010) EBM", "https://doi.org/10.1016/j.ejor.2010.07.014", null, null, null],
  ["方法来源", "Oh (2010) Global Malmquist-Luenberger", "https://doi.org/10.1007/s11123-010-0178-y", null, null, null],
  ["参考文献", "严佳佳：绿色金融改革创新试验区政策如何影响城市低碳经济转型", "本地PDF仅作公式结构参考，未上传GitHub", null, null, null],
  ["统计口径", "基期t的GF解释t→t+1；端点到2023意味着回归基期止于2022", null, null, null, null],
];
varSheet.getRange(`A${sourceRow}:F${sourceRow + 3}`).format = { fill: WARNING, wrapText: true, borders: { preset: "outside", style: "thin", color: BORDER } };

const repro = workbook.worksheets.add("复现核验");
repro.showGridLines = false;
styleTitle(repro, "可复现性与验收状态", "所有复现标记均来自独立运行日志；源码和结果文件不因显著性筛选。", 4);
const reproRows = [
  ["模块", "核验状态", "标记/数值", "说明"],
  ["NLSUM Python", "PASS", "3276 regular LP/规格；3003动态链接", "三规格均最优；super每规格深圳2023不可行"],
  ["NLSUM Stata", "PASS", "DOUBLE_CLEAN_RUN_CF_ALL_PASS", "八类DTA逐变量逐值一致"],
  ["3E_FULL Python", "PASS", "3252 regular LP/规格；2981动态链接", "三规格均最优；super每规格深圳2023不可行"],
  ["3E_FULL Stata", "PASS", "3E_FULL_REPEAT_CF_PASS", "六类DTA逐变量逐值一致"],
  ["区域Stata", "PASS", "最终A/B cf marker见区域运行核验", "纳入NLSUM、FEC期限对照与3E代理敏感性"],
  ["显著性筛选", "PASS", 0, "没有按符号、p值或政策预期筛选参数/样本"],
];
repro.getRange(`A4:D${3 + reproRows.length}`).values = reproRows;
repro.getRange("A4:D4").format = { fill: HEADER, font: { bold: true, color: "#FFFFFF" } };
repro.getRange(`A5:D${3 + reproRows.length}`).format = { wrapText: true, borders: { insideHorizontal: { style: "thin", color: "#E2E8F0" } } };
repro.getRange(`B5:B${3 + reproRows.length}`).conditionalFormats.add("containsText", { text: "PASS", format: { fill: GOOD, font: { bold: true, color: "#166534" } } });
repro.getRange("A:D").format.columnWidthPx = 180;
repro.getRange("D:D").format.columnWidthPx = 360;
repro.freezePanes.freezeRows(4);

await fs.mkdir(PREVIEWS, { recursive: true });
const inspectSummary = await workbook.inspect({ kind: "table", sheetId: "结论摘要", range: "A1:H30", include: "values,formulas", tableMaxRows: 30, tableMaxCols: 8, maxChars: 10000 });
await fs.writeFile(path.join(OUT, "inspect_summary.ndjson"), inspectSummary.ndjson, "utf8");
const errors = await workbook.inspect({ kind: "match", searchTerm: "#REF!|#DIV/0!|#VALUE!|#NAME\\?|#N/A", options: { useRegex: true, maxResults: 300 }, summary: "final formula error scan" });
await fs.writeFile(path.join(OUT, "formula_error_scan.ndjson"), errors.ndjson, "utf8");

function firstExcelRowForValue(rows, headerName, value) {
  const column = rows[0].indexOf(headerName);
  const csvRow = rows.findIndex((row, index) => index > 0 && row[column] === value);
  return csvRow > 0 ? 4 + csvRow : null;
}

const specialPreviewRows = new Map([
  ["区域GF", firstExcelRowForValue(subgroupRows, "family", "EBM_3E_proxy_sensitivity")],
  ["正式组间差异", firstExcelRowForValue(contrastRows, "family", "EBM_3E_proxy_sensitivity")],
  ["区域条件边际", firstExcelRowForValue(regionMarginRows, "family", "EBM_3E_proxy_sensitivity")],
  ["区域样本覆盖", firstExcelRowForValue(regionCoverageRows, "outcome", "lct_e3f_r_cb_f1")],
]);

for (const sheet of workbook.worksheets.items) {
  const used = sheet.getUsedRange(true);
  const totalCols = Math.max(1, used.columnCount ?? 8);
  const totalRows = Math.max(1, used.rowCount ?? 30);
  const safe = sheet.name.replace(/[\\/:*?"<>|]/g, "_");
  const topCols = Math.min(totalCols, 18);
  const topRows = Math.min(totalRows, 35);
  const preview = await workbook.render({ sheetName: sheet.name, range: `A1:${colLetter(topCols)}${topRows}`, scale: 1, format: "png" });
  await fs.writeFile(path.join(PREVIEWS, `${safe}.png`), new Uint8Array(await preview.arrayBuffer()));

  const rowSegments = [[1, topRows]];
  if (totalRows > 35) rowSegments.push([Math.max(4, totalRows - 30), totalRows]);
  const specialRow = specialPreviewRows.get(sheet.name);
  if (specialRow != null) rowSegments.push([Math.max(4, specialRow - 4), Math.min(totalRows, specialRow + 26)]);
  for (let colStart = 1; colStart <= totalCols; colStart += 18) {
    const colEnd = Math.min(totalCols, colStart + 17);
    for (const [rowStart, rowEnd] of rowSegments) {
      const range = `${colLetter(colStart)}${rowStart}:${colLetter(colEnd)}${rowEnd}`;
      const tile = await workbook.render({ sheetName: sheet.name, range, scale: 1, format: "png" });
      const suffix = `${colLetter(colStart)}-${colLetter(colEnd)}_${rowStart}-${rowEnd}`;
      await fs.writeFile(path.join(PREVIEWS, `${safe}__${suffix}.png`), new Uint8Array(await tile.arrayBuffer()));
    }
  }
}

const output = await SpreadsheetFile.exportXlsx(workbook);
await output.save(FINAL);
console.log(JSON.stringify({ final: FINAL, sheets: workbook.worksheets.items.map((s) => s.name), formulaScan: errors.ndjson }));
