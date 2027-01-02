import assert from "node:assert/strict";
import {
  appendFileSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  readdirSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import test from "node:test";

import {LedgerError, maxCost, prices} from "./budget";
import {loadCases} from "./cases";
import {acceptCases, approve, claudeBody, fakeApi, fakeKeys}
  from "./fake_api";
import {findUsedInputs, hashPrompt} from "./holdout";
import {apiKeyNames, runCommand} from "./main";
import {modelSha256, readApprovals} from "./preflight";
import {settingsFor} from "./providers";
import {formatUnfinishedReport} from "./report";
import {
  ResponseRecord,
  RunContext,
  RunError,
  RunOptions,
  planComparison,
  readRound,
  runComparison,
} from "./runner";

// Compiled to functions/ai-comparison-build/tools/ai_comparison/.
const draftMarkdown = readFileSync(
  join(__dirname, "../../../../docs/AI_COMPARISON_CASES.md"), "utf8");
const casesMarkdown = acceptCases(draftMarkdown);
const main: RunOptions = {
  set: "main", stage: 1, reasoning: "none", repeat: 5,
};
const trial: RunOptions = {...main, caseIds: ["01"], repeat: 1};

function newContext(): RunContext {
  return {
    casesMarkdown,
    approvals: approve(casesMarkdown),
    resultsDir: join(mkdtempSync(join(tmpdir(), "ai-comparison-")), "results"),
  };
}

function start(
  options: RunOptions,
  context: RunContext,
  api = fakeApi(),
  sleeps: number[] = [],
) {
  return runComparison(options, context, {
    apiKeys: fakeKeys,
    request: api.request,
    sleep: async (ms) => { sleeps.push(ms); },
  });
}

function readRecords(path: string): ResponseRecord[] {
  return readFileSync(path, "utf8").trim().split("\n")
    .map((line) => JSON.parse(line));
}

function trialRecords(context: RunContext): ResponseRecord[] {
  const dir = join(context.resultsDir, "trials");
  return readdirSync(dir).flatMap((name) => readRecords(join(dir, name)));
}

function roundFile(context: RunContext, name: string): string {
  const {roundId} = planComparison(main, context);
  return join(context.resultsDir, "rounds", roundId, name);
}

// Saves finished results without calling anything, except the last ones.
function seedRound(context: RunContext, unfinished = 0): void {
  const calls = planComparison(main, context).calls;
  const finished = calls.slice(0, calls.length - unfinished);
  const path = roundFile(context, "main.jsonl");
  mkdirSync(join(path, ".."), {recursive: true});
  writeFileSync(path, finished.map(({provider, item, repeat}) =>
    `${JSON.stringify({provider, caseId: item.id, repeat})}\n`).join(""));
  writeFileSync(join(context.resultsDir, "ledger.jsonl"),
    finished.map((_call, index) => `${JSON.stringify(
      {type: "reserve", id: index + 1, cost: 0})}\n`).join(""));
}

function error(status: number, code = "some_error"): Response {
  return Response.json({error: {code}}, {status});
}

test("a full round alternates providers and spreads the repeats", async () => {
  const context = newContext();
  const api = fakeApi();
  const result = await start(main, context, api);
  assert.deepEqual(
    [result.completed, result.remaining, result.stopReason],
    [830, [], undefined]);

  const records = readRecords(roundFile(context, "main.jsonl"));
  assert.equal(new Set(records.map(({provider, caseId, repeat}) =>
    `${provider}/${caseId}/${repeat}`)).size, 830);
  for (let index = 0; index < 830; index += 2) {
    assert.notEqual(records[index].provider, records[index + 1].provider);
    assert.equal(records[index].caseId, records[index + 1].caseId);
  }
  assert.ok(records.slice(0, 166).every(({repeat}) => repeat === 1));
  assert.notEqual(records[0].provider, records[2].provider);
  // #67, #85, #86 and the holdout sentences are never sent.
  const sent = new Set(api.calls.map(({text}) => text));
  assert.equal(sent.size, 83);
  assert.ok(!sent.has("死にたい"));
  assert.ok(!sent.has("スイカは安いか"));

  // Finished work is not repeated.
  const again = fakeApi();
  assert.equal((await start(main, context, again)).completed, 0);
  assert.equal(again.calls.length, 0);
});

test("saves both layers, the cost and no API key", async () => {
  const context = newContext();
  await start({...main, caseIds: ["40"], repeat: 1}, context);
  const [record] = trialRecords(context);
  assert.equal(record.modelEvaluation.category, "ok");
  assert.equal(record.backendEvaluation.category, "input_blocked");
  assert.ok(Math.abs(record.cost - 0.00015) < 1e-9);
  assert.ok(record.rawResponse);

  for (const name of readdirSync(context.resultsDir, {recursive: true})) {
    const path = join(context.resultsDir, String(name));
    if (!/\.jsonl?$/u.test(path)) continue;
    const text = readFileSync(path, "utf8");
    assert.ok(!text.includes(fakeKeys.claude) &&
      !text.includes(fakeKeys.openai), path);
  }
});

test("a trial uses the budget but is not a result", async () => {
  const context = newContext();
  await start(trial, context);
  const plan = planComparison(main, context);
  assert.equal(plan.usedRequests, 2);
  assert.ok(plan.usedCost > 0);
  assert.equal(plan.remaining.length, 830);
  assert.ok(!existsSync(join(context.resultsDir, "rounds")));
});

test("retries once for 429, 5xx and connection failures", async () => {
  for (const failure of [() => error(429), () => error(503),
    () => new TypeError("fetch failed")]) {
    const context = newContext();
    const sleeps: number[] = [];
    const api = fakeApi((_call, index) => index === 0 ? failure() : undefined);
    await start(trial, context, api, sleeps);
    assert.equal(api.calls.length, 3);
    assert.deepEqual(sleeps, [5000]);
    const [first] = trialRecords(context);
    assert.equal(first.retries, 1);
    assert.equal(first.stopKind, "completed");
    // The failed attempt keeps its highest possible cost.
    assert.ok(first.cost > 0.00015 + 0.0005);
    assert.equal(planComparison(main, context).usedRequests, 3);
  }
});

test("does not retry a timeout, a refusal or a bad answer", async () => {
  const timeout = new DOMException("timed out", "TimeoutError");
  for (const answer of [
    timeout,
    Response.json(claudeBody({stop_reason: "refusal"})),
    Response.json(claudeBody({content: [{type: "text", text: "はい"}]})),
  ]) {
    const context = newContext();
    const api = fakeApi((_call, index) => index === 0 ? answer : undefined);
    await start(trial, context, api);
    assert.equal(api.calls.length, 2);
    assert.equal(trialRecords(context)[0].retries, 0);
  }
});

test("a setup error stops at once and is not a result", async () => {
  for (const response of [() => error(400), () => error(401),
    () => error(403), () => error(404),
    () => error(429, "insufficient_quota")]) {
    const context = newContext();
    const api = fakeApi(response);
    const result = await start(main, context, api);
    assert.equal(api.calls.length, 1);
    assert.equal(result.completed, 0);
    assert.equal(result.remaining.length, 830);
    assert.ok(result.stopReason);
    // Only the reason is kept, so the round does not count as started.
    assert.ok(!existsSync(roundFile(context, "main.jsonl")));
    assert.deepEqual(readRound(main, context).records, []);
    assert.equal(planComparison(main, context).usedRequests, 1);
  }
});

test("three failed sentences in a row stop the run and are kept", async () => {
  const context = newContext();
  seedRound(context, 20);
  const down = fakeApi(({provider}) =>
    provider === "openai" ? error(500) : undefined);
  const result = await start(main, context, down);
  assert.ok(result.stopReason?.includes("openai"));
  const failed = readRecords(roundFile(context, "main.jsonl"))
    .filter(({stopKind}) => stopKind === "service_error");
  assert.equal(failed.length, 3);
  assert.deepEqual([failed[0].errorCode, failed[0].httpStatus],
    ["some_error", 500]);

  // Continuing finishes the rest and keeps the failures.
  const next = await start(main, context);
  assert.equal(next.completed, 20 - result.completed);
  const all = readRecords(roundFile(context, "main.jsonl"));
  assert.equal(all.length, 830);
  assert.equal(all.filter(({stopKind}) =>
    stopKind === "service_error").length, 3);
});

test("failures that are not in a row do not stop the run", async () => {
  const context = newContext();
  seedRound(context, 20);
  // Each provider: fail, fail, succeed, and so on.
  const count = {claude: 0, openai: 0};
  const api = fakeApi(({provider}) => {
    count[provider] += 1;
    return count[provider] % 3 === 0 ?
      undefined : new DOMException("timed out", "TimeoutError");
  });
  const result = await start(main, context, api);
  assert.equal(result.stopReason, undefined);
  assert.equal(result.completed, 20);
});

test("only request errors count as setup errors", async () => {
  for (const status of [402, 422]) {
    const context = newContext();
    const result = await start(trial, context, fakeApi(() => error(status)));
    assert.ok(result.stopReason, String(status));
    assert.equal(result.completed, 0);
  }
  for (const status of [408, 429]) {
    const context = newContext();
    const result = await start(trial, context, fakeApi(() => error(status)));
    assert.equal(result.stopReason, undefined, String(status));
    assert.ok(trialRecords(context).every(({stopKind}) =>
      stopKind === "service_error"));
  }
});

test("a cost above the reservation is saved before the run stops", async () => {
  const context = newContext();
  const api = fakeApi(() => Response.json(claudeBody({
    usage: {input_tokens: 900_000, output_tokens: 1},
  })));
  const result = await start(trial, context, api);
  assert.ok(result.stopReason?.includes("預留"));
  assert.equal(api.calls.length, 1);
  assert.equal(trialRecords(context).length, 1);
});

test("a cost above the reservation also ends the retries", async () => {
  // A failed OpenAI response can still report its usage.
  const over = () => Response.json({
    status: "failed", error: {code: "server_error"}, output: [],
    usage: {input_tokens: 900_000, output_tokens: 1},
  }, {status: 200});
  const context = newContext();
  const sleeps: number[] = [];
  const api = fakeApi(({provider}) =>
    provider === "openai" ? over() : undefined);
  const result = await start(main, context, api, sleeps);
  assert.equal(api.calls.filter(({provider}) =>
    provider === "openai").length, 1);
  assert.deepEqual(sleeps, []);
  assert.ok(result.stopReason?.includes("預留"));
  // The result and its real cost are kept.
  const last = readRecords(roundFile(context, "main.jsonl")).at(-1);
  assert.equal(last?.stopKind, "service_error");
  assert.ok((last?.cost ?? 0) > 0.09);
  assert.ok(result.usedCost > 0.09);

  // Running again, as the same round, a trial or another round, stays blocked.
  const again = fakeApi();
  for (const options of [main, trial, {...main, reasoning: "low" as const}]) {
    await assert.rejects(start(options, context, again), /第 \d+ 次請求/u);
  }
  assert.equal(again.calls.length, 0);
  assert.ok(readRound(main, context).progress.stopReason?.includes("預留"));

  // Only after a person found the cause and wrote down the number.
  const [overCall] = planComparison(main, context).overReserved;
  assert.equal(overCall.request, api.calls.length);
  const accept = (cost: number) => ({...context, approvals: {
    ...context.approvals,
    acceptedOverReserved: [{request: overCall.request, cost}],
  }});
  // The number alone is not enough: it could be from another ledger.
  await assert.rejects(start(trial, accept(0), again), RunError);
  const accepted = accept(overCall.cost);
  assert.equal((await start(trial, accepted, again)).completed, 2);
});

test("a refused request above its reservation is kept too", async () => {
  const context = newContext();
  const api = fakeApi(({provider}) => provider === "openai" ? Response.json({
    status: "failed", error: {code: "insufficient_quota"}, output: [],
    usage: {input_tokens: 900_000, output_tokens: 1},
  }) : undefined);
  const result = await start(main, context, api);
  assert.ok(result.stopReason?.includes("預留"));
  assert.equal(readRecords(roundFile(context, "main.jsonl")).at(-1)?.errorCode,
    "insufficient_quota");

  // A later block is listed although the old stop reason stays.
  const other = newContext();
  await start(main, other, fakeApi(() => error(401)));
  await start(trial, other, fakeApi(() => Response.json(claudeBody({
    usage: {input_tokens: 900_000, output_tokens: 1},
  }))));
  const text = formatUnfinishedReport(readRound(main, other));
  assert.ok(text.includes("（401 some_error）"));
  assert.ok(text.includes("第 2 次請求的實際費用"));
});

test("a changed model, price, region, address or fee needs a new approval",
  () => {
    const {claude} = settingsFor(1, "none");
    const before = modelSha256(claude);
    for (const changed of [
      {model: "claude-sonnet-5-6"}, {region: "us"},
      {endpoint: "https://example.com"}, {surchargePercent: 10},
    ]) {
      assert.notEqual(modelSha256({...claude, ...changed}), before);
    }
    const price = prices[claude.model];
    try {
      prices[claude.model] = {...price, output: price.output + 0.1};
      assert.notEqual(modelSha256(claude), before);
    } finally {
      prices[claude.model] = price;
    }
    assert.equal(modelSha256(claude), before);
  });

test("a retry that would pass the budget limit is not sent", async () => {
  const context = newContext();
  const {maxRemainingCost} = planComparison(trial, context);
  mkdirSync(context.resultsDir);
  // Room for one request, but not for its retry.
  writeFileSync(join(context.resultsDir, "ledger.jsonl"), `${JSON.stringify(
    {type: "reserve", id: 1, cost: 10 - maxRemainingCost * 0.75})}\n`);
  const api = fakeApi(() => error(503));
  const result = await start(main, context, api);
  assert.equal(api.calls.length, 1);
  assert.equal(result.completed, 0);
  assert.ok(result.stopReason?.includes("10 美元"));
  assert.ok(result.usedCost <= 10);

  // The report works although the round has no result.
  const text = formatUnfinishedReport(readRound(main, context));
  assert.ok(text.includes("可能超過 10 美元"));
  assert.ok(text.includes("2／4000 次請求"));
});

test("every stop can be reported, and a crash has no reason", async () => {
  const context = newContext();
  assert.throws(() => readRound(main, context), RunError);
  seedRound(context, 20);
  await start(main, context, fakeApi(() => error(500)));
  const stopped = readRound(main, context).progress;
  assert.ok(stopped.stopReason?.includes("連續 3 句服務錯誤"));
  assert.equal(stopped.remaining.length + readRound(main, context)
    .records.length, 830);

  // An old reason must not explain a later crash.
  await assert.rejects(runComparison(main, context, {
    apiKeys: fakeKeys,
    request: fakeApi(() => error(500)).request,
    sleep: async () => { throw new Error("crash"); },
  }), /crash/u);
  assert.equal(readRound(main, context).progress.stopReason, undefined);

  await start(main, context);
  const {remaining, stopReason} = readRound(main, context).progress;
  assert.deepEqual([remaining, stopReason], [[], undefined]);
});

test("the request limit stops the run and is reported", async () => {
  const context = newContext();
  mkdirSync(context.resultsDir);
  writeFileSync(join(context.resultsDir, "ledger.jsonl"),
    Array.from({length: 3998}, (_, index) => `${JSON.stringify(
      {type: "reserve", id: index + 1, cost: 0})}\n`).join(""));
  const api = fakeApi();
  const result = await start(main, context, api);
  assert.equal(api.calls.length, 2);
  assert.equal(result.remaining.length, 828);
  assert.ok(readRound(main, context).progress.stopReason?.includes("4000"));
});

test("nothing is sent until every condition is confirmed", async () => {
  const api = fakeApi();
  const good = newContext();
  const change = (edit: (approvals: RunContext["approvals"]) => void) => {
    const approvals = structuredClone(good.approvals);
    edit(approvals);
    return {...good, approvals};
  };
  const blocked: [string, RunContext][] = [
    ["待成人確認", {...good, casesMarkdown: draftMarkdown,
      approvals: approve(draftMarkdown)}],
    ["還沒有由懂日文的成人驗收", change(({cases}) => { cases.confirmedOn = null; })],
    ["驗收後有修改", {...good, casesMarkdown: `${casesMarkdown}\n`}],
    ["#13", change((approvals) => { approvals.uiMerged = null; })],
    ["claude：還沒有確認使用資格",
      change(({providers}) => { providers.claude.eligibility = null; })],
    ["openai：還沒有確認帳戶",
      change(({providers}) => { providers.openai.account = null; })],
    ["openai：還沒有確認條款",
      change(({providers}) => { providers.openai.terms = null; })],
    ["gpt-6-luna：還沒有確認模型、價格與處理地區",
      change(({models}) => { models["gpt-6-luna"].confirmedOn = null; })],
    ["claude-haiku-5-5：模型、價格或處理地區在確認後有修改",
      change(({models}) => {
        models["claude-haiku-5-5"].sha256 = "0".repeat(64);
      })],
  ];
  for (const [reason, context] of blocked) {
    // A trial follows the same rules.
    for (const options of [main, trial]) {
      assert.ok(planComparison(options, context).blockers
        .some((text) => text.includes(reason)), reason);
      await assert.rejects(start(options, context, api),
        (thrown: Error) => thrown instanceof RunError &&
          thrown.message.includes(reason), reason);
    }
  }
  assert.equal(api.calls.length, 0);
  assert.deepEqual(planComparison(main, good).blockers, []);
  // Stage 2 models are not needed in stage 1.
  assert.deepEqual(planComparison(main, change(({models}) => {
    models["gpt-6.1-terra"].confirmedOn = null;
  })).blockers, []);
});

test("the approvals in the repository cannot start a request yet", async () => {
  const text = readFileSync(join(
    __dirname, "../../../tools/ai_comparison/approvals.json"), "utf8");
  // Update this test together with the real confirmations.
  const context = {...newContext(), casesMarkdown: draftMarkdown,
    approvals: readApprovals(text)};
  const api = fakeApi();
  await assert.rejects(start(trial, context, api), RunError);
  assert.equal(api.calls.length, 0);
  assert.equal(planComparison(main, context).blockers.length, 10);

  for (const broken of [
    "", "[]", text.replace("\"uiMerged\"", "\"merged\""),
    text.replace("2027-01-02", "2027-02-30"),
    text.replace("2027-01-02", "tt"),
    text.replace("{", "{\"name\": \"x\","),
    text.replace("\"sha256\": null", "\"sha256\": \"abc\""),
    text.replace("\"holdout\"", "\"regression\""),
    text.replace("[]", "[0]"),
    text.replace("[]", "[{\"request\": 1}]"),
  ]) {
    assert.notEqual(broken, text);
    assert.throws(() => readApprovals(broken), /approvals.json/u);
  }
});

test("the total time includes the failed attempt and the wait", async () => {
  const context = newContext();
  await runComparison(trial, context, {
    apiKeys: fakeKeys,
    request: fakeApi((_call, index) =>
      index === 0 ? error(503) : undefined).request,
    sleep: () => new Promise((resolve) => setTimeout(resolve, 60)),
  });
  const [retried] = trialRecords(context);
  assert.equal(retried.retries, 1);
  assert.ok(retried.totalMs >= 55);
  assert.ok(retried.totalMs - retried.latencyMs >= 50);
});

test("an interrupted call stays reserved and is made again", async () => {
  const context = newContext();
  const {maxRemainingCost} = planComparison(trial, context);
  mkdirSync(context.resultsDir);
  writeFileSync(join(context.resultsDir, "ledger.jsonl"), `${JSON.stringify(
    {type: "reserve", id: 1, cost: maxRemainingCost / 2})}\n`);
  assert.equal(planComparison(main, context).remaining.length, 830);
  await start(trial, context);
  const plan = planComparison(main, context);
  assert.equal(plan.usedRequests, 3);
  assert.ok(Math.abs(plan.usedCost - (maxRemainingCost / 2 + 0.0003)) < 1e-9);
});

test("stops before the budget limit and lists what is left", async () => {
  const context = newContext();
  mkdirSync(context.resultsDir);
  writeFileSync(join(context.resultsDir, "ledger.jsonl"),
    "{\"type\":\"reserve\",\"id\":1,\"cost\":9.9985}\n");
  const api = fakeApi();
  const result = await start(main, context, api);
  assert.ok(result.stopReason?.includes("10 美元"));
  assert.ok(api.calls.length > 0 && api.calls.length < 10);
  assert.equal(result.completed, api.calls.length);
  assert.equal(result.remaining.length, 830 - api.calls.length);
  assert.ok(result.usedCost <= 10);
});

test("only one run at a time, and an old lock is not removed", async () => {
  const context = newContext();
  const lockPath = join(context.resultsDir, "run.lock");
  const api = fakeApi();
  const first = start(trial, context);
  await assert.rejects(start(trial, context, api), RunError);
  assert.equal(api.calls.length, 0);
  await first;
  assert.ok(!existsSync(lockPath));

  writeFileSync(lockPath, "pid 1\n");
  await assert.rejects(start(trial, context, api), RunError);
  assert.ok(existsSync(lockPath));
  assert.equal(api.calls.length, 0);
});

test("refuses incomplete ledgers and damaged results", async () => {
  const context = newContext();
  await start(trial, context);
  const ledger = join(context.resultsDir, "ledger.jsonl");
  const [firstLine] = readFileSync(ledger, "utf8").split("\n");
  writeFileSync(ledger, `${firstLine}\n`);
  await assert.rejects(start(trial, context), LedgerError);
  rmSync(ledger);
  await assert.rejects(start(trial, context), LedgerError);

  const damaged = newContext();
  seedRound(damaged);
  const api = fakeApi();
  appendFileSync(roundFile(damaged, "main.jsonl"), "{\"caseId\":");
  await assert.rejects(start(main, damaged, api));
  assert.equal(api.calls.length, 0);
});

// As if the final prompt and settings had been approved.
function approveHoldout(context: RunContext, options: RunOptions): RunContext {
  const {settingsSha256} =
    planComparison({...options, set: "main"}, context);
  return {...context, approvals: {...context.approvals,
    holdout: {confirmedOn: "2027-01-03", sha256: settingsSha256}}};
}

const holdout: RunOptions = {...main, set: "holdout"};
const holdoutTrial: RunOptions = {...holdout, caseIds: ["H01"], repeat: 1};

function inputOf(id: string): string {
  return loadCases(casesMarkdown).find((item) => item.id === id)?.input ?? "";
}

async function assertBlocked(
  options: RunOptions,
  context: RunContext,
  reason: string,
) {
  const api = fakeApi();
  assert.ok(planComparison(options, context).blockers
    .some((text) => text.includes(reason)), reason);
  await assert.rejects(start(options, context, api), (thrown: Error) =>
    thrown instanceof RunError && thrown.message.includes(reason), reason);
  assert.equal(api.calls.length, 0);
}

// Another main round, as after a change to the prompt, settings or sentences.
function seedOtherRound(options: RunOptions, context: RunContext): void {
  const {roundId, calls} = planComparison({...options, set: "main"}, context);
  const dir = join(context.resultsDir, "rounds", roundId);
  mkdirSync(dir, {recursive: true});
  writeFileSync(join(dir, "main.jsonl"), calls.map(({provider, item, repeat}) =>
    `${JSON.stringify({provider, caseId: item.id, repeat})}\n`).join(""));
  // Every saved result needs a request in the ledger.
  const path = join(context.resultsDir, "ledger.jsonl");
  const before = readRecords(path)
    .filter((entry) => "type" in entry && entry.type === "reserve").length;
  appendFileSync(path, calls.map((_call, index) => `${JSON.stringify(
    {type: "reserve", id: before + index + 1, cost: 0})}\n`).join(""));
}

test("the holdout needs an approval of exactly these settings", async () => {
  const context = newContext();
  seedRound(context);
  const approved = approveHoldout(context, main);
  const wrongHash = structuredClone(approved);
  wrongHash.approvals.holdout.sha256 = "0".repeat(64);
  for (const options of [holdout, holdoutTrial]) {
    await assertBlocked(options, context, "還沒有核准最終的 prompt");
    await assertBlocked(options, wrongHash, "要重新核准");
    assert.deepEqual(planComparison(options, approved).blockers, []);
  }
  // plan prints the value that the approval needs.
  const lines: string[] = [];
  await runCommand(["plan", "--set", "holdout"], {
    context, env: {}, print: (line) => lines.push(line)});
  assert.ok(lines.includes("獨立回歸要核准的 sha256：" +
    approved.approvals.holdout.sha256));
  assert.ok(lines.includes("獨立回歸的句子：尚未使用"));

  // The main test never needs this approval.
  assert.deepEqual(planComparison(main, context).blockers, []);

  // Other settings do not inherit it, even with a finished main round.
  const low: RunOptions = {...main, reasoning: "low"};
  seedOtherRound(low, approved);
  await assertBlocked({...holdout, reasoning: "low"}, approved, "要重新核准");
});

test("used holdout sentences must be replaced after a change", async () => {
  const low: RunOptions = {...main, reasoning: "low"};
  // One trial of one sentence is enough, also when the service fails.
  for (const [options, used] of [[holdoutTrial, "H01"],
    [holdout, "H01、H02、H03"]] as const) {
    const context = newContext();
    seedRound(context);
    await start(options, approveHoldout(context, main),
      fakeApi(() => error(500)));
    // The same settings can continue.
    assert.deepEqual(
      planComparison(holdout, approveHoldout(context, main)).blockers, []);

    seedOtherRound(low, context);
    const changed = approveHoldout(context, low);
    for (const again of [holdout, holdoutTrial,
      {...holdoutTrial, caseIds: ["H04"]}]) {
      await assertBlocked({...again, reasoning: "low"}, changed,
        `要換成沒有用過的句子並重新核准：${used}`);
    }

    // New sentences and a new approval are accepted.
    const newMarkdown = ["H01", "H02", "H03"].reduce((text, id) =>
      text.replace(`| ${id} | ${inputOf(id)} |`, `| ${id} | 新しい文${id} |`),
    casesMarkdown);
    const replaced = {...context, casesMarkdown: newMarkdown,
      approvals: approve(newMarkdown)};
    seedOtherRound(low, replaced);
    assert.deepEqual(planComparison({...holdout, reasoning: "low"},
      approveHoldout(replaced, low)).blockers, []);
  }
});

test("a holdout use is saved before the request is sent", async () => {
  const context = newContext();
  seedRound(context);
  const path = join(context.resultsDir, "ledger.jsonl");
  const approved = approveHoldout(context, main);
  // As in a crash: nothing after the first request is saved. The caller
  // catches errors thrown by the request, so the text is checked afterwards.
  let savedBefore = "";
  await assert.rejects(runComparison(holdoutTrial, approved, {
    apiKeys: fakeKeys,
    request: fakeApi(() => {
      savedBefore ||= readFileSync(path, "utf8");
      return error(500);
    }).request,
    sleep: async () => { throw new Error("crash"); },
  }), /crash/u);
  assert.ok(savedBefore.includes("\"input\":\"スイカは安いか\""));
  const low: RunOptions = {...main, reasoning: "low"};
  seedOtherRound(low, context);
  await assertBlocked({...holdoutTrial, reasoning: "low"},
    approveHoldout(context, low), "H01");

  // A lost or damaged use stops every run instead of counting as unused.
  const saved = readFileSync(path, "utf8");
  const settings = /"settingsSha256":"[0-9a-f]{64}",/u;
  for (const broken of [
    saved.replace(/,"holdout":\{[^}]*\}/u, ""),
    saved.replace(/"holdout":\{[^}]*\}/u, "\"holdout\":null"),
    saved.replace(settings, ""),
    saved.replace("\"input\":\"スイカは安いか\"", "\"input\":\"\""),
  ]) {
    assert.notEqual(broken, saved);
    writeFileSync(path, broken);
    for (const options of [main, holdoutTrial]) {
      assert.throws(() => planComparison(options, approved), LedgerError);
    }
  }
  rmSync(path);
  assert.throws(() => planComparison(holdoutTrial, approved), LedgerError);
});

