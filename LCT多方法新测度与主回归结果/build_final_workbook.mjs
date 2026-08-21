import fs from "node:fs/promises";
import path from "node:path";
import { SpreadsheetFile, Workbook } from "@oai/artifact-tool";

const project = "/Users/feiyang/Desktop/实证研究";
const cpDir = path.join(project, "实际碳生产率1_3_5年年化转型速度_实证结果");
const bodDir = path.join(project, "LCT探索性BoD相邻Malmquist结果");
const outDir = path.join(project, "LCT多方法新测度与主回归结果");
const renderDir = path.join(outDir, "rendered");
const outputPath = path.join(outDir, "LCT_实际碳生产率与BoD相邻Malmquist_最终核验版.xlsx");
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
      } else if (ch === '"') quoted = false;
      else field += ch;
    } else if (ch === '"') quoted = true;
    else if (ch === ",") {
      row.push(field);
      field = "";
    } else if (ch === "\n") {
      row.push(field.replace(/\r$/, ""));
      rows.push(row);
      row = [];
      field = "";
    } else field += ch;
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

function colName(n) {
  let out = "";
  for (let x = n; x > 0; x = Math.floor((x - 1) / 26)) {
    out = String.fromCharCode(65 + ((x - 1) % 26)) + out;
  }
  return out;
}

function selectColumns(matrix, headers) {
  const sourceHeader = matrix[0];
  const indexes = headers.map((h) => {
    const idx = sourceHeader.indexOf(h);
    if (idx < 0) throw new Error(`缺少字段：${h}`);
    return idx;
  });
  return [headers, ...matrix.slice(1).map((row) => indexes.map((idx) => row[idx] ?? null))];
}

const colors = {
  navy: "#17365D",
  blue: "#2F75B5",
  cyan: "#DDEBF7",
  gold: "#FFF2CC",
  green: "#E2F0D9",
  red: "#FCE4D6",
  white: "#FFFFFF",
  dark: "#1F2937",
  border: "#D9E2F3",
};

function integerColumn(label) {
  return /^(N|cities|Year|EndYear|year_min|year_max|horizon|source_N|source_cities|merged_N|merged_cities|rank|tests)$/i.test(String(label));
}

function addTableSheet(wb, name, matrix, note = "", options = {}) {
  if (!matrix.length || !matrix[0].length) throw new Error(`${name}为空`);
  const sheet = wb.worksheets.add(name);
  sheet.showGridLines = false;
  const cols = Math.max(...matrix.map((r) => r.length));
  const rows = matrix.length;
  const endCol = colName(cols);
  sheet.mergeCells(`A1:${endCol}1`);
  sheet.getRange("A1").values = [[name]];
  sheet.getRange(`A1:${endCol}1`).format = {
    fill: colors.navy,
    font: { bold: true, color: colors.white, size: 14 },
    horizontalAlignment: "center",
    verticalAlignment: "center",
  };
  sheet.getRange(`A1:${endCol}1`).format.rowHeight = 32;
  sheet.mergeCells(`A2:${endCol}2`);
  sheet.getRange("A2").values = [[note]];
  sheet.getRange(`A2:${endCol}2`).format = {
    fill: colors.cyan,
    font: { color: colors.dark, size: 9 },
    wrapText: true,
    verticalAlignment: "center",
  };
  sheet.getRange(`A2:${endCol}2`).format.rowHeight = 34;

  const padded = matrix.map((r) => [...r, ...Array(cols - r.length).fill(null)]);
  const start = 4;
  const finish = start + rows - 1;
  sheet.getRange(`A${start}:${endCol}${finish}`).values = padded;
  sheet.getRange(`A${start}:${endCol}${finish}`).format = {
    font: { size: 9, color: colors.dark },
    verticalAlignment: "center",
    borders: { preset: "all", style: "thin", color: colors.border },
  };
  sheet.getRange(`A${start}:${endCol}${start}`).format = {
    fill: colors.blue,
    font: { bold: true, color: colors.white, size: 9 },
    horizontalAlignment: "center",
    verticalAlignment: "center",
    wrapText: true,
  };
  sheet.getRange(`A${start}:${endCol}${start}`).format.rowHeight = 38;
  sheet.freezePanes.freezeRows(start);

  const header = matrix[0];
  for (let j = 0; j < cols; j += 1) {
    const col = colName(j + 1);
    const label = String(header[j] ?? "");
    const sample = matrix.slice(1, Math.min(rows, 100)).map((r) => r[j]).filter((v) => v !== null && v !== undefined);
    const numeric = sample.length > 0 && sample.every((v) => typeof v === "number");
    if (numeric && rows > 1) {
      sheet.getRange(`${col}${start + 1}:${col}${finish}`).format.numberFormat = integerColumn(label) ? "0" : "0.0000";
    }
    let width = numeric ? 13 : Math.min(Math.max(label.length + 3, 12), 28);
    if (/说明|含义|定义|结论|限制|来源|路径|transformation|indicator|outcome|model|sample|effect|term|support/i.test(label)) width = 24;
    sheet.getRange(`${col}${start}:${col}${finish}`).format.columnWidth = width;
    if (width >= 22) sheet.getRange(`${col}${start}:${col}${finish}`).format.wrapText = true;
    if (/^(p|pvalue|q_bh|p_value|ci_low|ci_high)$/i.test(label)) {
      sheet.getRange(`${col}${start + 1}:${col}${finish}`).format.fill = colors.gold;
    }
  }
  if (options.highlightColumn) {
    const idx = header.indexOf(options.highlightColumn);
    if (idx >= 0 && rows > 1) sheet.getRange(`${colName(idx + 1)}${start + 1}:${colName(idx + 1)}${finish}`).format.fill = colors.green;
  }
  if (options.autofitRows) sheet.getRange(`A${start}:${endCol}${finish}`).format.autofitRows();
  return { sheet, start, finish, header };
}

