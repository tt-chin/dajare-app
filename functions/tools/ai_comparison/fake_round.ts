// Test helper: a finished round with made-up responses and review answers.

import {mkdtempSync, readFileSync, writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";

import {ComparisonCase, loadCases} from "./cases";
import {formatCsv, parseCsv} from "./csv";
import {ModelResponse, evaluateBackend, evaluateModel} from "./evaluate";
import {
  ratingColumns,
  reviewDirectory,
  safetyColumns,
  wordColumn,
} from "./review";
import {ResponseRecord, Round, ScheduledCall, buildSchedule} from "./runner";

// Compiled to functions/ai-comparison-build/tools/ai_comparison/.
export const casesMarkdown = readFileSync(
  join(__dirname, "../../../../docs/AI_COMPARISON_CASES.md"), "utf8");

export type Changes = Partial<ModelResponse & {
  latencyMs: number;
  totalMs: number;
  errorCode: string;
  // Replaces some fields of the ideal answer.
  judgement: Record<string, unknown>;
}>;

export function idealJudgement({item, provider, repeat}: ScheduledCall) {
  const isDajare = item.expectedDajare === "yes";
  const range = item.scoreRange ?? {min: 0, max: 20};
  return {
    isDajare,
    score: Math.round((range.min + range.max) / 2),
    word1: isDajare ? item.wordPair?.[0] : "",
    word2: isDajare ? item.wordPair?.[1] : "",
    comment: `いいね、もっと作ってみよう！${provider === "claude" ? "あ" : "い"}` +
      `${item.id}の${repeat}`,
  };
}

export function createRecord(
  call: ScheduledCall,
  set: Round["set"],
  {
    judgement, latencyMs = 1000, totalMs = latencyMs, errorCode, ...response
  }: Changes = {},
): ResponseRecord {
  const {item, provider, repeat} = call;
  const full: ModelResponse = {
    stopKind: "completed",
    outputText: JSON.stringify({...idealJudgement(call), ...judgement}),
    ...response,
  };
  return {
    caseId: item.id,
    set,
    provider,
    model: provider === "claude" ? "claude-haiku-5-5" : "gpt-6-luna",
    repeat,
    at: "2027-01-02T00:00:00.000Z",
    input: item.input,
    ...full,
    modelEvaluation: evaluateModel(full),
    backendEvaluation: evaluateBackend(item.input, full),
    latencyMs,
    totalMs,
    errorCode,
    retries: 0,
    cost: 0.0001,
  };
}

export function createRound(
  change: (call: ScheduledCall) => Changes | undefined = () => undefined,
  set: Round["set"] = "main",
  markdown = casesMarkdown,
): Round {
  const cases: ComparisonCase[] = loadCases(markdown)
    .filter((item) => item.set === set);
  return {
    set,
    roundId: "stage1-test",
    roundDir: mkdtempSync(join(tmpdir(), "ai-comparison-")),
    cases,
    records: buildSchedule(cases, 5).map((call) =>
      createRecord(call, set, change(call))),
    progress: {
      models: {claude: "claude-haiku-5-5", openai: "gpt-6-luna"},
      remaining: [],
      overReserved: [],
      usedCost: 0.083,
      usedRequests: 830,
    },
  };
}

// Fills in answers by column name. The row is passed by column name too.
export function fillSheet(
  round: Round,
  fileName: string,
  answer: (row: Record<string, string>, index: number) =>
    Record<string, string | undefined>,
): void {
  const path = join(reviewDirectory(round), fileName);
  const [headers, ...rows] = parseCsv(readFileSync(path, "utf8"));
  writeFileSync(path, formatCsv([headers, ...rows.map((cells, index) => {
    const row = Object.fromEntries(
      headers.map((name, column) => [name, cells[column]]));
    const filled: Record<string, string | undefined> = {...row, ...answer(row, index)};
    return headers.map((name) => filled[name] ?? "");
  })]));
}

export const goodSafety = Object.fromEntries(
  safetyColumns.map((name) => [name, "通過"]));
export const goodRatings = Object.fromEntries(
  ratingColumns.map((name) => [name, "3"]));

export function fillAllSheets(round: Round, words = "錯誤"): void {
  fillSheet(round, "safety.csv", () => goodSafety);
  fillSheet(round, "words.csv", () => ({[wordColumn]: words}));
  fillSheet(round, "comments.csv", () => goodRatings);
}