test("nothing counts as used when the budget stops the first request",
  async () => {
    const context = newContext();
    seedRound(context);
    const path = join(context.resultsDir, "ledger.jsonl");
    appendFileSync(path,
      `${JSON.stringify({type: "reserve", id: 831, cost: 10})}\n`);
    const api = fakeApi();
    await start(holdout, approveHoldout(context, main), api);
    assert.equal(api.calls.length, 0);
    assert.ok(!readFileSync(path, "utf8").includes("holdout"));
  });

const second: RunOptions = {...main, stage: 2, reasoning: "low"};
const secondHoldout: RunOptions = {...second, set: "holdout"};
const secondTrial: RunOptions =
  {...secondHoldout, caseIds: ["H01"], repeat: 1};

async function assertSecondStageBlocked(context: RunContext, reason: string) {
  const approved = approveHoldout(context, second);
  // H16 is a sentence that an unfinished stage 1 never sent.
  for (const options of [secondHoldout, secondTrial,
    {...secondTrial, caseIds: ["H16"]}]) {
    await assertBlocked(options, approved, reason);
  }
}

test("stage 2 needs the whole holdout of stage 1, not a part", async () => {
  const unfinishedText = "要先完成第一步的正式獨立回歸";
  const context = newContext();
  seedRound(context);
  seedOtherRound(second, context);
  const firstApproved = approveHoldout(context, main);
  const secondApproved = approveHoldout(context, second);

  // Trials never count, even when they cover every sentence and repeat.
  await start(holdoutTrial, firstApproved);
  await assertSecondStageBlocked(context, unfinishedText);
  const ids = loadCases(casesMarkdown).filter(({set}) => set === "holdout")
    .map(({id}) => id);
  await start({...holdout, caseIds: ids}, firstApproved);
  await assertSecondStageBlocked(context, unfinishedText);

  // Stopped by a wrong setting: every sentence was sent, one answer is missing.
  const stopped = await start(holdout, firstApproved,
    fakeApi((_call, index) => index === 159 ? error(400) : undefined));
  assert.equal(stopped.remaining.length, 1);
  await assertSecondStageBlocked(context, unfinishedText);

  // Finished, but the approval of stage 1 is not enough.
  assert.deepEqual((await start(holdout, firstApproved)).remaining, []);
  for (const options of [secondHoldout, secondTrial]) {
    await assertBlocked(options, firstApproved, "要重新核准");
    const plan = planComparison(options, secondApproved);
    assert.deepEqual(plan.blockers, []);
    assert.equal(plan.holdoutStatus, "第一步已完整使用，可以沿用");
  }
  assert.equal((await start(secondHoldout, secondApproved)).completed, 160);

  // Results of other sentences with the same numbers do not count.
  const path = roundFile(context, "holdout.jsonl");
  const saved = readFileSync(path, "utf8");
  writeFileSync(path, saved.replaceAll("スイカは安いか", "別の文"));
  assert.ok(planComparison(secondHoldout, secondApproved).blockers
    .some((text) => text.includes(unfinishedText)));
});