const cpAudit = await readCsv(path.join(cpDir, "指标审计_四位小数.csv"));
const cpModels = await readCsv(path.join(cpDir, "实际碳生产率1_3_5年年化转型速度_全部模型_四位小数.csv"));
const cpMargins = await readCsv(path.join(cpDir, "实际碳生产率1_3_5年年化转型速度_边际效应_四位小数.csv"));
const cpBH = await readCsv(path.join(cpDir, "实际碳生产率1_3_5年_BH校正_四位小数.csv"));
const cpPanelRaw = await readCsv(path.join(cpDir, "实际碳生产率1_3_5年年化转型速度_分析面板.csv"));
const bodAnnual = await readCsv(path.join(bodDir, "探索性BoD相邻Malmquist年度汇总.csv"));
const bodModels = await readCsv(path.join(bodDir, "探索性BoD回归结果_四位小数.csv"));
const bodMargins = await readCsv(path.join(bodDir, "探索性BoD调节边际效应_四位小数.csv"));
const bodTransform = await readCsv(path.join(bodDir, "指标变换与Winsor参数.csv"));
const bodBands = await readCsv(path.join(bodDir, "贡献界限说明.csv"));
const bodSample = await readCsv(path.join(bodDir, "样本与构念审计.csv"));
const bodWeights = await readCsv(path.join(bodDir, "权重非唯一性样本审计_四位小数.csv"));
const bodPanelRaw = await readCsv(path.join(bodDir, "探索性BoD相邻Malmquist_Stata合并.csv"));
const bodQuality = JSON.parse(await fs.readFile(path.join(bodDir, "探索性BoD测度质量报告.json"), "utf8"));

const cpPanel = selectColumns(cpPanelRaw, [
  "Provname", "Cityname", "Year", "RGDP", "CO2", "CP",
  "LCT_CP1", "LCT_CP3", "LCT_CP5", "GF", "GFP",
  "sample1", "sample3", "sample5", "sample_common123", "sample5_nonoverlap",
]);
const bodPanel = selectColumns(bodPanelRaw, [
  "Provname", "Cityname", "Year", "EndYear", "LCT_BoD_AM_explore",
  "LCT_BoD_AM_logpct_explore", "Greening_change_t_to_t1",
  "LCT_BoD_AM_logpct_sens1", "LCT_BoD_AM_logpct_sens2",
  "LCT_BoD_AM_reverse_logpct", "abs_main_reverse_diff",
]);

