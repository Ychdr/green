import fs from "node:fs/promises";
import path from "node:path";
import { SpreadsheetFile, Workbook } from "/Users/feiyang/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/@oai/artifact-tool/dist/artifact_tool.mjs";

const root = "/Users/feiyang/Desktop/实证研究";
const outDir = path.join(root, "LCT多口径重构与回归结果");
const renderDir = path.join(outDir, "工作簿渲染核验");
const outputPath = path.join(outDir, "多口径LCT测度与回归_最终核验版.xlsx");

await fs.mkdir(renderDir, { recursive: true });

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

async function readCsv(name) {
  const text = await fs.readFile(path.join(outDir, name), "utf8");
  const raw = parseCsv(text.replace(/^\uFEFF/, ""));
  return raw.map((row) => row.map(coerce));
}

function records(matrix) {
  const [header, ...body] = matrix;
  return body.map((row) => Object.fromEntries(header.map((h, i) => [h, row[i] ?? null])));
}

function colName(n) {
  let out = "";
  let x = n;
  while (x > 0) {
    x -= 1;
    out = String.fromCharCode(65 + (x % 26)) + out;
    x = Math.floor(x / 26);
  }
  return out;
}

const palette = {
  navy: "#17365D",
  blue: "#1F4E78",
  teal: "#2F75B5",
  lightBlue: "#D9EAF7",
  paleBlue: "#EEF5FB",
  gold: "#F4B183",
  paleGold: "#FFF2CC",
  gray: "#E7E6E6",
  lightGray: "#F3F5F7",
  dark: "#1F2937",
  white: "#FFFFFF",
  green: "#E2F0D9",
  red: "#FCE4D6",
};

const wb = Workbook.create();

function addMatrixSheet(name, matrix, options = {}) {
  const sheet = wb.worksheets.add(name);
  sheet.showGridLines = false;
  const rows = matrix.length;
  const cols = Math.max(...matrix.map((r) => r.length));
  const padded = matrix.map((r) => [...r, ...Array(cols - r.length).fill(null)]);
  const used = sheet.getRange(`A1:${colName(cols)}${rows}`);
  used.values = padded;
  used.format = {
    font: { size: 10, color: palette.dark },
    verticalAlignment: "center",
  };
  used.format.borders = { preset: "all", style: "thin", color: "#D9E2F3" };
  if (options.header !== false) {
    const header = sheet.getRange(`A1:${colName(cols)}1`);
    header.format = {
      fill: palette.blue,
      font: { bold: true, color: palette.white, size: 10 },
      horizontalAlignment: "center",
      verticalAlignment: "center",
      wrapText: true,
    };
    header.format.rowHeight = 40;
    sheet.freezePanes.freezeRows(1);
  }
  used.format.autofitColumns();
  used.format.autofitRows();
  if (options.wrapColumns) {
    for (const c of options.wrapColumns) {
      sheet.getRange(`${c}1:${c}${rows}`).format.wrapText = true;
      sheet.getRange(`${c}1:${c}${rows}`).format.columnWidth = options.wrapWidth ?? 28;
    }
  }
  if (options.numericColumns) {
    for (const c of options.numericColumns) {
      if (rows > 1) sheet.getRange(`${c}2:${c}${rows}`).format.numberFormat = "0.0000";
      sheet.getRange(`${c}1:${c}${rows}`).format.columnWidth = 12;
    }
  }
  if (options.integerColumns) {
    for (const c of options.integerColumns) {
      if (rows > 1) sheet.getRange(`${c}2:${c}${rows}`).format.numberFormat = "0";
      sheet.getRange(`${c}1:${c}${rows}`).format.columnWidth = 9;
    }
  }
  used.format.autofitRows();
  if (options.header !== false) sheet.getRange(`A1:${colName(cols)}1`).format.rowHeight = 40;
  return sheet;
}