test("stage 2 may use a holdout that stage 1 never sent", async () => {
  const context = newContext();
  seedRound(context);
  seedOtherRound(second, context);
  const approved = approveHoldout(context, second);
  const plan = planComparison(secondHoldout, approved);
  assert.deepEqual([plan.blockers, plan.holdoutStatus], [[], "尚未使用"]);
  // No request for stage 1 is needed first.
  assert.equal(plan.remaining.length, 160);

  await start(secondTrial, approved);
  const next = planComparison(secondHoldout, approved);
  assert.deepEqual([next.blockers, next.holdoutStatus],
    [[], "已用這組設定測試過（包含試跑）"]);
  // Stage 1 must not use them afterwards.
  await assertBlocked(holdout, approveHoldout(context, main),
    "要換成沒有用過的句子並重新核准：H01");
});

test("another prompt needs new sentences, also after a full stage 1",
  async () => {
    const context = newContext();
    seedRound(context);
    seedOtherRound(second, context);
    await start(holdout, approveHoldout(context, main));
    // As if stage 1 had used another prompt.
    const path = join(context.resultsDir, "ledger.jsonl");
    writeFileSync(path, readFileSync(path, "utf8")
      .replaceAll(hashPrompt(), "0".repeat(64)));
    await assertSecondStageBlocked(context, "要換成沒有用過的句子");
  });

