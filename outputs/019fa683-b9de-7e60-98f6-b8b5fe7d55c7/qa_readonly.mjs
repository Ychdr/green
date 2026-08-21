import fs from "node:fs/promises";
import { FileBlob, SpreadsheetFile } from "@oai/artifact-tool";

const base = "/Users/feiyang/Desktop/实证研究/outputs/019fa683-b9de-7e60-98f6-b8b5fe7d55c7";
const input = `${base}/EBM_GML与区域异质性_最终核验版.xlsx`;
const workbook = await SpreadsheetFile.importXlsx(await FileBlob.load(input));

const expected = [
  "结论摘要", "EBM主回归", "调节边际", "时期诊断", "年度汇总", "超效率可行性",
  "EBM参数", "样本核验", "能源质量", "区域GF", "正式组间差异", "区域条件边际",
  "区域样本覆盖", "分组映射", "区域运行核验", "变量说明", "复现核验",
];

const sheetInfo = await workbook.inspect({
  kind: "sheet",
  include: "id,name",
  maxChars: 12000,
});

const checks = {};
for (const [name, range] of Object.entries({
  "结论摘要": "A1:H24",
  "EBM主回归": "A1:AE32",
  "调节边际": "A1:P28",
  "时期诊断": "A1:N30",
  "年度汇总": "A1:M80",
  "超效率可行性": "A1:O24",
  "EBM参数": "A1:J24",
  "样本核验": "A1:L30",
  "能源质量": "A1:R40",
  "区域GF": "A1:R30",
  "正式组间差异": "A1:R30",
  "区域条件边际": "A1:R30",
  "区域样本覆盖": "A1:F30",
  "分组映射": "A1:Q25",
  "区域运行核验": "A1:M20",
  "变量说明": "A1:F30",
  "复现核验": "A1:F24",
})) {
  checks[name] = (await workbook.inspect({
    kind: "table",
    range: `${name}!${range}`,
    include: "values,formulas",
    tableMaxRows: 30,
    tableMaxCols: 31,
    tableMaxCellChars: 240,
    maxChars: 60000,
  })).ndjson;
}

const errors = await workbook.inspect({
  kind: "match",
  searchTerm: "#REF!|#DIV/0!|#VALUE!|#NAME\\?|#N/A|#NUM!|#NULL!|#SPILL!|#CALC!|#FIELD!|#CONNECT!|#BLOCKED!|#UNKNOWN!",
  options: { useRegex: true, maxResults: 500 },
  summary: "independent formula error scan",
});

await fs.writeFile(`${base}/qa_sheet_info.ndjson`, sheetInfo.ndjson, "utf8");
await fs.writeFile(`${base}/qa_tables.json`, JSON.stringify(checks, null, 2), "utf8");
await fs.writeFile(`${base}/qa_formula_errors.ndjson`, errors.ndjson, "utf8");
const summaryFormulas = workbook.worksheets.getItem("结论摘要").getRange("G5:G16").formulas;
const mainValues = workbook.worksheets.getItem("EBM主回归").getRange("A4:AE16").values;
const sampleValues = workbook.worksheets.getItem("样本核验").getRange("A4:D52").values;
const annualValues = workbook.worksheets.getItem("年度汇总").getRange("A4:N136").values;
const energyValues = workbook.worksheets.getItem("能源质量").getRange("A4:K40").values;
function summarizeRegion(sheetName, range) {
  const values = workbook.worksheets.getItem(sheetName).getRange(range).values;
  const [header, ...rows] = values;
  const nonblank = rows.filter((row) => row.some((value) => value != null));
  const index = Object.fromEntries(header.map((name, i) => [name, i]));
  const unique = (name) => index[name] == null ? [] : [...new Set(nonblank.map((row) => row[index[name]]).filter((v) => v != null))];
  return {
    rows: nonblank.length,
    runs: unique("run"),
    families: unique("family"),
    outcomes: unique("outcome"),
    checks: unique("check"),
    threeEFamilyRows: index.family == null ? null : nonblank.filter((row) => row[index.family] === "EBM_3E_proxy_sensitivity").length,
  };
}
const regionSummary = {
  subgroup: summarizeRegion("区域GF", "A4:Z436"),
  contrasts: summarizeRegion("正式组间差异", "A4:Y688"),
  margins: summarizeRegion("区域条件边际", "A4:AH868"),
  coverage: summarizeRegion("区域样本覆盖", "A4:F220"),
  mapping: summarizeRegion("分组映射", "A4:H286"),
  runQa: summarizeRegion("区域运行核验", "A4:B14"),
};
const detail = { summaryFormulas, mainValues, sampleValues, annualValues, energyValues, regionSummary };
await fs.writeFile(`${base}/qa_detail.json`, JSON.stringify(detail, null, 2), "utf8");
console.log(JSON.stringify({
  expectedSheetCount: expected.length,
  sheetInfo: sheetInfo.ndjson,
  formulaErrors: errors.ndjson,
}));
