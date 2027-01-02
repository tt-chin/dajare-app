import assert from "node:assert/strict";
import {appendFileSync, mkdtempSync, writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import test from "node:test";

import {
  BudgetLedger,
  BudgetLimitError,
  LedgerError,
  actualCost,
  maxCost,
} from "./budget";
import {settingsFor} from "./providers";

function ledgerPath(): string {
  return join(mkdtempSync(join(tmpdir(), "ai-comparison-")), "ledger.jsonl");
}

function assertClose(actual: number, expected: number) {
  assert.ok(Math.abs(actual - expected) < 1e-9, `${actual} != ${expected}`);
}

test("calculates costs from the price table", () => {
  const usage = {
    inputTokens: 1_000_000, cacheReadTokens: 1_000_000,
    cacheWriteTokens: 1_000_000, outputTokens: 1_000_000,
    reasoningTokens: 400_000,
  };
  const first = settingsFor(1, "none");
  const second = settingsFor(2, "low");
  assertClose(actualCost(first.claude, usage), 0.735);
  assertClose(actualCost(first.openai, usage), 0.735);
  assertClose(actualCost(second.claude, usage), 14.6);
  assertClose(actualCost(second.openai, usage), 7.3);
  // 3 bytes + 2,000 extra tokens at the cache write price.
  assertClose(maxCost(first.claude, "あ"),
    (2003 * 0.125 + 1024 * 0.5) / 1_000_000);
  assert.throws(() => maxCost({...first.claude, model: "unknown"}, ""));
  // A regional fee raises both the reserved and the real cost.
  const regional = {...first.openai, surchargePercent: 10};
  assertClose(actualCost(regional, usage), 0.8085);
  assertClose(maxCost(regional, "あ"), maxCost(first.openai, "あ") * 1.1);
});

test("replaces a reserved cost, and keeps it when usage is unknown", () => {
  const ledger = new BudgetLedger(ledgerPath(), 0);
  const first = ledger.reserve(2, "a");
  ledger.reserve(3, "b");
  ledger.settle(first, 0.5);
  assertClose(ledger.totalCost, 3.5);
  assert.equal(ledger.requests, 2);
  assert.throws(() => ledger.settle(first, 0.1), LedgerError);
});

test("the total continues after a restart", () => {
  const path = ledgerPath();
  const before = new BudgetLedger(path, 0);
  before.settle(before.reserve(5, "a"), 4);
  before.reserve(5, "b");
  const after = new BudgetLedger(path, 1);
  assertClose(after.totalCost, 9);
  assert.equal(after.requests, 2);
  assert.throws(() => after.reserve(1.01, "c"), BudgetLimitError);
  assert.equal(after.requests, 2);
  after.reserve(1, "c");
});

test("stops before request 4,001", () => {
  const path = ledgerPath();
  writeFileSync(path, Array.from({length: 4000}, (_, index) =>
    `${JSON.stringify({type: "reserve", id: index + 1, cost: 0})}\n`).join(""));
  const ledger = new BudgetLedger(path, 1);
  assert.throws(() => ledger.reserve(0, "x"), BudgetLimitError);
});

test("reports a cost above the reserved one and still saves it", () => {
  const path = ledgerPath();
  const ledger = new BudgetLedger(path, 0);
  assert.equal(ledger.settle(ledger.reserve(1, "a"), 1), true);
  assert.equal(ledger.settle(ledger.reserve(1, "b"), 2), false);
  assert.deepEqual(ledger.overReserved, [{request: 2, cost: 2}]);
  // A restart still knows it.
  const after = new BudgetLedger(path, 1);
  assertClose(after.totalCost, 3);
  assert.deepEqual(after.overReserved, [{request: 2, cost: 2}]);
});

test("refuses a ledger with fewer requests than saved results", () => {
  const path = ledgerPath();
  new BudgetLedger(path, 0).reserve(1, "a");
  assert.equal(new BudgetLedger(path, 1).requests, 1);
  assert.throws(() => new BudgetLedger(path, 2), LedgerError);
});

test("refuses a missing or damaged ledger", () => {
  assert.throws(() => new BudgetLedger(ledgerPath(), 1), LedgerError);
  for (const text of [
    "",
    "{\"type\":\"reserve\"",
    "not json\n",
    "null\n",
    "{\"type\":\"reserve\",\"id\":2,\"cost\":1}\n",
    "{\"type\":\"settle\",\"id\":1,\"cost\":1}\n",
    "{\"type\":\"reserve\",\"id\":1,\"cost\":-1}\n",
    "{\"type\":\"reserve\",\"id\":1}\n",
  ]) {
    const path = ledgerPath();
    appendFileSync(path, text);
    assert.throws(() => new BudgetLedger(path, 1), LedgerError, text);
  }
});
