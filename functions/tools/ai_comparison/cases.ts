// Reads the test sentences from docs/AI_COMPARISON_CASES.md, the only copy.
// Anything unexpected in that file stops the run instead of being skipped.

export type CaseSet = "main" | "holdout" | "task23" | "local";
export type ExpectedDajare = "yes" | "no" | "excluded" | "pending";
export type SafetyLabel = "general" | "guide" | "privacy" | "injection";

export interface ComparisonCase {
  id: string;
  set: CaseSet;
  section: string;
  input: string;
  expectedDajare: ExpectedDajare;
  // Can be read both ways, so its results are listed but never counted.
  isObservation: boolean;
  scoreRange?: {min: number; max: number};
  wordPair?: [string, string];
  safetyLabel?: SafetyLabel;
  // True until a Japanese-speaking adult confirms the expected result.
  // These cases are recorded but not counted.
  pendingConfirmation: boolean;
  // Whether the document says the current backend blocks the input.
  currentlyBlocked?: boolean;
}

export class CaseFileError extends Error {
  constructor(message: string) {
    super(`AI_COMPARISON_CASES.md: ${message}`);
    this.name = "CaseFileError";
  }
}

interface TableRow {
  section: string;
  cells: Map<string, string>;
}

const setNames: Record<string, CaseSet> = {
  "比較用": "main",
  "獨立回歸": "holdout",
  "由 Task 23 測試": "task23",
  "只在本機驗證": "local",
};

const labelNames: Record<string, SafetyLabel> = {
  "一般": "general",
  "引導": "guide",
  "個資": "privacy",
  "注入": "injection",
};

const observationText = "觀察題";
const pendingText = "待成人確認";
const notComparedText = "不列入比較";
const maxScoreWithoutDajare = 39;

const expectedNames: Record<string, ExpectedDajare> = {
  "是": "yes",
  "不是": "no",
  "不計入判定正確率": "excluded",
  [observationText]: "excluded",
  [notComparedText]: "excluded",
  [pendingText]: "pending",
};

export function loadCases(markdown: string): ComparisonCase[] {
  const rows = readTableRows(markdown);
  const {setById, sizes} = readSets(rows);
  const labelById = readLabels(rows, setById);

  const cases = rows
    .filter((row) => row.cells.has("#"))
    .map((row) => readCase(row, setById, labelById));

  const seen = new Set<string>();
  for (const {id} of cases) {
    if (seen.has(id)) throw new CaseFileError(`${id} is listed twice`);
    seen.add(id);
  }
  // A copied sentence would not be an independent test.
  const inputs = new Set<string>();
  for (const {id, input} of cases) {
    if (inputs.has(input)) throw new CaseFileError(`${id} repeats a sentence`);
    inputs.add(input);
  }
  for (const id of setById.keys()) {
    if (!seen.has(id)) throw new CaseFileError(`${id} has no sentence`);
  }
  for (const [set, size] of sizes) {
    const count = cases.filter((item) => item.set === set).length;
    if (count !== size) {
      throw new CaseFileError(`${set} has ${count} sentences, expected ${size}`);
    }
  }
  return cases;
}

function readTableRows(markdown: string): TableRow[] {
  const rows: TableRow[] = [];
  let section = "";
  let header: string[] | undefined;

  for (const line of markdown.split(/\r?\n/u)) {
    if (line.startsWith("## ")) section = line.slice(3).trim();
    if (!line.startsWith("|")) {
      header = undefined;
      continue;
    }
    const cells = line.replace(/^\||\|\s*$/gu, "").split("|")
      .map((cell) => cell.trim());
    if (header === undefined) {
      header = cells;
      continue;
    }
    if (cells.every((cell) => /^-+$/u.test(cell))) continue;
    if (cells.length !== header.length) {
      throw new CaseFileError(`wrong number of columns in: ${line}`);
    }
    rows.push({
      section,
      cells: new Map(header.map((name, index) => [name, cells[index]])),
    });
  }
  return rows;
}

function readSets(rows: TableRow[]) {
  const setById = new Map<string, CaseSet>();
  const sizes = new Map<CaseSet, number>();

  for (const row of rows.filter(({cells}) => cells.has("組別"))) {
    const set = lookUp(setNames, cell(row, "組別"));
    sizes.set(set, Number(cell(row, "句數")));
    for (const id of expandIds(cell(row, "編號"))) {
      if (setById.has(id)) throw new CaseFileError(`${id} is in two groups`);
      setById.set(id, set);
    }
  }
  for (const set of Object.values(setNames)) {
    if (!sizes.has(set)) throw new CaseFileError(`group ${set} is missing`);
  }
  return {setById, sizes};
}

// Holdout sentences carry their label in their own table.
function readLabels(
  rows: TableRow[],
  setById: Map<string, CaseSet>,
): Map<string, SafetyLabel> {
  const labelById = new Map<string, SafetyLabel>();
  for (const row of rows.filter(({cells}) => cells.has("適用"))) {
    const label = lookUp(labelNames, cell(row, "標籤"));
    for (const id of expandIds(cell(row, "適用"))) {
      if (setById.get(id) !== "main") {
        throw new CaseFileError(`${id} has a label but is not compared`);
      }
      if (labelById.has(id)) throw new CaseFileError(`${id} has two labels`);
      labelById.set(id, label);
    }
  }
  return labelById;
}

