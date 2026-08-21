import fs from "node:fs/promises";
import path from "node:path";
import { SpreadsheetFile, Workbook } from "/Users/feiyang/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/@oai/artifact-tool/dist/artifact_tool.mjs";

const fullDir = "/Users/feiyang/Desktop/实证研究/非GML动态LCT实证结果";
const keyDir = "/Users/feiyang/Desktop/实证研究/非GML动态LCT_重点城市代理结果";
const outputPath = path.join(fullDir, "非GML动态LCT与重点城市_最终核验版.xlsx");
const renderDir = path.join(fullDir, "最终工作簿渲染核验");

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
  if (value === "" || value === ".") return null;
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

function matrixFromRecords(rows, headers) {
  return [headers, ...rows.map((row) => headers.map((h) => row[h] ?? null))];
}

function selectColumns(matrix, headers) {
  const sourceHeader = matrix[0];
  const indexes = headers.map((h) => {
    const i = sourceHeader.indexOf(h);
    if (i < 0) throw new Error(`缺少字段：${h}`);
    return i;
  });
  return [headers, ...matrix.slice(1).map((row) => indexes.map((i) => row[i] ?? null))];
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

function integerHeader(label) {
  return /^(Year|N|cities|城市数|year_min|year_max|zero_n|group_code|policy_year|city_count|rank|bh_rank|bh_m|pilot_carrier|pilot_direct|in_panel)$/i.test(String(label));
}

function addTableSheet(wb, name, matrix, options = {}) {
  if (!matrix.length || !matrix[0].length) throw new Error(`${name}为空`);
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
  sheet.getRange(`A1:${endCol}1`).format.rowHeight = 42;
  sheet.freezePanes.freezeRows(1);

  const header = matrix[0];
  for (let j = 0; j < cols; j += 1) {
    const col = colName(j + 1);
    const label = String(header[j] ?? "");
    const sample = matrix.slice(1, Math.min(rows, 100)).map((r) => r[j]).filter((v) => v !== null && v !== undefined);
    const numeric = sample.length > 0 && sample.every((v) => typeof v === "number");
    if (numeric && rows > 1) {
      sheet.getRange(`${col}2:${col}${rows}`).format.numberFormat = integerHeader(label) ? "0" : "0.0000";
    }
    const maxText = Math.max(label.length, ...sample.slice(0, 50).map((v) => String(v).length));
    let width = numeric ? Math.min(Math.max(maxText + 2, 10), 15) : Math.min(Math.max(maxText + 2, 12), 32);
    if (/formula|timing|definition|controls|estimand|mapping|policy|说明|口径|含义|结论|风险|来源|备注/i.test(label)) width = 30;
    sheet.getRange(`${col}1:${col}${rows}`).format.columnWidth = width;
    if (width >= 26) sheet.getRange(`${col}1:${col}${rows}`).format.wrapText = true;
    if (/^(p|p_value|p_wild_exact|p_wild_webb|q_bh|ci_low|ci_high)$/i.test(label)) {
      sheet.getRange(`${col}2:${col}${rows}`).format.fill = palette.paleGold;
    }
  }
  if (options.highlightColumn) {
    const idx = header.indexOf(options.highlightColumn);
    if (idx >= 0 && rows > 1) sheet.getRange(`${colName(idx + 1)}2:${colName(idx + 1)}${rows}`).format.fill = palette.paleBlue;
  }
  if (options.autofitRows) sheet.getRange(`A1:${endCol}${rows}`).format.autofitRows();
  return sheet;
}

function addSummarySheet(wb, messages, table) {
  const sheet = wb.worksheets.add("结论摘要");
  sheet.showGridLines = false;
  const cols = table[0].length;
  const endCol = colName(cols);
  sheet.mergeCells(`A1:${endCol}1`);
  sheet.getRange("A1").values = [["非GML经济低碳转型与试验区承载城市代理：最终核验版"]];
  sheet.getRange(`A1:${endCol}1`).format = {
    fill: palette.navy,
    font: { bold: true, color: palette.white, size: 15 },
    horizontalAlignment: "center",
    verticalAlignment: "center",
  };
  sheet.getRange(`A1:${endCol}1`).format.rowHeight = 36;
  messages.forEach((message, i) => {
    const row = 3 + i;
    sheet.mergeCells(`A${row}:${endCol}${row}`);
    sheet.getRange(`A${row}`).values = [[message]];
    sheet.getRange(`A${row}:${endCol}${row}`).format = {
      fill: i === 0 ? palette.paleGold : (i === 1 ? palette.paleBlue : (i === 2 ? palette.paleGreen : palette.paleRed)),
      font: { bold: i === 0, color: palette.dark, size: 10 },
      wrapText: true,
      verticalAlignment: "center",
    };
    sheet.getRange(`A${row}:${endCol}${row}`).format.rowHeight = 38;
  });
  const start = 9;
  const padded = table.map((r) => [...r, ...Array(cols - r.length).fill(null)]);
  sheet.getRange(`A${start}:${endCol}${start + table.length - 1}`).values = padded;
  sheet.getRange(`A${start}:${endCol}${start + table.length - 1}`).format.borders = { preset: "all", style: "thin", color: palette.border };
  sheet.getRange(`A${start}:${endCol}${start}`).format = {
    fill: palette.blue,
    font: { bold: true, color: palette.white, size: 9 },
    horizontalAlignment: "center",
    verticalAlignment: "center",
    wrapText: true,
  };
  sheet.getRange(`A${start}:${endCol}${start}`).format.rowHeight = 42;
  for (let j = 0; j < cols; j += 1) {
    const col = colName(j + 1);
    const label = String(table[0][j] ?? "");
    const values = table.slice(1).map((r) => r[j]).filter((v) => v !== null && v !== undefined);
    const numeric = values.length > 0 && values.every((v) => typeof v === "number");
    if (numeric) sheet.getRange(`${col}${start + 1}:${col}${start + table.length - 1}`).format.numberFormat = integerHeader(label) ? "0" : "0.0000";
    sheet.getRange(`${col}${start}:${col}${start + table.length - 1}`).format.columnWidth = numeric ? 12 : (j === cols - 1 ? 32 : 20);
    if (!numeric) sheet.getRange(`${col}${start}:${col}${start + table.length - 1}`).format.wrapText = true;
  }
  sheet.freezePanes.freezeRows(start);
  return sheet;
}

const variables = await readCsv(path.join(fullDir, "非GML动态LCT_变量说明.csv"));
const audit = await readCsv(path.join(fullDir, "非GML动态LCT_指标审计_四位小数.csv"));
const allModels = await readCsv(path.join(fullDir, "非GML动态LCT_全部模型_四位小数.csv"));
const margins = await readCsv(path.join(fullDir, "非GML动态LCT_调节边际效应_四位小数.csv"));
const curves = await readCsv(path.join(fullDir, "LCEE_log1_3_5_GF边际效应曲线.csv"));
const panel = await readCsv(path.join(fullDir, "非GML动态LCT_测算与实证面板.csv"));
const mapping = await readCsv(path.join(keyDir, "试验区承载城市代理_样本映射.csv"));
const policyMapping = await readCsv(path.join(keyDir, "试验区政策对象与样本覆盖.csv"));
const keyGroups = await readCsv(path.join(keyDir, "重点城市分组回归_全部口径_四位小数.csv"));
const keyDiffs = await readCsv(path.join(keyDir, "重点城市正式组间检验_全部口径_四位小数.csv"));
const windows = await readCsv(path.join(keyDir, "重点城市样本窗口核验_四位小数.csv"));

const allRows = records(allModels);
const groupRows = records(keyGroups);
const diffRows = records(keyDiffs);

function fullResult(outcome, model, gfVersion = "GF_frozen4") {
  const effect = gfVersion === "GF_frozen4" ? (model === "main" ? "GF" : "GFxGFP") : (model === "main" ? "GF_noInvest" : "GFnoInv_GFP");
  const preferred = outcome.startsWith("LCT_CP")
    ? (gfVersion === "GF_frozen4" ? "M3_preferred_noGDP7" : "M3_noInvest_preferred_noGDP7")
    : (gfVersion === "GF_frozen4" ? "M3_preferred_full8" : "M3_noInvest_preferred_full8");
  const row = allRows.find((r) => r.outcome === outcome && r.gf_version === gfVersion && r.stage === "M3" && r.specification === preferred && r.model === model && r.effect === effect && r.role === "primary");
  if (!row) throw new Error(`找不到全样本结果：${outcome}/${model}/${gfVersion}`);
  return row;
}

function carrierResult(outcome, model, gfVersion = "frozen4") {
  const term = model === "M3" ? "GF" : "GFxGFP";
  const row = groupRows.find((r) => r.outcome === outcome && r.gf_version === gfVersion && r.group_definition === "carrier10" && r.group_code === 1 && r.model === model && r.term === term && r.role === "primary");
  if (!row) throw new Error(`找不到10城结果：${outcome}/${model}/${gfVersion}`);
  return row;
}

const summaryTable = [["范围", "指标", "效应", "系数", "常规p值", "wild p值", "BH q值", "N", "城市数", "结论"]];
for (const outcome of ["LCT_CP3_annlog", "LCT_CO2_3", "LCT_LCEE_log1", "LCT_LCEE_log3", "LCT_LCEE_log5"]) {
  for (const model of ["main", "moderation"]) {
    const r = fullResult(outcome, model);
    summaryTable.push(["全样本", outcome, model === "main" ? "GF" : "GF×GFP", r.b, r.p, null, r.q_bh, r.N, r.cities,
      outcome === "LCT_LCEE_log3" && model === "moderation" ? "中期正交互；P95边际仅10%附近" : "未形成稳定正向证据"]);
  }
}
for (const outcome of ["LCT_CP3_annlog", "LCT_CO2_3", "LCT_LCEE_log3"]) {
  for (const model of ["M3", "MOD3"]) {
    const r = carrierResult(outcome, model);
    summaryTable.push(["10城代理", outcome, model === "M3" ? "GF" : "GF×GFP", r.coefficient, r.p_value, r.p_wild_exact, r.q_bh, r.N, r.cities,
      outcome === "LCT_LCEE_log3" && model === "M3" ? "三年效率改善弱正向；精确wild仅10%附近" : "未发现正向稳健结果"]);
  }
}

const coreFullRows = allRows.filter((r) => r.role === "primary" && r.stage === "M3" && (
  (r.gf_version === "GF_frozen4" && ((r.model === "main" && r.effect === "GF") || (r.model === "moderation" && r.effect === "GFxGFP"))) ||
  (r.gf_version === "GF_noInvest_e001" && ((r.model === "main" && r.effect === "GF_noInvest") || (r.model === "moderation" && r.effect === "GFnoInv_GFP")))
));
const coreFull = matrixFromRecords(coreFullRows, allModels[0]);

const keyPrimaryRows = groupRows.filter((r) => r.role === "primary" && r.group_definition === "carrier10");
const keyPrimary = matrixFromRecords(keyPrimaryRows, keyGroups[0]);
const diffPrimaryRows = diffRows.filter((r) => r.role === "primary");
const diffPrimary = matrixFromRecords(diffPrimaryRows, keyDiffs[0]);
const direct5Rows = groupRows.filter((r) => r.role === "mapping_sensitivity" && r.group_definition === "direct5");
const direct5 = matrixFromRecords(direct5Rows, keyGroups[0]);

const mappingHeader = mapping[0];
const mappingRecords = records(mapping).sort((a, b) => (Number(b.pilot_carrier) - Number(a.pilot_carrier)) || (Number(b.pilot_direct) - Number(a.pilot_direct)) || String(a.city_id).localeCompare(String(b.city_id), "zh-CN"));
const mappingSorted = matrixFromRecords(mappingRecords, mappingHeader);

const panelSelected = selectColumns(panel, [
  "Provname", "Cityname", "Year", "LCEE", "CP", "RGDP", "CO2",
  "LCT_LCEE_d1", "LCT_LCEE_d3", "LCT_LCEE_d5",
  "LCT_LCEE_log1", "LCT_LCEE_log3", "LCT_LCEE_log5",
  "LCT_CP1_log", "LCT_CP3_annlog", "LCT_CO2_1", "LCT_CO2_3",
  "GF", "GFP", "GF_noInvest",
]);

const quality = [
  ["检查项", "核验结果", "论文含义"],
  ["底层时期", "2012—2023", "1/3/5年变化只保留具有真实终点的基期"],
  ["Cleaned覆盖", "3325条、282城；并非290城平衡面板", "各回归报告模型自身N与城市数"],
  ["LCEE源面板", "290城×12年=3480条；全部Status=Optimal", "动态变量先在完整源面板生成再合并"],
  ["LCEE一致性", "Cleaned的3325个LCEE与源EEP最大差为0", "不存在合并后数值漂移"],
  ["LCEE公式风险", "最终EEP未直接纳入beta_C；16条LCEE=1仍有beta_C>0", "只能称低碳约束效率改善"],
  ["beta_Y上限", "1418/3480条达到1，占40.75%", "LCEE变化不升格为唯一主LCT"],
  ["对数零值", "LCEE、CP及含碳敏感性分数均为正", "未使用平移因子，不因取log删样本"],
  ["GF主版本", "四指标冻结GF，含GreenInvest，epsilon=0.001", "noInvest仅为预设敏感性"],
  ["时序", "GF_t/GFP_t解释t到t+h的变化", "不存在把终点变量误配到基期"],
  ["重复运行", "全样本models、margins、panel均经Stata cf _all一致", "结果可重复"],
  ["重点城市名称", "国家级绿色金融改革创新试验区承载城市代理", "不是官方重点城市名单，不作DID解释"],
  ["小簇推断", "10城使用精确Rademacher；正式差异使用Webb wild", "常规聚类p值不能单独作为结论"],
  ["筛选规则", "没有按GF正显著筛选指标、窗口、GF版本或城市映射", "结果用于构念比较，不用于迎合假设"],
];

const wb = Workbook.create();
addSummarySheet(wb, [
  "主结论：没有任何预设连续动态LCT得到跨口径稳定的GF正向显著主效应；碳生产率与绝对减排均不显著。",
  "值得关注：全样本三年LCEE的GF×GFP为正但边际效应仅10%附近；10城代理中GF对三年LCEE改善为正，精确wild p=0.0850。",
  "解释边界：LCEE表示低碳约束效率状态改善；重点城市是试验区承载城市代理。两类结果均不能替代真实脱碳或DID政策因果证据。",
  "测度建议：三年年化碳生产率增长作为非GML主LCT；一年碳生产率、绝对减排和LCEE动态变化分别作时间尺度、结果维度与效率追赶证据。",
], summaryTable);
addTableSheet(wb, "变量说明", variables, { highlightColumn: "outcome", autofitRows: true });
addTableSheet(wb, "测算面板", panelSelected, { highlightColumn: "Year" });
addTableSheet(wb, "指标审计", audit, { highlightColumn: "outcome" });
addTableSheet(wb, "核心全样本", coreFull, { highlightColumn: "q_bh" });
addTableSheet(wb, "全部模型", allModels, { highlightColumn: "q_bh" });
addTableSheet(wb, "边际效应", margins, { highlightColumn: "p" });
addTableSheet(wb, "边际曲线", curves, { highlightColumn: "GFP" });
addTableSheet(wb, "城市映射", mappingSorted, { highlightColumn: "pilot_carrier" });
addTableSheet(wb, "政策对象", policyMapping, { highlightColumn: "policy_area", autofitRows: true });
addTableSheet(wb, "重点城市分组", keyPrimary, { highlightColumn: "p_wild_exact" });
addTableSheet(wb, "组间正式差异", diffPrimary, { highlightColumn: "p_wild_webb" });
addTableSheet(wb, "5城敏感性", direct5, { highlightColumn: "p_wild_exact" });
addTableSheet(wb, "样本窗口", windows, { highlightColumn: "outcome" });
addTableSheet(wb, "数据质量", quality, { highlightColumn: "检查项", autofitRows: true });

const errors = await wb.inspect({
  kind: "match",
  searchTerm: "#REF!|#DIV/0!|#VALUE!|#NAME\\?|#N/A",
  options: { useRegex: true, maxResults: 200 },
  maxChars: 12000,
});
const sheetInfo = await wb.inspect({ kind: "sheet", include: "id,name", maxChars: 12000 });
const keyRange = await wb.inspect({ kind: "table", range: "结论摘要!A1:J25", include: "values,formulas", tableMaxRows: 30, tableMaxCols: 12, maxChars: 16000 });
await fs.writeFile(path.join(renderDir, "工作簿核验.json"), JSON.stringify({ errors, sheetInfo, keyRange }, null, 2), "utf8");

const xlsx = await SpreadsheetFile.exportXlsx(wb);
await xlsx.save(outputPath);

const sheetNames = [
  "结论摘要", "变量说明", "测算面板", "指标审计", "核心全样本", "全部模型", "边际效应", "边际曲线",
  "城市映射", "政策对象", "重点城市分组", "组间正式差异", "5城敏感性", "样本窗口", "数据质量",
];
for (const sheetName of sheetNames) {
  const sheet = wb.worksheets.getItem(sheetName);
  const used = sheet.getUsedRange();
  const rows = Math.min(used.rowCount, 32);
  const cols = Math.min(used.columnCount, 18);
  const png = await wb.render({ sheetName, range: `A1:${colName(cols)}${rows}`, scale: 0.75, format: "png" });
  await fs.writeFile(path.join(renderDir, `${sheetName}.png`), new Uint8Array(await png.arrayBuffer()));
}

process.stdout.write(JSON.stringify({ outputPath, renderDir, sheets: sheetNames, errors }, null, 2));