const regression = await readCsv("回归结果_四位小数.csv");
const regressionRows = records(regression);
const bh = await readCsv("BH核心检验_四位小数.csv");
const margins = await readCsv("调节边际效应_四位小数.csv");
const mundlak = await readCsv("Mundlak_CRE_四位小数.csv");
const variation = await readCsv("LCT截面时序变异分解.csv");
const annual = await readCsv("指标年度汇总_四位小数.csv");
const checks = await readCsv("数据与样本核验_四位小数.csv");
const coverage = await readCsv("城市数据库字段覆盖审计.csv");
const variables = await readCsv("LCT变量说明.csv");
const gdpCompare = await readCsv("实际GDP数据版本比较.csv");
const timing = await readCsv("基期终点时序恒等核验_四位小数.csv");
const quality = JSON.parse(await fs.readFile(path.join(outDir, "LCT测度质量报告.json"), "utf8"));

const labels = {
  LCT_state: "实值碳生产率状态",
  LCT_progress1: "1年碳生产率进程",
  LCT_progress3: "3年碳生产率进程（动态主口径）",
  LCT_progress5: "5年碳生产率进程",
  LCT_Tapio3_favorable: "3年有利脱钩",
  LCT_AD3: "3年绝对脱钩",
  LCT_GML_f1: "径向GML（基期对齐）",
  LCT_SBM_f1: "SBM-GML（基期对齐）",
  LCT_CEP_state: "碳—能源联合生产率状态",
  LCT_CEP_progress3: "碳—能源联合生产率3年进程",
  LCT_power_state_raw: "原始用电生产率状态",
  LCT_power_progress1_raw: "原始用电生产率1年进程",
  LCT_state_oldGDP: "旧实际GDP版状态",
  LCT_state_chainGDP: "链式实际GDP版状态",
  LCT_state_nominal: "名义GDP版状态（价格诊断）",
  LCT_progress1_oldGDP: "旧实际GDP版1年进程",
  LCT_progress3_oldGDP: "旧实际GDP版3年进程",
  LCT_progress5_oldGDP: "旧实际GDP版5年进程",
  LCT_progress1_chainGDP: "链式GDP版1年进程",
  LCT_progress3_chainGDP: "链式GDP版3年进程",
  LCT_progress5_chainGDP: "链式GDP版5年进程",
  LCT_progress1_nominal: "名义GDP版1年进程",
  LCT_progress3_nominal: "名义GDP版3年进程",
  LCT_progress5_nominal: "名义GDP版5年进程",
};

function pick(outcome, model, role) {
  return regressionRows.find((r) => r.analysis_set === "model_specific" && r.outcome === outcome && r.model === model && r.effect_role === role);
}

const coreOrder = [
  "LCT_state",
  "LCT_progress1",
  "LCT_progress3",
  "LCT_progress5",
  "LCT_Tapio3_favorable",
  "LCT_AD3",
  "LCT_GML_f1",
  "LCT_SBM_f1",
  "LCT_CEP_state",
  "LCT_CEP_progress3",
  "LCT_power_state_raw",
  "LCT_power_progress1_raw",
];

const coreTable = [[
  "类别", "变量", "中文含义", "GF系数", "GF p值", "GF BH q值",
  "GF×GFP系数", "交互p值", "交互BH q值", "N", "城市数", "判断"
]];
for (const outcome of coreOrder) {
  const a = pick(outcome, "M3", "GF_main");
  const b = pick(outcome, "MOD3", "GFxGFP");
  if (!a || !b) continue;
  let judgment = "未发现稳健正向关系";
  if (outcome === "LCT_GML_f1") judgment = "GF为负且BH校正后显著；仅作条件相关解释";
  if (outcome === "LCT_SBM_f1") judgment = "GF为负、10%水平边际显著";
  if (outcome === "LCT_CEP_state") judgment = "交互项通过BH；但P95边际效应仅10%水平显著";
  if (outcome.includes("power")) judgment = "原始覆盖有限，仅作补充";
  coreTable.push([
    a.family, outcome, labels[outcome] ?? outcome,
    a.coefficient, a.p_value, a.p_bh,
    b.coefficient, b.p_value, b.p_bh,
    a.N, a.cities, judgment,
  ]);
}

