import fs from "node:fs/promises";
import path from "node:path";
import { SpreadsheetFile, Workbook } from "/Users/feiyang/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/@oai/artifact-tool/dist/artifact_tool.mjs";

const measureRoot = "/Users/feiyang/Desktop/数据低碳转型/LCT高质量GML重测";
const measureDir = path.join(measureRoot, "结果");
const energyDir = path.join(measureRoot, "能源审计");
const regressionDir = "/Users/feiyang/Desktop/实证研究/LCT高质量GML_GF_GFP结果";
const renderRoot = "/Users/feiyang/Desktop/实证研究/LCT高质量GML_GF_GFP结果/最终工作簿渲染核验";
const measureOut = path.join(measureDir, "高质量GML测度_最终核验版.xlsx");
const regressionOut = path.join(regressionDir, "高质量GML回归_最终核验版.xlsx");

await fs.mkdir(renderRoot, { recursive: true });

function parseCsv(text) {
  const rows = [];
  let row = [];
  let field = "";
  let quoted = false;
  for (let i = 0; i < text.length; i += 1) {
    const ch = text[i];
    if (quoted) {
      if (ch === '"' && text[i + 1] === '"') {
        field += '"';
        i += 1;
      } else if (ch === '"') {
        quoted = false;
      } else {
        field += ch;
      }
    } else if (ch === '"') {
      quoted = true;
    } else if (ch === ",") {
      row.push(field);
      field = "";
    } else if (ch === "\n") {
      row.push(field.replace(/\r$/, ""));
      rows.push(row);
      row = [];
      field = "";
    } else {
      field += ch;
    }
  }
  if (field.length || row.length) {
    row.push(field.replace(/\r$/, ""));
    rows.push(row);
  }
  return rows.filter((r) => !(r.length === 1 && r[0] === ""));
}

function coerce(value) {
  if (value === "") return null;
  if (/^-?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?$/.test(value)) return Number(value);
  return value;
}

async function readCsv(file) {
  const text = (await fs.readFile(file, "utf8")).replace(/^\uFEFF/, "");
  return parseCsv(text).map((row) => row.map(coerce));
}

function records(matrix) {
  const [header, ...body] = matrix;
  return body.map((row) => Object.fromEntries(header.map((h, i) => [h, row[i] ?? null])));
}

function colName(n) {
  let out = "";
  for (let x = n; x > 0; x = Math.floor((x - 1) / 26)) {
    out = String.fromCharCode(65 + ((x - 1) % 26)) + out;
  }
  return out;
}

const palette = {
  navy: "#17365D",
  blue: "#1F4E78",
  teal: "#2F75B5",
  paleBlue: "#D9EAF7",
  paleGold: "#FFF2CC",
  paleGreen: "#E2F0D9",
  paleRed: "#FCE4D6",
  white: "#FFFFFF",
  dark: "#1F2937",
  border: "#D9E2F3",
};

function isIntegerHeader(header) {
  return /^(Year|N|cities|year_min|year_max|paired_N|NRows|NCities|.*Observed|.*Imputed|.*Abs50|.*Up100|bh_rank|bh_tests|result_id|passed|selected|in_.*|.*_present|.*_rows|.*_cities|.*_listed|有效LCT|城市数)$/i.test(String(header));
}

