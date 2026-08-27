import fs from "node:fs/promises";
import path from "node:path";
import { FileBlob, SpreadsheetFile, Workbook } from "@oai/artifact-tool";

const root = "/Users/feiyang/.codex/worktrees/7f46/实证研究/outputs/原LCEE能源累计动态LCT与全指数回归相关性_20260827";
const toolDir = path.join(root, "tools/workbook");
const renderDir = path.join(root, "rendered_20260827");
await fs.mkdir(renderDir, { recursive: true });
const data = JSON.parse(await fs.readFile(path.join(toolDir, "workbook_data.json"), "utf8"));

const workbook = Workbook.create();
const sheets = [
  ["结论摘要", "原LCEE能源累计动态LCT与全指数结论摘要", data.summary],
  ["正式核心回归", "正式口径GF与GF×GFP核心回归（四位小数）", data.formal_core],
  ["完整回归结果", "全部累计指数Stata完整回归结果", data.all_regression],
  ["正式相关性", "正式累计指数与原LCEE累计变化的相关性", data.corr_core],
  ["全部相关性", "全部累计指数与原LCEE的相关性比较", data.all_correlation],
  ["测度描述", "全部累计动态指数描述统计", data.description],
  ["累计链质量", "累计链、样本与恒等式质量核验", data.quality],
  ["原LCEE能源审计", "原LCEE EnergyCons逐值来源审计", data.energy_audit],
  ["方法审计", "GML/DDF-GML/NDDF-GML方法名称审计", data.method_audit],
  ["A_B核验", "A/B独立运行逐值核验", data.ab_check],
  ["变量说明", "变量、能源与模型口径说明", data.dictionary],
  ["来源说明", "数据文件与用途说明", data.source_notes],
];

function colName(n) {
  let s = "";
  while (n > 0) {
    const m = (n - 1) % 26;
    s = String.fromCharCode(65 + m) + s;
    n = Math.floor((n - 1) / 26);
  }
  return s;
}

function sanitize(v) {
  if (v === null || v === undefined) return null;
  if (typeof v === "number" && !Number.isFinite(v)) return null;
  return v;
}

function widthFor(header) {
  if (header === "文件") return 60;
  if (/标签/.test(header)) return 28;
  if (/source|file|定义|结论|用途|note|criterion|interpretation/i.test(header)) return 42;
  if (/sample_role|sample_scope|comparison|time_scope|component/i.test(header)) return 24;
  if (/method|energy|sample|model|term|status|变量|口径/i.test(header)) return 18;
  if (/Provname|Cityname/i.test(header)) return 13;
  return 13;
}