const summary = wb.worksheets.add("核心结论");
summary.showGridLines = false;
summary.mergeCells("A1:L1");
summary.getRange("A1").values = [["经济低碳转型（LCT）多口径重构与GF/GFP实证结果"]];
summary.getRange("A1:L1").format = {
  fill: palette.navy,
  font: { bold: true, color: palette.white, size: 16 },
  horizontalAlignment: "center",
  verticalAlignment: "center",
};
summary.getRange("A1:L1").format.rowHeight = 34;
summary.mergeCells("A3:L3");
summary.getRange("A3").values = [["结论：主实值状态、1/3/5年进程、Tapio与绝对脱钩均未显示稳定的正向GF效应；GML为负且显著，不能解释为政策导致转型倒退。"]];
summary.getRange("A3:L3").format = { fill: palette.paleGold, font: { bold: true, color: palette.dark }, wrapText: true };
summary.mergeCells("A4:L4");
summary.getRange("A4").values = [["调节：主状态与主进程的GF×GFP不显著；仅碳—能源联合生产率状态的交互项通过BH校正，但实际支持点的GF边际效应在5%水平仍不显著。"]];
summary.getRange("A4:L4").format = { fill: palette.lightBlue, font: { color: palette.dark }, wrapText: true };
summary.mergeCells("A5:L5");
summary.getRange("A5").values = [["论文取舍：保留LCT作为‘状态—进程—生产前沿’的边界证据；不得按符号或显著性挑选名义GDP、用电或联合生产率口径。GF包含GreenInvest，GFP仅代表政策关注度。"]];
summary.getRange("A5:L5").format = { fill: palette.paleBlue, font: { color: palette.dark }, wrapText: true };
summary.getRange("A3:L5").format.rowHeight = 32;

summary.getRange(`A7:L${6 + coreTable.length}`).values = coreTable;
summary.getRange("A7:L7").format = {
  fill: palette.blue,
  font: { bold: true, color: palette.white },
  horizontalAlignment: "center",
  verticalAlignment: "center",
  wrapText: true,
};
summary.getRange(`A7:L${6 + coreTable.length}`).format.borders = { preset: "all", style: "thin", color: "#D9E2F3" };
summary.getRange(`D8:I${6 + coreTable.length}`).format.numberFormat = "0.0000";
summary.getRange(`J8:K${6 + coreTable.length}`).format.numberFormat = "0";
summary.getRange(`C8:C${6 + coreTable.length}`).format.wrapText = true;
summary.getRange(`L8:L${6 + coreTable.length}`).format.wrapText = true;
summary.getRange("A:A").format.columnWidth = 12;
summary.getRange("B:B").format.columnWidth = 23;
summary.getRange("C:C").format.columnWidth = 26;
summary.getRange("D:I").format.columnWidth = 12;
summary.getRange("J:K").format.columnWidth = 9;
summary.getRange("L:L").format.columnWidth = 32;
summary.getRange(`A7:L${6 + coreTable.length}`).format.autofitRows();
summary.getRange("A7:L7").format.rowHeight = 40;
summary.freezePanes.freezeRows(7);

const mainHeaders = ["family", "outcome", "中文含义", "model", "term", "coefficient", "std_error", "p_value", "ci_low", "ci_high", "p_bh", "N", "cities", "r2_within", "sample_definition"];
const mainMatrix = [mainHeaders];
for (const o of coreOrder) {
  for (const [model, role] of [["M3", "GF_main"], ["MOD3", "GFxGFP"]]) {
    const r = pick(o, model, role);
    if (r) mainMatrix.push([r.family, r.outcome, labels[o] ?? o, r.model, r.term, r.coefficient, r.std_error, r.p_value, r.ci_low, r.ci_high, r.p_bh, r.N, r.cities, r.r2_within, r.sample_definition]);
  }
}
addMatrixSheet("主回归", mainMatrix, { numericColumns: ["F", "G", "H", "I", "J", "K", "N"], integerColumns: ["L", "M"], wrapColumns: ["C", "O"], wrapWidth: 25 });