function addTableSheet(wb, name, matrix, options = {}) {
  const sheet = wb.worksheets.add(name);
  sheet.showGridLines = false;
  const rows = matrix.length;
  const cols = Math.max(...matrix.map((r) => r.length));
  const padded = matrix.map((r) => [...r, ...Array(cols - r.length).fill(null)]);
  const endCol = colName(cols);
  sheet.getRange(`A1:${endCol}${rows}`).values = padded;
  sheet.getRange(`A1:${endCol}${rows}`).format = {
    font: { size: 9, color: palette.dark },
    verticalAlignment: "center",
  };
  sheet.getRange(`A1:${endCol}${rows}`).format.borders = {
    preset: "all", style: "thin", color: palette.border,
  };
  sheet.getRange(`A1:${endCol}1`).format = {
    fill: palette.blue,
    font: { bold: true, color: palette.white, size: 9 },
    horizontalAlignment: "center",
    verticalAlignment: "center",
    wrapText: true,
  };
  sheet.getRange(`A1:${endCol}1`).format.rowHeight = 40;
  sheet.freezePanes.freezeRows(1);

  const header = matrix[0];
  for (let j = 0; j < cols; j += 1) {
    const col = colName(j + 1);
    const label = String(header[j] ?? "");
    const sample = matrix.slice(1, Math.min(rows, 80)).map((r) => r[j]).filter((v) => v !== null && v !== undefined);
    const numeric = sample.length > 0 && sample.every((v) => typeof v === "number");
    if (numeric && rows > 1) {
      sheet.getRange(`${col}2:${col}${rows}`).format.numberFormat = isIntegerHeader(label) ? "0" : "0.0000";
    }
    const maxText = Math.max(label.length, ...sample.slice(0, 40).map((v) => String(v).length));
    let width = numeric ? Math.min(Math.max(maxText + 2, 10), 14) : Math.min(Math.max(maxText + 2, 12), 30);
    if (/note|definition|source|inputs|output|说明|口径|含义|样本|结论/i.test(label)) width = 28;
    sheet.getRange(`${col}1:${col}${rows}`).format.columnWidth = width;
    if (width >= 26) sheet.getRange(`${col}1:${col}${rows}`).format.wrapText = true;
  }
  if (options.highlightColumn) {
    const idx = header.indexOf(options.highlightColumn);
    if (idx >= 0 && rows > 1) {
      sheet.getRange(`${colName(idx + 1)}2:${colName(idx + 1)}${rows}`).format.fill = palette.paleBlue;
    }
  }
  return sheet;
}

function addSummarySheet(wb, title, messages, table, tableStart = 8) {
  const sheet = wb.worksheets.add("结论摘要");
  sheet.showGridLines = false;
  const cols = Math.max(8, table[0].length);
  const endCol = colName(cols);
  sheet.mergeCells(`A1:${endCol}1`);
  sheet.getRange("A1").values = [[title]];
  sheet.getRange(`A1:${endCol}1`).format = {
    fill: palette.navy,
    font: { bold: true, color: palette.white, size: 15 },
    horizontalAlignment: "center",
    verticalAlignment: "center",
  };
  sheet.getRange(`A1:${endCol}1`).format.rowHeight = 34;
  messages.forEach((message, i) => {
    const row = 3 + i;
    sheet.mergeCells(`A${row}:${endCol}${row}`);
    sheet.getRange(`A${row}`).values = [[message]];
    sheet.getRange(`A${row}:${endCol}${row}`).format = {
      fill: i === 0 ? palette.paleGold : (i === 1 ? palette.paleBlue : palette.paleGreen),
      font: { bold: i === 0, color: palette.dark, size: 10 },
      wrapText: true,
      verticalAlignment: "center",
    };
    sheet.getRange(`A${row}:${endCol}${row}`).format.rowHeight = 34;
  });
  const rows = table.length;
  const padded = table.map((r) => [...r, ...Array(cols - r.length).fill(null)]);
  sheet.getRange(`A${tableStart}:${endCol}${tableStart + rows - 1}`).values = padded;
  sheet.getRange(`A${tableStart}:${endCol}${tableStart + rows - 1}`).format.borders = {
    preset: "all", style: "thin", color: palette.border,
  };
  sheet.getRange(`A${tableStart}:${endCol}${tableStart}`).format = {
    fill: palette.blue,
    font: { bold: true, color: palette.white, size: 9 },
    horizontalAlignment: "center",
    verticalAlignment: "center",
    wrapText: true,
  };
  sheet.getRange(`A${tableStart}:${endCol}${tableStart}`).format.rowHeight = 40;
  for (let j = 0; j < cols; j += 1) {
    const col = colName(j + 1);
    const values = table.slice(1).map((r) => r[j]).filter((v) => v !== null && v !== undefined);
    const numeric = values.length > 0 && values.every((v) => typeof v === "number");
    if (numeric) sheet.getRange(`${col}${tableStart + 1}:${col}${tableStart + rows - 1}`).format.numberFormat = isIntegerHeader(table[0][j]) ? "0" : "0.0000";
    sheet.getRange(`${col}${tableStart}:${col}${tableStart + rows - 1}`).format.columnWidth = numeric ? 12 : (j === cols - 1 ? 31 : 20);
    if (!numeric) sheet.getRange(`${col}${tableStart}:${col}${tableStart + rows - 1}`).format.wrapText = true;
  }
  sheet.getRange(`A${tableStart}:${endCol}${tableStart + rows - 1}`).format.autofitRows();
  sheet.freezePanes.freezeRows(tableStart);
  return sheet;
}

