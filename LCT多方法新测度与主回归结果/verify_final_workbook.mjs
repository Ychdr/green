import fs from "node:fs/promises";
import { FileBlob, SpreadsheetFile } from "@oai/artifact-tool";

const root = "/Users/feiyang/Desktop/实证研究/LCT多方法新测度与主回归结果";
const xlsxPath = `${root}/LCT_实际碳生产率与BoD相邻Malmquist_最终核验版.xlsx`;
const blob = await FileBlob.load(xlsxPath);
const wb = await SpreadsheetFile.importXlsx(blob);

const sheets = await wb.inspect({ kind: "sheet", include: "id,name", maxChars: 12000 });
const errors = await wb.inspect({
  kind: "match",
  searchTerm: "#REF!|#DIV/0!|#VALUE!|#NAME\\?|#N/A",
  options: { useRegex: true, maxResults: 200 },
  maxChars: 12000,
});
const summary = await wb.inspect({
  kind: "table",
  range: "结论摘要!A1:H17",
  include: "values,formulas",
  tableMaxRows: 20,
  tableMaxCols: 10,
  maxChars: 18000,
});
const preview = await wb.render({ sheetName: "结论摘要", range: "A1:H17", scale: 1, format: "png" });
await fs.writeFile(`${root}/rendered/结论摘要_回读.png`, new Uint8Array(await preview.arrayBuffer()));
await fs.writeFile(`${root}/rendered/最终XLSX回读核验.json`, JSON.stringify({ sheets, errors, summary }, null, 2), "utf8");
process.stdout.write(JSON.stringify({ xlsxPath, sheets, errors, summary }, null, 2));