for (const [name, title, dataset] of sheets) {
  const sheet = workbook.worksheets.add(name);
  sheet.showGridLines = false;
  const headers = dataset.headers;
  const rows = dataset.rows.map(r => r.map(sanitize));
  const lastCol = colName(headers.length);
  sheet.getRange(`A1:${lastCol}1`).merge();
  sheet.getRange("A1").values = [[title]];
  sheet.getRange(`A1:${lastCol}1`).format = {
    fill: "#17365D",
    font: { bold: true, color: "#FFFFFF" },
    horizontalAlignment: "left",
    verticalAlignment: "center",
  };
  sheet.getRange(`A1:${lastCol}1`).format.rowHeight = 28;
  sheet.getRange(`A3:${lastCol}3`).values = [headers];
  sheet.getRange(`A3:${lastCol}3`).format = {
    fill: "#D9EAF7",
    font: { bold: true, color: "#17365D" },
    horizontalAlignment: "center",
    verticalAlignment: "center",
    wrapText: true,
    borders: { preset: "outside", style: "thin", color: "#9EADBA" },
  };
  if (rows.length) {
    const endRow = rows.length + 3;
    sheet.getRange(`A4:${lastCol}${endRow}`).values = rows;
    sheet.getRange(`A4:${lastCol}${endRow}`).format = {
      font: { color: "#1F2937" },
      verticalAlignment: "center",
      borders: { insideHorizontal: { style: "thin", color: "#E5E7EB" } },
    };
    for (let i = 0; i < headers.length; i++) {
      const c = colName(i + 1);
      const h = String(headers[i]);
      sheet.getRange(`${c}4:${c}${endRow}`).format.columnWidth = widthFor(h);
      if (/^(b|se|t|p|ci_low|ci_high|r2_within|GF_mean|GFP_mean|pearson|spearman|kendall|annual_|terminal_|max_|tolerance|direction_agreement)/i.test(h) || /差异/.test(h)) {
        sheet.getRange(`${c}4:${c}${endRow}`).format.numberFormat = "0.0000";
        sheet.getRange(`${c}4:${c}${endRow}`).format.horizontalAlignment = "right";
      } else if (/^(N|cities|rows|rows_A|rows_B|matched_rows|panel_rows|annual_links|complete_chain_cities|year_min|year_max)$/i.test(h)) {
        sheet.getRange(`${c}4:${c}${endRow}`).format.numberFormat = "#,##0";
        sheet.getRange(`${c}4:${c}${endRow}`).format.horizontalAlignment = "right";
      } else if (/source|file|定义|结论|用途|note|interpretation/i.test(h)) {
        sheet.getRange(`${c}4:${c}${endRow}`).format.wrapText = true;
      }
      if (h === "p") {
        sheet.getRange(`${c}4:${c}${endRow}`).conditionalFormats.add("cellIs", {
          operator: "lessThan",
          formula: 0.1,
          format: { fill: "#E2F0D9", font: { color: "#1B5E20", bold: true } },
        });
      }
      if (h === "status" || h === "状态") {
        sheet.getRange(`${c}4:${c}${endRow}`).conditionalFormats.add("containsText", {
          text: "PASS",
          format: { fill: "#E2F0D9", font: { color: "#1B5E20", bold: true } },
        });
      }
    }
    sheet.getRange(`A3:${lastCol}${endRow}`).format.borders = {
      preset: "outside", style: "thin", color: "#9EADBA",
    };
  }
  sheet.freezePanes.freezeRows(3);
  sheet.getRange(`A2:${lastCol}2`).format.rowHeight = 8;
}

const inspect = await workbook.inspect({
  kind: "workbook,sheet,table",
  maxChars: 14000,
  tableMaxRows: 8,
  tableMaxCols: 16,
});
await fs.writeFile(path.join(root, "工作簿结构检查_20260827.ndjson"), inspect.ndjson, "utf8");
const errors = await workbook.inspect({
  kind: "match",
  searchTerm: "#REF!|#DIV/0!|#VALUE!|#NAME\\?|#N/A",
  options: { useRegex: true, maxResults: 300 },
  summary: "final formula error scan",
});
await fs.writeFile(path.join(root, "工作簿公式错误扫描_20260827.ndjson"), errors.ndjson, "utf8");

for (const [name, , dataset] of sheets) {
  const lastCol = colName(dataset.headers.length);
  const lastRow = Math.min(dataset.rows.length + 3, 30);
  const preview = await workbook.render({
    sheetName: name,
    range: `A1:${lastCol}${lastRow}`,
    scale: 1.2,
    format: "png",
  });
  await fs.writeFile(path.join(renderDir, `${name}.png`), new Uint8Array(await preview.arrayBuffer()));
}

const outputPath = path.join(root, "原LCEE能源累计动态LCT_全指数回归与相关性核验_20260827.xlsx");
const out = await SpreadsheetFile.exportXlsx(workbook);
await out.save(outputPath);

const imported = await SpreadsheetFile.importXlsx(await FileBlob.load(outputPath));
const postInspect = await imported.inspect({ kind: "sheet", include: "id,name", maxChars: 5000 });
await fs.writeFile(path.join(root, "工作簿导出后结构核验_20260827.ndjson"), postInspect.ndjson, "utf8");
const postErrors = await imported.inspect({
  kind: "match",
  searchTerm: "#REF!|#DIV/0!|#VALUE!|#NAME\\?|#N/A",
  options: { useRegex: true, maxResults: 300 },
  summary: "post-export error scan",
});
await fs.writeFile(path.join(root, "工作簿导出后公式错误扫描_20260827.ndjson"), postErrors.ndjson, "utf8");
const postPreview = await imported.render({ sheetName: "结论摘要", range: "A1:B13", scale: 1.4, format: "png" });
await fs.writeFile(path.join(renderDir, "结论摘要_导出后复核.png"), new Uint8Array(await postPreview.arrayBuffer()));
console.log(outputPath);