const progOutcomes = coreOrder.filter((o) => !o.includes("power"));
const progHeaders = ["family", "outcome", "中文含义", "model", "controls", "coefficient", "std_error", "p_value", "ci_low", "ci_high", "N", "cities", "r2_within"];
const progMatrix = [progHeaders];
for (const o of progOutcomes) {
  for (const model of ["M1", "M2", "M3"]) {
    const r = pick(o, model, "GF_main");
    if (r) progMatrix.push([r.family, r.outcome, labels[o] ?? o, r.model, r.control_set, r.coefficient, r.std_error, r.p_value, r.ci_low, r.ci_high, r.N, r.cities, r.r2_within]);
  }
}
addMatrixSheet("模型递进", progMatrix, { numericColumns: ["F", "G", "H", "I", "J", "M"], integerColumns: ["K", "L"], wrapColumns: ["C"], wrapWidth: 25 });

const sensitivityOrder = [
  "LCT_state_oldGDP", "LCT_state_chainGDP", "LCT_state_nominal",
  "LCT_progress1_oldGDP", "LCT_progress3_oldGDP", "LCT_progress5_oldGDP",
  "LCT_progress1_chainGDP", "LCT_progress3_chainGDP", "LCT_progress5_chainGDP",
  "LCT_progress1_nominal", "LCT_progress3_nominal", "LCT_progress5_nominal",
];
const sensMatrix = [["outcome", "中文含义", "model", "term", "coefficient", "std_error", "p_value", "p_bh", "N", "cities", "解释边界"]];
for (const o of sensitivityOrder) {
  for (const [model, role] of [["M3", "GF_main"], ["MOD3", "GFxGFP"]]) {
    const r = pick(o, model, role);
    if (!r) continue;
    const note = o.includes("nominal") ? "含价格变化，不得升格为主口径" : o.includes("chain") ? "2017增速大量线性插值，仅作版本敏感性" : "旧实际GDP版本敏感性";
    sensMatrix.push([o, labels[o] ?? o, model, r.term, r.coefficient, r.std_error, r.p_value, r.p_bh, r.N, r.cities, note]);
  }
}
addMatrixSheet("GDP版本敏感性", sensMatrix, { numericColumns: ["E", "F", "G", "H"], integerColumns: ["I", "J"], wrapColumns: ["B", "K"], wrapWidth: 27 });

addMatrixSheet("BH校正", bh, { numericColumns: ["J", "K", "L", "M", "N", "Q", "AB"], integerColumns: ["O", "P", "R", "S", "Z", "AA"], wrapColumns: ["C", "V", "W"], wrapWidth: 24 });
addMatrixSheet("调节边际效应", margins, { numericColumns: ["E", "F", "G", "H", "I", "J"], integerColumns: ["K", "L"], wrapColumns: ["B"], wrapWidth: 25 });
addMatrixSheet("Mundlak截面时序", mundlak, { numericColumns: ["D", "E", "F", "G", "H", "K", "L", "M"], integerColumns: ["I", "J", "N", "O"], wrapColumns: ["A", "P"], wrapWidth: 25 });
addMatrixSheet("变异分解", variation, { numericColumns: ["F", "G", "H", "I", "J"], integerColumns: ["B", "C", "D", "E"], wrapColumns: ["A"], wrapWidth: 28 });
addMatrixSheet("年度汇总", annual, { numericColumns: ["F", "G", "H"], integerColumns: ["C", "D", "E"], wrapColumns: ["B"], wrapWidth: 28 });