const variableMatrix = [
  ["变量", "定义", "方向/阈值", "角色", "时间口径", "主要限制"],
  ["CP", "实际GDP/CO₂", "越高表示单位碳排放创造的实际经济产出越高", "状态基础量", "2012—2023", "单要素指标，不含K/L/E"],
  ["LCT_CP1", "100×[ln(CP_t+1)-ln(CP_t)]", ">0改善，<0下降", "1年转型速度", "基期2012—2022", "年度波动较大"],
  ["LCT_CP3", "100/3×[ln(CP_t+3)-ln(CP_t)]", ">0改善，<0下降", "建议主LCT", "基期2012—2020", "滚动三年窗口存在重叠"],
  ["LCT_CP5", "100/5×[ln(CP_t+5)-ln(CP_t)]", ">0改善，<0下降", "时间尺度稳健性", "基期2012—2018", "有效时期更短；另报非重叠诊断"],
  ["BoD_AM", "结果导向低碳状态的相邻Fisher/Malmquist变化", ">1状态改善，<1倒退", "探索性补充", "基期2012—2021", "仅207城；三指标不足以复刻Gao等12指标"],
  ["100ln(BoD_AM)", "100×ln(BoD_AM)", ">0状态改善，<0倒退", "BoD回归主函数形式", "基期2012—2021", "绿化跳变明显影响波动"],
  ["GF", "冻结四指标绿色金融综合指数", "数值越高表示GF综合水平越高", "核心解释变量", "基期t", "含节能环保财政支出分项"],
  ["GFP", "窄口径TF-IDF绿色金融政策关注度", "数值越高表示政策文本关注更强", "调节变量", "基期t", "不等同政策执行强度"],
];

const qualityMatrix = [
  ["检查项", "核验值", "解释"],
  ["RGDP是否需补充", "不需要", "实际GDP源表296城×2012—2023完整，Cleaned全部3325键可匹配"],
  ["CO₂覆盖", "296城×2012—2023完整且为正", "与实际GDP源表键一一对应"],
  ["CP回归样本", "1年3044；3年2481；5年1917；均282城", "指标记录在基期t，不填补末端年份"],
  ["CP双重复跑", "通过", "源面板、分析面板、模型和边际效应均经Stata cf _all逐值一致"],
  ["BoD状态样本", `${bodQuality.sample.state_rows}条、${bodQuality.sample.state_cities}城、2012—2022`, "固定城市参考集与指标集"],
  ["BoD相邻变化", `${bodQuality.sample.adjacent_main_rows}条、基期2012—2021`, "GF_t/GFP_t解释t→t+1"],
  ["BoD LP最大不等式残差", bodQuality.lp_checks.max_inequality_violation, "低于1e-7验收阈值"],
  ["BoD主AM均值", bodQuality.pc_checks.main_mean, "大于1仅表示综合状态相邻改善"],
  ["BoD主AM>1比例", bodQuality.pc_checks.main_share_gt1, "不可把连续指数简单二值化后替代全部信息"],
  ["权重排序最大影响", bodQuality.lp_checks.reverse_lex_max_abs_PC_difference, "22条约1.06%的AM差异超过0.01；反向排序不改变回归结论"],
  ["绿化异常transition", 83, "占2070条4.01%；绿化变化与100ln(AM)相关约0.7431"],
  ["BoD双重复跑", "通过", "A/B模型、边际效应和权重审计经Stata cf _all一致"],
  ["构念重叠处理", "已排除GF/GFP/GTI/ADV/GTE/LCEE/PCR及八项控制", "避免因变量机械包含解释变量或机制变量"],
  ["Gao复刻边界", "只能称探索性结果导向BoD状态变化", "前两指标共享CO₂；缺少连续公共交通、垃圾清运、公园绿地等指标"],
];

const wb = Workbook.create();
const summary = wb.worksheets.add("结论摘要");
summary.showGridLines = false;
summary.mergeCells("A1:H1");
summary.getRange("A1").values = [["经济低碳转型多方法测度与GF/GFP主回归：最终核验版"]];
summary.getRange("A1:H1").format = {
  fill: colors.navy,
  font: { bold: true, color: colors.white, size: 15 },
  horizontalAlignment: "center",
  verticalAlignment: "center",
};
summary.getRange("A1:H1").format.rowHeight = 36;
const messages = [
  "现有实际GDP数据足够，无需另行提供RGDP；三年年化实际碳生产率增长最适合作为透明、无需城市能源数据的主LCT候选。",
  "实际碳生产率1/3/5年均未发现GF正向促进：GF为负且仅10%边缘，GF×GFP均不显著，P95政策关注下GF边际效应仍未转正。",
  "Gao启发的BoD-AM只能作探索性补充：207城三指标无法复刻五维十二指标，且83个绿化异常transition会明显放大AM波动。",
  "综合判断：本轮没有得到跨方法稳定的GF正向显著或政策关注度正向调节证据；不得按显著性选择窗口、权重或异常处理。",
];
for (let i = 0; i < messages.length; i += 1) {
  const row = 3 + i;
  summary.mergeCells(`A${row}:H${row}`);
  summary.getRange(`A${row}`).values = [[messages[i]]];
  summary.getRange(`A${row}:H${row}`).format = {
    fill: [colors.green, colors.gold, colors.red, colors.cyan][i],
    font: { bold: i === 0, color: colors.dark, size: 10 },
    wrapText: true,
    verticalAlignment: "center",
  };
  summary.getRange(`A${row}:H${row}`).format.rowHeight = 36;
}

