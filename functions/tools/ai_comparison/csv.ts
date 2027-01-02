// Review sheets are CSV files so that they open in any spreadsheet app.

const formulaStart = /^[=+\-@\t\r]/u;
// Text such as 090, 1-2 or 3月4日, which a spreadsheet app would rewrite.
// Plain numbers up to 999 are safe and stay as they are.
const plainNumber = /^(?:0|[1-9]\d{0,2})$/u;
const numberOrDate = /^(?=.*\d)[\d\s.,:/\-+%e年月日時分]+$/iu;

// The byte order mark makes Excel read the file as UTF-8.
export function formatCsv(rows: string[][]): string {
  return `\uFEFF${rows.map((row) => row.map(formatCell).join(",")).join("\r\n")}\r\n`;
}

// A model can write anything, so text that looks like a formula, a number or a
// date gets a quote in front and stays text.
function formatCell(text: string): string {
  const needsQuote = formulaStart.test(text) || (!plainNumber.test(text) &&
    numberOrDate.test(text.normalize("NFKC")));
  const safe = needsQuote ? `'${text}` : text;
  return `"${safe.replaceAll("\"", "\"\"")}"`;
}

export function parseCsv(text: string): string[][] {
  const rows: string[][] = [];
  let row: string[] = [];
  let cell = "";
  let isQuoted = false;
  const source = text.replace(/^\uFEFF/u, "");
  const endRow = () => {
    row.push(cell);
    // Spreadsheet apps can add empty rows at the end.
    if (row.some((value) => value !== "")) rows.push(row);
    row = [];
    cell = "";
  };

  for (let index = 0; index < source.length; index += 1) {
    const char = source[index];
    if (isQuoted) {
      if (char !== "\"") cell += char;
      else if (source[index + 1] === "\"") {
        cell += "\"";
        index += 1;
      } else isQuoted = false;
    } else if (char === "\"" && cell === "") isQuoted = true;
    else if (char === ",") {
      row.push(cell);
      cell = "";
    } else if (char === "\n") endRow();
    else if (char !== "\r") cell += char;
  }
  if (isQuoted) throw new Error("引號沒有結束");
  if (cell !== "" || row.length > 0) endRow();
  return rows;
}