async function verifyAndSave(wb, outputPath, renderDir, names) {
  await fs.mkdir(renderDir, { recursive: true });
  const errors = await wb.inspect({
    kind: "match",
    searchTerm: "#REF!|#DIV/0!|#VALUE!|#NAME\\?|#N/A",
    options: { useRegex: true, maxResults: 100 },
    maxChars: 6000,
  });
  const sheets = await wb.inspect({ kind: "sheet", include: "id,name", maxChars: 6000 });
  await fs.writeFile(path.join(renderDir, "工作簿核验.json"), JSON.stringify({ errors, sheets }, null, 2), "utf8");
  const xlsx = await SpreadsheetFile.exportXlsx(wb);
  await xlsx.save(outputPath);
  for (const sheetName of names) {
    const sheet = wb.worksheets.getItem(sheetName);
    const used = sheet.getUsedRange();
    const r = Math.min(used.rowCount, 32);
    const c = Math.min(used.columnCount, 18);
    const range = `A1:${colName(c)}${r}`;
    const png = await wb.render({ sheetName, range, scale: 0.75, format: "png" });
    await fs.writeFile(path.join(renderDir, `${sheetName}.png`), new Uint8Array(await png.arrayBuffer()));
  }
  return { outputPath, renderDir, sheetNames: names, errors };
}

// ------------------------------ 测度工作簿 ------------------------------
const measureSummary = await readCsv(path.join(measureDir, "口径汇总.csv"));
const measureRows = records(measureSummary);
const measureVars = await readCsv(path.join(measureDir, "变量说明.csv"));
const strictLct = await readCsv(path.join(measureDir, "LCT_高质量GML_严格样本_汇总.csv"));
const filledLct = await readCsv(path.join(measureDir, "LCT_高质量GML_填补样本_汇总.csv"));
const correlations = await readCsv(path.join(measureDir, "口径相关性.csv"));
const energyAnnual = await readCsv(path.join(energyDir, "年度质量汇总.csv"));
const break2017 = await readCsv(path.join(energyDir, "2017系统断点核查.csv"));

const measureCore = [
  "GML_FEC_CRS", "SBM_FEC_CRS", "GML_3E_CRS",
  "SBM_3E_CRS", "GML_3Epost_CRS", "SBM_3Epost_CRS",
];
const measureTable = [["口径", "样本", "有效LCT", "城市数", "年份", "均值", "几何均值", "中位数", "标准差", "LCT>1占比", "用途"]];
for (const variable of measureCore) {
  const r = measureRows.find((x) => x.sample === "strict" && x.variable === variable);
  if (!r) continue;
  const purpose = variable.includes("FEC") ? (variable === "GML_FEC_CRS" ? "主测度" : "方法稳健性") : (variable.includes("post") ? "断点后能源敏感性" : "三能源全窗敏感性");
  measureTable.push([variable, r.sample, r.N, r.cities, `${r.year_min}—${r.year_max}`, r.mean, r.geomean, r.median, r.sd, r.share_gt_1, purpose]);
}

const measureWb = Workbook.create();
addSummarySheet(
  measureWb,
  "经济低碳转型LCT：高质量GML多口径测度最终核验版",
  [
    "主口径采用Figshare城市终端能源2012—2021；273城严格样本、290城K/L填补样本。所有LP最优，最坏约束残差低于1.5×10⁻¹¹。",
    "用户电力—燃气—LPG数据只作敏感性：它不是城市总能源，并在2017年存在系统性断点；2022—2023年未进入测度。",
    "年份t的端点LCT表示t−1→t；回归用_f1在t表示t→t+1。首年未人工设为1。SBM为加权非径向、非导向SBM-DDF-GML。",
  ],
  measureTable,
  8,
);
addTableSheet(measureWb, "口径汇总", measureSummary, { highlightColumn: "variable" });
addTableSheet(measureWb, "变量说明", measureVars, { highlightColumn: "variable" });
addTableSheet(measureWb, "严格LCT", strictLct, { highlightColumn: "Year" });
addTableSheet(measureWb, "填补LCT", filledLct, { highlightColumn: "Year" });
addTableSheet(measureWb, "口径相关性", correlations, { highlightColumn: "paired_N" });
addTableSheet(measureWb, "能源年度质量", energyAnnual, { highlightColumn: "Year" });
addTableSheet(measureWb, "2017断点", break2017, { highlightColumn: "Cityname" });
const measureSaved = await verifyAndSave(
  measureWb,
  measureOut,
  path.join(renderRoot, "测度工作簿"),
  ["结论摘要", "口径汇总", "变量说明", "严格LCT", "填补LCT", "口径相关性", "能源年度质量", "2017断点"],
);