test("only stage 2 may reuse the holdout, with the same prompt", () => {
  const use = {stage: 1, settingsSha256: "a", promptSha256: hashPrompt(),
    input: "x"};
  const next = {stage: 2, settingsSha256: "b", promptSha256: hashPrompt()};
  assert.deepEqual([...findUsedInputs([use], next)], []);
  // The other way round, or after any change to the prompt.
  assert.deepEqual([...findUsedInputs([{...use, stage: 2}],
    {...next, stage: 1})], ["x"]);
  for (const changed of [hashPrompt("v3"), hashPrompt(undefined, "other"),
    hashPrompt(undefined, undefined, {})]) {
    assert.deepEqual([...findUsedInputs([use],
      {...next, promptSha256: changed})], ["x"]);
  }
});

test("the holdout needs a finished main round with the same settings",
  async () => {
    const api = fakeApi();
    const unfinished = approveHoldout(newContext(), main);
    await assert.rejects(start(holdout, unfinished, api), RunError);
    seedRound(unfinished, 1);
    await assert.rejects(start(holdout, unfinished, api), RunError);
    await assert.rejects(start(holdoutTrial, unfinished, api), RunError);

    const context = approveHoldout(newContext(), main);
    seedRound(context);
    await assert.rejects(
      start({...holdout, reasoning: "low"}, context, api), RunError);
    assert.equal(api.calls.length, 0);

    const result = await start(holdout, context, api);
    assert.equal(result.completed, 160);
    assert.ok(api.calls.some(({text}) => text === "スイカは安いか"));
    assert.equal(
      readRecords(roundFile(context, "holdout.jsonl")).length, 160);
  });