const summaryHeaderRow = 9;
summary.getRange(`A${summaryHeaderRow}:H${summaryHeaderRow}`).values = [["方法", "口径", "GF系数", "GF p值", "GF×GFP系数", "交互p值", "N/城市", "判断"]];
summary.getRange(`A${summaryHeaderRow}:H${summaryHeaderRow}`).format = {
  fill: colors.blue,
  font: { bold: true, color: colors.white, size: 9 },
  horizontalAlignment: "center",
  verticalAlignment: "center",
};
summary.getRange(`A${summaryHeaderRow}:H${summaryHeaderRow}`).format.rowHeight = 30;

const cpRows = records(cpModels);
const bodRows = records(bodModels);
function cpRowIndex(h, model, effect) {
  const idx = cpRows.findIndex((r) => r.sample === "own" && Number(r.horizon) === h && r.model === model && r.effect === effect);
  if (idx < 0) throw new Error(`找不到CP结果 h=${h}/${model}/${effect}`);
  return 5 + idx;
}
function bodRowIndex(outcome, model, term) {
  const idx = bodRows.findIndex((r) => r.outcome === outcome && r.model === model && r.term === term);
  if (idx < 0) throw new Error(`找不到BoD结果 ${outcome}/${model}/${term}`);
  return 5 + idx;
}

const summarySpecs = [
  ["实际碳生产率", "1年年化对数增长", cpRowIndex(1, "main", "GF"), cpRowIndex(1, "moderation", "GFxGFP"), "CP"],
  ["实际碳生产率", "3年年化对数增长（建议主LCT）", cpRowIndex(3, "main", "GF"), cpRowIndex(3, "moderation", "GFxGFP"), "CP"],
  ["实际碳生产率", "5年年化对数增长", cpRowIndex(5, "main", "GF"), cpRowIndex(5, "moderation", "GFxGFP"), "CP"],
  ["探索性BoD-AM", "主贡献约束，100×ln(AM)", bodRowIndex("LCT_BoD_AM_logpct_explore", "GF_main_full", "GF"), bodRowIndex("LCT_BoD_AM_logpct_explore", "GFxGFP_full", "c.GF#c.GFP"), "BOD"],
  ["探索性BoD-AM", "贡献约束敏感性1", bodRowIndex("LCT_BoD_AM_logpct_sens1", "GF_main_full", "GF"), bodRowIndex("LCT_BoD_AM_logpct_sens1", "GFxGFP_full", "c.GF#c.GFP"), "BOD"],
  ["探索性BoD-AM", "贡献约束敏感性2", bodRowIndex("LCT_BoD_AM_logpct_sens2", "GF_main_full", "GF"), bodRowIndex("LCT_BoD_AM_logpct_sens2", "GFxGFP_full", "c.GF#c.GFP"), "BOD"],
  ["探索性BoD-AM", "反向lex权重顺序", bodRowIndex("LCT_BoD_AM_reverse_logpct", "GF_main_full", "GF"), bodRowIndex("LCT_BoD_AM_reverse_logpct", "GFxGFP_full", "c.GF#c.GFP"), "BOD"],
  ["BoD质量诊断", "剔除绿化跳变>10个百分点的83期", bodRowIndex("LCT_BoD_AM_logpct_explore", "GF_nojump10", "GF"), bodRowIndex("LCT_BoD_AM_logpct_explore", "GFxGFP_nojump10", "c.GF#c.GFP"), "BOD"],
];
for (let i = 0; i < summarySpecs.length; i += 1) {
  const row = summaryHeaderRow + 1 + i;
  const [method, spec] = summarySpecs[i];
  summary.getRange(`A${row}:B${row}`).values = [[method, spec]];
}
const summaryEnd = summaryHeaderRow + summarySpecs.length;
summary.getRange(`A${summaryHeaderRow}:H${summaryEnd}`).format.borders = { preset: "all", style: "thin", color: colors.border };
summary.getRange(`C${summaryHeaderRow + 1}:F${summaryEnd}`).format.numberFormat = "0.0000";
summary.getRange(`A${summaryHeaderRow}:A${summaryEnd}`).format.columnWidth = 18;
summary.getRange(`B${summaryHeaderRow}:B${summaryEnd}`).format.columnWidth = 31;
summary.getRange(`C${summaryHeaderRow}:F${summaryEnd}`).format.columnWidth = 13;
summary.getRange(`G${summaryHeaderRow}:G${summaryEnd}`).format.columnWidth = 13;
summary.getRange(`H${summaryHeaderRow}:H${summaryEnd}`).format.columnWidth = 22;
summary.getRange(`A${summaryHeaderRow + 1}:H${summaryEnd}`).format.wrapText = true;
summary.freezePanes.freezeRows(summaryHeaderRow);