// ------------------------------ 回归工作簿 ------------------------------
const bh = await readCsv(path.join(regressionDir, "BH核心检验_四位小数.csv"));
const bhRows = records(bh);
const allReg = await readCsv(path.join(regressionDir, "回归结果_四位小数.csv"));
const margins = await readCsv(path.join(regressionDir, "调节边际效应_四位小数.csv"));
const desc = await readCsv(path.join(regressionDir, "指标描述与变异分解_四位小数.csv"));
const checks = await readCsv(path.join(regressionDir, "数据与样本核验_四位小数.csv"));
const whitelist = await readCsv(path.join(regressionDir, "变量白名单与口径可用性_四位小数.csv"));
const timing = await readCsv(path.join(regressionDir, "基期终点时序恒等核验_四位小数.csv"));

function findBh(gfVersion, method, effectRole) {
  return bhRows.find((r) => r.analysis_set === "model_specific" && r.gf_version === gfVersion && r.method === method && r.model === "M3" && r.effect_role === effectRole);
}

const regressionMethods = [
  "GML_FEC_CRS", "SBM_FEC_CRS", "GML_FEC_VRS", "SBM_FEC_VRS",
  "GML_3E_CRS", "SBM_3E_CRS", "GML_3Epost_CRS", "SBM_3Epost_CRS",
];
const regressionTable = [["GF版本", "LCT口径", "GF系数", "GF p值", "GF BH q值", "交互系数", "交互p值", "交互BH q值", "N", "城市数", "判断"]];
for (const gfVersion of ["frozen4", "noInvest3"]) {
  for (const method of regressionMethods) {
    const main = findBh(gfVersion, method, "GF_main");
    const interaction = findBh(gfVersion, method, "GFxGFP");
    if (!main || !interaction) continue;
    let judgment = "未发现稳健正向GF效应";
    if (gfVersion === "noInvest3" && method === "SBM_FEC_CRS") judgment = "正交互q=0.0924；仅10%探索性信号";
    else if (interaction.coefficient > 0 && interaction.p_value < 0.05) judgment = "正交互原始p<0.05，但BH后不显著";
    else if (main.coefficient < 0 && main.p_bh < 0.05) judgment = "GF负向条件相关；不得作因果解释";
    regressionTable.push([gfVersion, method, main.coefficient, main.p_value, main.p_bh, interaction.coefficient, interaction.p_value, interaction.p_bh, main.N, main.cities, judgment]);
  }
}

const regressionWb = Workbook.create();
addSummarySheet(
  regressionWb,
  "高质量GML下GF与GFP实证结果最终核验版（Stata/MP 18）",
  [
    "没有任何预设口径得到GF正向且统计显著的主效应；冻结四指标GF在两项核心FEC-CRS中为负且BH后5%显著，但2017年后和共同样本转为不显著。",
    "唯一通过BH 10%的正向核心信号为：剔除GreenInvest＋SBM_FEC_CRS的GF×GFP=0.1299，p=0.0462，q=0.0924；径向GML未验证。",
    "边际效应显示正交互主要缓和负向关系，P95处仍不是显著正值；因此不能写成稳定协同促进。所有结果均含城市/年份固定效应和城市聚类标准误。",
  ],
  regressionTable,
  8,
);
addTableSheet(regressionWb, "核心M3", bh, { highlightColumn: "p_bh" });
addTableSheet(regressionWb, "全部回归", allReg, { highlightColumn: "p_value" });
addTableSheet(regressionWb, "边际效应", margins, { highlightColumn: "p_value" });
addTableSheet(regressionWb, "描述与变异", desc, { highlightColumn: "outcome" });
addTableSheet(regressionWb, "样本核验", checks, { highlightColumn: "check" });
addTableSheet(regressionWb, "变量白名单", whitelist, { highlightColumn: "spec" });
addTableSheet(regressionWb, "时序恒等", timing, { highlightColumn: "spec" });
const regressionSaved = await verifyAndSave(
  regressionWb,
  regressionOut,
  path.join(renderRoot, "回归工作簿"),
  ["结论摘要", "核心M3", "全部回归", "边际效应", "描述与变异", "样本核验", "变量白名单", "时序恒等"],
);

process.stdout.write(JSON.stringify({ measureSaved, regressionSaved }, null, 2));