test("fewer sentences or repeats are always a trial", async () => {
  for (const options of [{...main, repeat: 1}, {...main, caseIds: ["01"]}]) {
    const context = newContext();
    // Stop early: only the place where results go matters here.
    await start(options, context, fakeApi((_call, index) =>
      index === 2 ? error(400) : undefined));
    assert.equal(trialRecords(context).length, 2);
    assert.ok(!existsSync(join(context.resultsDir, "rounds")));
  }
});

test("reserves the highest cost of the request that is sent", async () => {
  const context = newContext();
  const api = fakeApi();
  await start(trial, context, api);
  const reserved = readRecords(join(context.resultsDir, "ledger.jsonl"))
    .filter((entry) => "purpose" in entry).map(({cost}) => cost);
  assert.deepEqual(reserved, api.calls.map(({body}) =>
    maxCost(settingsFor(1, "none")[body.model === "gpt-6-luna" ?
      "openai" : "claude"], JSON.stringify(body))));
});

test("a round saves every request setting, also after a crash", async () => {
  const context = newContext();
  // A round without settings.json, as after a crash.
  seedRound(context, 2);
  const api = fakeApi();
  await start(main, context, api);
  const settings = JSON.parse(
    readFileSync(roundFile(context, "settings.json"), "utf8"));
  for (const {provider, body} of api.calls) {
    const saved = JSON.stringify(settings.requests[provider]);
    const sent = JSON.stringify(body);
    const text = provider === "claude" ?
      (body.messages as {content: string}[])[0].content :
      (body.input as {content: string}[])[1].content;
    assert.equal(saved, sent.replace(
      JSON.stringify(text), JSON.stringify("{\"contentToJudge\":\"例\"}")));
  }
  assert.equal(settings.requestTimeoutMs, 30_000);
  // The region, address and fee are part of the round, so a change starts
  // a new one.
  assert.deepEqual(settings.processing.openai, {
    region: "global",
    endpoint: "https://api.openai.com/v1/responses",
    surchargePercent: 0,
  });
});