const qualityMatrix = [["类别", "项目", "数值/说明", "解释"]];
for (const row of checks.slice(1)) qualityMatrix.push(["Stata核验", row[0], row[1], row[2]]);
for (const [key, value] of Object.entries(quality.checks)) {
  const shown = typeof value === "boolean" ? (value ? "是" : "否") : value;
  qualityMatrix.push(["测度核验", key, shown, "Python测度脚本自动核验"]);
}
for (const note of quality.important_data_notes) qualityMatrix.push(["重要数据说明", "", note, "不得静默替换"]);
for (const row of gdpCompare.slice(1)) qualityMatrix.push(["GDP版本比较", row[0], row[2], `N=${row[1]}；中位绝对相对差=${Number(row[3]).toFixed(4)}`]);
qualityMatrix.push(["模型设定", "固定效应与标准误", "城市固定效应+年份固定效应；城市聚类稳健标准误", "M1无控制；M2四项控制；M3冻结八项控制"]);
qualityMatrix.push(["控制变量风险", "Cleaned控制变量来源", "与城市数据库ARIMA填补（慎用）页一致", "下一阶段建议用原始/可核验数据重建控制变量后再确认因果表述"]);
qualityMatrix.push(["解释变量边界", "GF/GFP", "GF冻结四指标且含GreenInvest；GFP为政策关注度", "不能解释为纯市场指数或政策执行强度"]);
addMatrixSheet("数据质量", qualityMatrix, { numericColumns: ["C"], wrapColumns: ["B", "C", "D"], wrapWidth: 34 });

addMatrixSheet("字段覆盖", coverage, { numericColumns: ["D"], integerColumns: ["C", "E", "F", "G"], wrapColumns: ["A", "B"], wrapWidth: 28 });
addMatrixSheet("变量说明", variables, { wrapColumns: ["B", "C", "D", "E"], wrapWidth: 30 });
addMatrixSheet("时序恒等核验", timing, { numericColumns: ["D", "E", "F", "I", "J", "K", "L", "O", "P", "Q", "R", "S"], integerColumns: ["G", "H", "M", "N"], wrapColumns: ["C"], wrapWidth: 18 });
addMatrixSheet("完整回归", regression, { numericColumns: ["J", "K", "L", "M", "N", "Q", "AB"], integerColumns: ["O", "P", "R", "S", "Z", "AA"], wrapColumns: ["C", "V", "W"], wrapWidth: 23 });

const errorScan = await wb.inspect({
  kind: "match",
  searchTerm: "#REF!|#DIV/0!|#VALUE!|#NAME\\?|#N/A",
  options: { useRegex: true, maxResults: 100 },
  maxChars: 6000,
});
const sheetScan = await wb.inspect({ kind: "sheet", include: "id,name", maxChars: 6000 });
await fs.writeFile(path.join(outDir, "工作簿核验.json"), JSON.stringify({ errorScan, sheetScan }, null, 2), "utf8");

const xlsx = await SpreadsheetFile.exportXlsx(wb);
await xlsx.save(outputPath);

const renderRanges = {
  "核心结论": "A1:L20",
  "主回归": "A1:O25",
  "模型递进": "A1:M30",
  "GDP版本敏感性": "A1:K26",
  "BH校正": "A1:AF18",
  "调节边际效应": "A1:L24",
  "Mundlak截面时序": "A1:P14",
  "变异分解": "A1:J30",
  "年度汇总": "A1:H28",
  "数据质量": "A1:D38",
  "字段覆盖": "A1:G20",
  "变量说明": "A1:E15",
  "时序恒等核验": "A1:S20",
  "完整回归": "A1:AF16",
};
for (const [sheetName, range] of Object.entries(renderRanges)) {
  const png = await wb.render({ sheetName, range, scale: 0.9, format: "png" });
  await fs.writeFile(path.join(renderDir, `${sheetName}.png`), new Uint8Array(await png.arrayBuffer()));
}

process.stdout.write(JSON.stringify({ outputPath, renderDir, sheets: Object.keys(renderRanges), errorScan }, null, 2));