const variableSheet = addTableSheet(wb, "变量说明", variableMatrix, "所有动态指标均记录在基期t；GF_t/GFP_t解释随后t→t+h的状态变化。", { highlightColumn: "角色", autofitRows: true });
variableSheet.sheet.getRange("B4:F12").format.columnWidth = 28;
addTableSheet(wb, "CP指标审计", cpAudit, "实际GDP和CO₂完整源表先生成1/3/5年指标，再按基期合并Cleaned。", { highlightColumn: "horizon" });
addTableSheet(wb, "CP回归结果", cpModels, "完整八项控制、城市固定效应、基期年份固定效应、城市聚类标准误；own为各窗口自身样本。", { highlightColumn: "p" });
addTableSheet(wb, "CP边际效应", cpMargins, "调节模型在GFP实际支持点0/P75/P90/P95报告GF边际效应。", { highlightColumn: "p" });
addTableSheet(wb, "CP多重检验", cpBH, "GF主效应与GF×GFP分别在预设1/3/5年家族内进行BH校正。", { highlightColumn: "q_bh" });
addTableSheet(wb, "CP测度数据", cpPanel, "精选字段；完整分析面板仍保存在原结果目录CSV/DTA。", { highlightColumn: "LCT_CP3" });
addTableSheet(wb, "BoD年度汇总", bodAnnual, "主口径及两组预设贡献约束的年度分布；AM>1表示相邻综合状态改善。", { highlightColumn: "mean" });
addTableSheet(wb, "BoD回归结果", bodModels, "主函数形式为100×ln(AM)；质量诊断排除绿化跳变>10个百分点的83期，不作为主规格。", { highlightColumn: "pvalue" });
addTableSheet(wb, "BoD边际效应", bodMargins, "不存在支持范围内GF转为正向显著的证据。", { highlightColumn: "pvalue" });
addTableSheet(wb, "BoD测度数据", bodPanel, "207城×10个相邻期；含贡献约束和权重排序敏感性。", { highlightColumn: "LCT_BoD_AM_logpct_explore" });
const transformSheet = addTableSheet(wb, "BoD指标变换", bodTransform, "三指标均使用全期pooled P1/P99 Winsor并除以全期中位数，不逐年min-max。", { highlightColumn: "indicator", autofitRows: true });
transformSheet.sheet.getRange("J4:J7").format.columnWidth = 34;
const bandSheet = addTableSheet(wb, "BoD贡献约束", bodBands, "主参数L=0.20/U=0.80；因三份额和为1且其余两项各≥20%，实际单项有效上限为60%。", { highlightColumn: "role", autofitRows: true });
bandSheet.sheet.getRange("F4:F7").format.columnWidth = 28;
const sampleSheet = addTableSheet(wb, "BoD样本审计", bodSample, "无2023年绿化数据，不外推、不插补。", { highlightColumn: "item" });
sampleSheet.sheet.getRange("A4:A11").format.columnWidth = 48;
sampleSheet.sheet.getRange("B4:B11").format.columnWidth = 18;
const weightSheet = addTableSheet(wb, "BoD权重审计", bodWeights, "反向lexicographic排序用于识别权重多解对AM的影响。", { highlightColumn: "value" });
weightSheet.sheet.getRange("A4:A9").format.columnWidth = 48;
weightSheet.sheet.getRange("B4:B9").format.columnWidth = 18;
const qualitySheet = addTableSheet(wb, "数据质量", qualityMatrix, "结论必须同时参考构念、覆盖、时序、重复运行和异常诊断。", { highlightColumn: "检查项", autofitRows: true });
qualitySheet.sheet.getRange("A4:A18").format.columnWidth = 23;
qualitySheet.sheet.getRange("B4:B18").format.columnWidth = 30;
qualitySheet.sheet.getRange("C4:C18").format.columnWidth = 42;