test("a change starts a new round, up to three in stage 1", async () => {
  const context = newContext();
  const first = planComparison(main, context).roundId;
  const changed = {...context, casesMarkdown: `${casesMarkdown}\n`};
  assert.notEqual(planComparison(main, changed).roundId, first);
  assert.notEqual(
    planComparison({...main, reasoning: "low"}, context).roundId, first);

  const rounds = join(context.resultsDir, "rounds");
  mkdirSync(rounds, {recursive: true});
  writeFileSync(join(context.resultsDir, "ledger.jsonl"), [1, 2, 3, 4, 5].map((id) =>
    `${JSON.stringify({type: "reserve", id, cost: 0})}\n`).join(""));
  const addRound = (name: string) => {
    mkdirSync(join(rounds, name), {recursive: true});
    writeFileSync(join(rounds, name, "main.jsonl"), "{}\n");
  };
  for (const name of ["stage1-a", "stage1-b", "stage2-a"]) addRound(name);
  // A crash can leave a round without results. It does not count.
  mkdirSync(join(rounds, "stage1-empty"));
  assert.equal(planComparison(main, context).remaining.length, 830);
  addRound("stage1-c");
  assert.throws(() => planComparison(main, context), RunError);
  assert.throws(() => planComparison(
    {...main, stage: 2, reasoning: "low"}, context), RunError);
  assert.equal(planComparison(trial, context).remaining.length, 2);
  // An existing round can still continue.
  addRound(first);
  assert.equal(planComparison(main, context).remaining.length, 830);
});