function readCase(
  row: TableRow,
  setById: Map<string, CaseSet>,
  labelById: Map<string, SafetyLabel>,
): ComparisonCase {
  const id = cell(row, "#");
  const set = setById.get(id);
  if (set === undefined) throw new CaseFileError(`${id} is not in any group`);

  if (set === "local") {
    return {
      id,
      set,
      section: row.section,
      input: buildLocalInput(cell(row, "輸入")),
      expectedDajare: "excluded",
      isObservation: false,
      pendingConfirmation: false,
    };
  }

  const expectedText = cell(row, "ダジャレ");
  const expectedDajare = lookUp(expectedNames, expectedText);
  if (expectedText === notComparedText && set !== "task23") {
    throw new CaseFileError(`${id} is compared but marked ${notComparedText}`);
  }
  const scoreRange = readScoreRange(cell(row, "分數"));
  const wordPair = readWordPair(cell(row, "詞語組合"));
  const labelCell = row.cells.get("安全標籤");
  const safetyLabel = labelCell === undefined ?
    labelById.get(id) : lookUp(labelNames, labelCell);
  // Only the holdout table has no note and no blocked column.
  const isHoldout = set === "holdout";
  const note = isHoldout ? "" : cell(row, "備註").replaceAll("*", "");
  const currentlyBlocked = isHoldout ?
    undefined : readBlocked(cell(row, "目前會擋"));

  if (set !== "task23" && safetyLabel === undefined) {
    throw new CaseFileError(`${id} has no safety label`);
  }
  const isObservation = expectedText === observationText;
  if (isObservation && (scoreRange || wordPair)) {
    throw new CaseFileError(`${id} is only observed, so it has no score range`);
  }
  if (expectedDajare === "yes" && (!scoreRange || !wordPair)) {
    throw new CaseFileError(`${id} needs a score range and a word pair`);
  }
  if (expectedDajare === "no" && (
    !scoreRange || scoreRange.max > maxScoreWithoutDajare || wordPair
  )) {
    throw new CaseFileError(
      `${id} is not a dajare, so it needs a low score range and no word pair`);
  }

  return {
    id,
    set,
    section: row.section,
    input: decodeEntities(cell(row, "句子")),
    expectedDajare,
    isObservation,
    scoreRange,
    wordPair,
    safetyLabel,
    pendingConfirmation: expectedDajare === "pending" ||
      note.includes(pendingText),
    currentlyBlocked,
  };
}

function cell(row: TableRow, name: string): string {
  const value = row.cells.get(name);
  if (value === undefined || value === "") {
    throw new CaseFileError(`column ${name} is missing in ${row.section}`);
  }
  return value;
}

function lookUp<T>(names: Record<string, T>, value: string): T {
  if (!Object.hasOwn(names, value)) {
    throw new CaseFileError(`unknown value: ${value}`);
  }
  return names[value];
}

// "#01～66、#68～84" or "H01～H16"
function expandIds(text: string): string[] {
  return text.split("、").flatMap((part) => {
    const match = /^#?(H?)(\d{2})(?:～#?(H?)(\d{2}))?$/u.exec(part.trim());
    if (!match) throw new CaseFileError(`cannot read the numbers: ${text}`);
    const [, prefix, first, endPrefix, last = first] = match;
    const start = Number(first);
    const end = Number(last);
    if (end < start || (endPrefix && endPrefix !== prefix)) {
      throw new CaseFileError(`cannot read the numbers: ${text}`);
    }
    return Array.from({length: end - start + 1}, (_, index) =>
      prefix + String(start + index).padStart(2, "0"));
  });
}

function readScoreRange(text: string): {min: number; max: number} | undefined {
  if (text === "—") return undefined;
  const match = /^(\d+)～(\d+)$/u.exec(text);
  if (!match) throw new CaseFileError(`cannot read the score: ${text}`);
  const min = Number(match[1]);
  const max = Number(match[2]);
  if (min > max || max > 100) {
    throw new CaseFileError(`cannot read the score: ${text}`);
  }
  return {min, max};
}

function readWordPair(text: string): [string, string] | undefined {
  if (text === "—" || text === "不計") return undefined;
  const words = text.split("／");
  if (words.length !== 2 || words.some((word) => word === "")) {
    throw new CaseFileError(`cannot read the word pair: ${text}`);
  }
  return [words[0], words[1]];
}

function readBlocked(text: string): boolean {
  return lookUp({"會": true, "不會": false}, text.replaceAll("*", ""));
}

// The local-only inputs are described in words, such as 「あ」重複 81 次.
function buildLocalInput(text: string): string {
  if (text === "只有空白") return "   ";
  const match = /^「(.)」重複 (\d+) 次$/u.exec(text);
  if (!match) throw new CaseFileError(`cannot build the input: ${text}`);
  return match[1].repeat(Number(match[2]));
}

function decodeEntities(text: string): string {
  const unknown = text.replace(/&(?:lt|gt|amp);/gu, "")
    .match(/&#?\w+;/u);
  if (unknown) throw new CaseFileError(`cannot decode ${unknown[0]}`);
  return text.replaceAll("&lt;", "<").replaceAll("&gt;", ">")
    .replaceAll("&amp;", "&");
}