// 所有被引用工作表均已创建后再写摘要公式，避免跨表引用失去sheetId。
for (let i = 0; i < summarySpecs.length; i += 1) {
  const row = summaryHeaderRow + 1 + i;
  const [, , gfRow, intRow, source] = summarySpecs[i];
  if (source === "CP") {
    summary.getRange(`C${row}`).formulas = [[`='CP回归结果'!G${gfRow}`]];
    summary.getRange(`D${row}`).formulas = [[`='CP回归结果'!J${gfRow}`]];
    summary.getRange(`E${row}`).formulas = [[`='CP回归结果'!G${intRow}`]];
    summary.getRange(`F${row}`).formulas = [[`='CP回归结果'!J${intRow}`]];
    summary.getRange(`G${row}`).formulas = [[`='CP回归结果'!M${gfRow}&"/"&'CP回归结果'!N${gfRow}`]];
  } else {
    summary.getRange(`C${row}`).formulas = [[`='BoD回归结果'!E${gfRow}`]];
    summary.getRange(`D${row}`).formulas = [[`='BoD回归结果'!G${gfRow}`]];
    summary.getRange(`E${row}`).formulas = [[`='BoD回归结果'!E${intRow}`]];
    summary.getRange(`F${row}`).formulas = [[`='BoD回归结果'!G${intRow}`]];
    summary.getRange(`G${row}`).formulas = [[`='BoD回归结果'!J${gfRow}&"/"&'BoD回归结果'!K${gfRow}`]];
  }
  summary.getRange(`H${row}`).formulas = [[`=IF(AND(C${row}>0,D${row}<0.05),"GF正向5%显著",IF(AND(E${row}>0,F${row}<0.05),"交互正向5%显著",IF(D${row}<0.1,"GF仅10%边缘","无正向稳健证据")))`]];
}

const errorScan = await wb.inspect({
  kind: "match",
  searchTerm: "#REF!|#DIV/0!|#VALUE!|#NAME\\?|#N/A",
  options: { useRegex: true, maxResults: 200 },
  maxChars: 12000,
});
const sheets = await wb.inspect({ kind: "sheet", include: "id,name", maxChars: 12000 });
const summaryInspect = await wb.inspect({
  kind: "table",
  range: `结论摘要!A1:H${summaryEnd}`,
  include: "values,formulas",
  tableMaxRows: 30,
  tableMaxCols: 10,
  maxChars: 18000,
});
await fs.writeFile(path.join(renderDir, "工作簿核验.json"), JSON.stringify({ errorScan, sheets, summaryInspect }, null, 2), "utf8");

const xlsx = await SpreadsheetFile.exportXlsx(wb);
await xlsx.save(outputPath);

const renderRanges = {
  "结论摘要": `A1:H${summaryEnd}`,
  "变量说明": "A1:F14",
  "CP指标审计": "A1:L9",
  "CP回归结果": "A1:Q24",
  "CP边际效应": "A1:M24",
  "CP多重检验": "A1:G12",
  "CP测度数据": "A1:P24",
  "BoD年度汇总": "A1:H24",
  "BoD回归结果": "A1:O28",
  "BoD边际效应": "A1:M28",
  "BoD测度数据": "A1:K24",
  "BoD指标变换": "A1:J10",
  "BoD贡献约束": "A1:F10",
  "BoD样本审计": "A1:B12",
  "BoD权重审计": "A1:B12",
  "数据质量": "A1:C20",
};
for (const [sheetName, range] of Object.entries(renderRanges)) {
  const png = await wb.render({ sheetName, range, scale: 0.8, format: "png" });
  await fs.writeFile(path.join(renderDir, `${sheetName}.png`), new Uint8Array(await png.arrayBuffer()));
}

process.stdout.write(JSON.stringify({ outputPath, renderDir, sheetCount: Object.keys(renderRanges).length, errorScan }, null, 2));