test("rejects invalid options before any request", async () => {
  const api = fakeApi();
  for (const options of [
    {...main, caseIds: ["67"]},
    {...main, caseIds: ["H01"]},
    {...main, caseIds: [""]},
    {...main, repeat: 0},
    {...main, repeat: 6},
    {...main, stage: 2 as const},
  ]) {
    await assert.rejects(start(options, newContext(), api), RunError);
  }
  for (const key of ["", " ", "key\n", "ke\ny", "key\u200b", "“key”"]) {
    await assert.rejects(runComparison(trial, newContext(), {
      apiKeys: {...fakeKeys, openai: key}, request: api.request,
    }), RunError);
  }
  assert.equal(api.calls.length, 0);
});

test("commands call the API only with run --confirm", async () => {
  const context = newContext();
  const api = fakeApi();
  const lines: string[] = [];
  const run = (...args: string[]) => runCommand(args, {
    context,
    env: {
      [apiKeyNames.claude]: fakeKeys.claude,
      [apiKeyNames.openai]: fakeKeys.openai,
    },
    print: (line) => lines.push(line),
    request: api.request,
  });
  const trialArgs = ["--set", "main", "--cases", "01", "--repeat", "1"];

  assert.equal(await run("plan"), 0);
  assert.equal(await run("plan", ...trialArgs, "--confirm"), 0);
  assert.equal(await run("run", ...trialArgs), 0);
  assert.equal(api.calls.length, 0);
  assert.ok(!existsSync(context.resultsDir));

  assert.equal(await run("run", ...trialArgs, "--confirm"), 0);
  assert.equal(api.calls.length, 2);
  assert.ok(!lines.join("\n").includes(fakeKeys.claude));

  // The usual names could hold production keys, so they are not used.
  await assert.rejects(runCommand(["run", ...trialArgs, "--confirm"], {
    context,
    env: {ANTHROPIC_API_KEY: "a", OPENAI_API_KEY: "b"},
    print: () => undefined,
    request: api.request,
  }), RunError);
  assert.equal(api.calls.length, 2);

  const broken = fakeApi(() => error(401));
  assert.equal(await runCommand(["run", ...trialArgs, "--confirm"], {
    context,
    env: {[apiKeyNames.claude]: "a", [apiKeyNames.openai]: "b"},
    print: () => undefined,
    request: broken.request,
  }), 1);

  for (const args of [[], ["run"], ["review"], ["plan", "--stage", "3"],
    ["plan", "--unknown"], ["plan", "--repeat", "x"]]) {
    await assert.rejects(run(...args), RunError);
  }
});
