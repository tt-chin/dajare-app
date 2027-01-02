// Runs the comparison one request at a time and saves every response, so a
// stopped run can continue without repeating finished work.

import {
  existsSync,
  mkdirSync,
  readFileSync,
  readdirSync,
  renameSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import {join} from "node:path";

import {
  BudgetLedger,
  BudgetLimitError,
  HoldoutUse,
  OverReserved,
  actualCost,
  maxCost,
} from "./budget";
import {ComparisonCase, loadCases} from "./cases";
import {
  BackendEvaluation,
  ModelEvaluation,
  evaluateBackend,
  evaluateModel,
} from "./evaluate";
import {findUsedInputs, hashPrompt} from "./holdout";
import {appendJsonLine, readJsonLines} from "./json_lines";
import {
  Approvals,
  describeOverReserved,
  findBlockers,
  findHoldoutBlockers,
  findUnaccepted,
  sha256,
} from "./preflight";
import {
  ModelSettings,
  ProcessingSettings,
  Provider,
  ProviderResponse,
  Reasoning,
  Stage,
  anthropicVersion,
  buildRequestBody,
  callProvider,
  comparisonPromptVersion,
  providers,
  requestTimeoutMs,
  settingsFor,
} from "./providers";

export const fullRepeat = 5;
// Stage 1: the first round and two corrections. Stage 2: one round.
export const maxRounds: Record<Stage, number> = {1: 3, 2: 1};
export const maxConsecutiveFailures = 3;
const maxAttempts = 2;
const retryDelayMs = 5000;

export interface RunOptions {
  set: "main" | "holdout";
  stage: Stage;
  reasoning: Reasoning;
  // Fewer sentences or repeats make a trial, which is not a real result.
  caseIds?: string[];
  repeat: number;
}

export interface RunContext {
  casesMarkdown: string;
  approvals: Approvals;
  resultsDir: string;
}

export interface RunDependencies {
  apiKeys: Record<Provider, string>;
  request?: typeof fetch;
  sleep?: (ms: number) => Promise<void>;
  onProgress?: (done: number, total: number) => void;
}

export interface ScheduledCall {
  provider: Provider;
  item: ComparisonCase;
  repeat: number;
}

export interface ResponseRecord {
  caseId: string;
  set: RunOptions["set"];
  provider: Provider;
  model: string;
  repeat: number;
  at: string;
  input: string;
  stopKind: ProviderResponse["stopKind"];
  outputText?: string;
  modelEvaluation: ModelEvaluation;
  backendEvaluation: BackendEvaluation;
  // Time of the last attempt only.
  latencyMs: number;
  // All attempts and the wait between them.
  totalMs: number;
  errorCode?: string;
  httpStatus?: number;
  retries: number;
  usage?: ProviderResponse["usage"];
  // All attempts. Uses the reserved cost when the real one is unknown.
  cost: number;
  rawResponse?: unknown;
}

export interface RunPlan {
  roundId: string;
  // Every setting of the round. The approval of the holdout holds this value.
  settingsSha256: string;
  isTrial: boolean;
  settings: Record<Provider, ModelSettings>;
  calls: ScheduledCall[];
  remaining: ScheduledCall[];
  // Highest possible cost of the remaining calls, without retries.
  maxRemainingCost: number;
  usedCost: number;
  usedRequests: number;
  // What must be confirmed or fixed before any request.
  blockers: string[];
  // Requests over their reserved cost, without a known cause.
  overReserved: OverReserved[];
  // Whether the holdout sentences were sent before. Only for the holdout.
  holdoutStatus?: string;
}

export interface RunResult {
  roundId: string;
  completed: number;
  remaining: string[];
  // Missing when everything finished.
  stopReason?: string;
  usedCost: number;
  usedRequests: number;
}

export class RunError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "RunError";
  }
}

// Repeats are spread over the whole round and the providers take turns going
// first, so a slow period does not affect only one of them.
export function buildSchedule(
  cases: ComparisonCase[],
  repeats: number,
): ScheduledCall[] {
  const calls: ScheduledCall[] = [];
  for (let repeat = 1; repeat <= repeats; repeat += 1) {
    cases.forEach((item, index) => {
      const order = (index + repeat) % 2 === 1 ?
        providers : [...providers].reverse();
      for (const provider of order) calls.push({provider, item, repeat});
    });
  }
  return calls;
}

// Any change to these values starts a new round for both providers. The
// sample requests cover the model, prompt, schema and every other parameter.
function roundSettings(options: RunOptions, casesMarkdown: string) {
  const settings = settingsFor(options.stage, options.reasoning);
  const sampleRequest = (provider: Provider) =>
    JSON.parse(buildRequestBody("例", settings[provider])) as unknown;
  return {
    stage: options.stage,
    promptVersion: comparisonPromptVersion,
    requests: {
      claude: sampleRequest("claude"),
      openai: sampleRequest("openai"),
    },
    anthropicVersion,
    processing: {
      claude: processingOf(settings.claude),
      openai: processingOf(settings.openai),
    },
    requestTimeoutMs,
    maxAttempts,
    retryDelayMs,
    casesSha256: sha256(casesMarkdown),
  };
}

function processingOf(
  {region, endpoint, surchargePercent}: ModelSettings,
): ProcessingSettings {
  return {region, endpoint, surchargePercent};
}

export function roundFingerprint(
  options: RunOptions,
  casesMarkdown: string,
): string {
  return roundIdOf(options.stage, settingsSha256Of(options, casesMarkdown));
}

function roundIdOf(stage: number, settingsSha256: string): string {
  return `stage${stage}-${settingsSha256.slice(0, 12)}`;
}

function settingsSha256Of(options: RunOptions, casesMarkdown: string): string {
  return sha256(JSON.stringify(roundSettings(options, casesMarkdown)));
}

// Reads the saved state only. Creates no files and needs no API key.
export function planComparison(
  options: RunOptions,
  context: RunContext,
): RunPlan {
  return prepare(options, context).plan;
}

export interface Round {
  set: RunOptions["set"];
  roundId: string;
  roundDir: string;
  cases: ComparisonCase[];
  records: ResponseRecord[];
  progress: RoundProgress;
}

export interface RoundProgress {
  models: Record<Provider, string>;
  remaining: ScheduledCall[];
  // Why the last run stopped. Missing when it finished, is still running or
  // crashed.
  stopReason?: string;
  // Every round and trial together.
  overReserved: OverReserved[];
  usedCost: number;
  usedRequests: number;
}

// Kept as .json: every .jsonl file in a round counts as results.
interface RunStatus {
  state: "running" | "finished" | "stopped";
  at: string;
  stopReason?: string;
}

export function requireFinished({progress: {remaining}}: Round): void {
  if (remaining.length > 0) {
    throw new RunError(
      `這一輪還有 ${remaining.length} 次沒有完成，不能審查或判斷是否通過`);
  }
}

export function readRound(
  options: Pick<RunOptions, "set" | "stage" | "reasoning">,
  context: RunContext,
): Round {
  const {plan, roundDir, resultsPath} =
    prepare({...options, repeat: fullRepeat}, context);
  const status = readStatus(roundDir, options.set);
  if (!existsSync(resultsPath) && status === undefined) {
    throw new RunError("這一輪還沒有開始");
  }
  return {
    set: options.set,
    roundId: plan.roundId,
    roundDir,
    cases: loadCases(context.casesMarkdown)
      .filter((item) => item.set === options.set),
    records: existsSync(resultsPath) ?
      readJsonLines(resultsPath) as ResponseRecord[] : [],
    progress: {
      models: {
        claude: plan.settings.claude.model,
        openai: plan.settings.openai.model,
      },
      remaining: plan.remaining,
      stopReason: status?.stopReason,
      overReserved: plan.overReserved,
      usedCost: plan.usedCost,
      usedRequests: plan.usedRequests,
    },
  };
}

function prepare(options: RunOptions, context: RunContext) {
  const allCases = loadCases(context.casesMarkdown);
  const inSet = allCases.filter((item) => item.set === options.set);
  const cases = selectCases(inSet, options.caseIds);
  const isTrial = options.caseIds !== undefined ||
    options.repeat !== fullRepeat;
  if (!Number.isInteger(options.repeat) || options.repeat < 1 ||
      options.repeat > fullRepeat) {
    throw new RunError(`--repeat 必須是 1～${fullRepeat}`);
  }
  if (options.stage === 2 && options.reasoning === "none") {
    throw new RunError("第二步不能關閉推理");
  }

  const roundId = roundFingerprint(options, context.casesMarkdown);
  const settingsSha256 = settingsSha256Of(options, context.casesMarkdown);
  const roundsDir = join(context.resultsDir, "rounds");
  const trialsDir = join(context.resultsDir, "trials");
  const roundDir = join(roundsDir, roundId);
  // A round counts once it has a saved result.
  const savedRounds = listDirectory(roundsDir).filter((name) =>
    listResultFiles(join(roundsDir, name)).length > 0);
  const resultFiles = [
    ...savedRounds.flatMap((name) => listResultFiles(join(roundsDir, name))),
    ...listResultFiles(trialsDir),
  ];

  const ledger = new BudgetLedger(
    join(context.resultsDir, "ledger.jsonl"),
    resultFiles.reduce((sum, path) => sum + readJsonLines(path).length, 0));

  const holdoutBlockers: string[] = [];
  let holdoutStatus: string | undefined;
  if (options.set === "holdout") {
    const main = allCases.filter((item) => item.set === "main");
    const done = readFinished(join(roundDir, "main.jsonl"));
    if (buildSchedule(main, fullRepeat).some((call) => !done.has(keyOf(call)))) {
      throw new RunError("要先以相同的設定完成主要測試，才能執行獨立回歸");
    }
    holdoutBlockers.push(
      ...findHoldoutBlockers(context.approvals, settingsSha256));
    const usage = checkHoldoutUse(inSet, ledger.holdoutUses, roundsDir,
      {stage: options.stage, settingsSha256, promptSha256: hashPrompt()});
    holdoutStatus = usage.status;
    if (usage.blocker !== undefined) holdoutBlockers.push(usage.blocker);
  }
  const stageRounds = savedRounds.filter((name) =>
    name.startsWith(`stage${options.stage}-`));
  if (!isTrial && !stageRounds.includes(roundId) &&
      stageRounds.length >= maxRounds[options.stage]) {
    throw new RunError(
      `第 ${options.stage} 步最多 ${maxRounds[options.stage]} 輪，不能再開始新的一輪`);
  }

  const resultsPath = join(roundDir, `${options.set}.jsonl`);
  const calls = buildSchedule(cases, options.repeat);
  // A trial always runs again. It never counts as a finished result.
  const done = isTrial ? new Set<string>() : readFinished(resultsPath);
  const remaining = calls.filter((call) => !done.has(keyOf(call)));
  const settings = settingsFor(options.stage, options.reasoning);

  const overReserved =
    findUnaccepted(context.approvals, ledger.overReserved);

  const plan: RunPlan = {
    roundId,
    settingsSha256,
    isTrial,
    settings,
    calls,
    remaining,
    maxRemainingCost: remaining.reduce((sum, call) =>
      sum + maxCostOf(call, settings[call.provider]), 0),
    usedCost: ledger.totalCost,
    usedRequests: ledger.requests,
    blockers: [
      ...findBlockers(context.approvals, context.casesMarkdown, settings),
      ...holdoutBlockers,
      ...overReserved.map(describeOverReserved),
    ],
    overReserved,
    holdoutStatus,
  };
  return {plan, ledger, roundDir, trialsDir, resultsPath};
}

// Any used sentence decides for the whole set, also for a trial of another.
function checkHoldoutUse(
  holdout: ComparisonCase[],
  allUses: readonly HoldoutUse[],
  roundsDir: string,
  current: Omit<HoldoutUse, "input">,
): {status: string; blocker?: string} {
  const uses = allUses.filter((use) =>
    holdout.some(({input}) => input === use.input));
  const used = findUsedInputs(uses, current);
  if (used.size > 0) {
    const ids = holdout.filter(({input}) => used.has(input)).map(({id}) => id);
    return {status: "不能使用", blocker: "獨立回歸：這些句子已用其他設定測試過，" +
      `要換成沒有用過的句子並重新核准：${ids.join("、")}`};
  }
  // Only stage 2 gets here with uses of stage 1 and other settings.
  const earlier = uses.filter((use) =>
    use.settingsSha256 !== current.settingsSha256);
  if (!earlier.every((use) => isHoldoutFinished(holdout,
    join(roundsDir, roundIdOf(use.stage, use.settingsSha256))))) {
    return {status: "第一步沒有完整使用目前的句子",
      blocker: "獨立回歸：第一步沒有完整測試目前的句子，" +
        "要先完成第一步的正式獨立回歸，第二步才能使用同一組句子。" +
        "題庫在第一步之後改過時，要更換用過的句子"};
  }
  if (earlier.length > 0) return {status: "第一步已完整使用，可以沿用"};
  return {status: uses.length > 0 ? "已用這組設定測試過（包含試跑）" : "尚未使用"};
}

// Trials are saved elsewhere, so they never count. The sentence is compared
// too, because a number can get a new sentence.
function isHoldoutFinished(
  holdout: ComparisonCase[],
  roundDir: string,
): boolean {
  const path = join(roundDir, "holdout.jsonl");
  if (!existsSync(path)) return false;
  const saved = new Set((readJsonLines(path) as ResponseRecord[])
    .map(({provider, input, repeat}) =>
      JSON.stringify([provider, input, repeat])));
  return buildSchedule(holdout, fullRepeat).every(({provider, item, repeat}) =>
    saved.has(JSON.stringify([provider, item.input, repeat])));
}

export async function runComparison(
  options: RunOptions,
  context: RunContext,
  dependencies: RunDependencies,
): Promise<RunResult> {
  for (const provider of providers) {
    if (dependencies.apiKeys[provider].trim() === "") {
      throw new RunError(`沒有設定 ${provider} 的 API 金鑰`);
    }
    // fetch would reject such a key, which looks like a connection failure.
    if (!/^[\x21-\x7e]+$/u.test(dependencies.apiKeys[provider])) {
      throw new RunError(`${provider} 的 API 金鑰含有空白、換行或隱藏字元`);
    }
  }

  mkdirSync(context.resultsDir, {recursive: true});
  const unlock = lock(context.resultsDir);
  try {
    return await runLocked(options, context, dependencies);
  } finally {
    unlock();
  }
}

async function runLocked(
  options: RunOptions,
  context: RunContext,
  dependencies: RunDependencies,
): Promise<RunResult> {
  const {plan, ledger, roundDir, trialsDir, resultsPath} =
    prepare(options, context);
  if (plan.blockers.length > 0) {
    throw new RunError(`還不能呼叫 API：\n- ${plan.blockers.join("\n- ")}`);
  }
  const saveState = (status: Omit<RunStatus, "at">) => {
    // A finished round keeps its state when it is run again.
    if (plan.isTrial || plan.remaining.length === 0) return;
    saveJson(roundDir, statusFileName(options.set),
      {...status, at: new Date().toISOString()});
  };
  saveState({state: "running"});
  let outputPath = resultsPath;
  if (plan.isTrial) {
    mkdirSync(trialsDir, {recursive: true});
    const time = new Date().toISOString().replaceAll(":", "-");
    outputPath = join(trialsDir, `${time}-${plan.roundId}.jsonl`);
  }

  const failures: Record<Provider, number> = {claude: 0, openai: 0};
  let completed = 0;
  let stopReason: string | undefined;

  for (const call of plan.remaining) {
    let outcome: CallOutcome;
    try {
      outcome = await callWithRetry(
        call, plan.settings[call.provider], ledger, dependencies,
        `${plan.isTrial ? "trial" : plan.roundId}/${options.set}/${keyOf(call)}`,
        options.set === "main" ? undefined : {
          stage: options.stage,
          settingsSha256: plan.settingsSha256,
          promptSha256: hashPrompt(),
          input: call.item.input,
        });
    } catch (error) {
      if (!(error instanceof BudgetLimitError)) throw error;
      stopReason = error.message;
      break;
    }

    const {response} = outcome;
    // Money was spent above the reservation, so that result is always kept.
    if (isSetupError(response) && !outcome.isOverReserved) {
      const code = [response.httpStatus, response.errorCode]
        .filter((value) => value !== undefined).join(" ");
      stopReason =
        `${call.provider} 拒絕了請求，請檢查設定、金鑰或額度（${code}）`;
      break;
    }

    // The round starts with its first saved result, so a wrong key does not
    // use up a round.
    if (!plan.isTrial) {
      saveSettings(roundDir, roundSettings(options, context.casesMarkdown));
    }
    appendJsonLine(outputPath, createRecord(
      call, options.set, plan.settings[call.provider], outcome));
    completed += 1;
    dependencies.onProgress?.(completed, plan.remaining.length);

    if (outcome.isOverReserved) {
      stopReason = `${call.provider} 的實際費用高於預留的最高費用，請檢查價格與估算`;
      break;
    }
    failures[call.provider] = response.stopKind === "service_error" ?
      failures[call.provider] + 1 : 0;
    if (failures[call.provider] >= maxConsecutiveFailures) {
      stopReason = `${call.provider} 連續 ${maxConsecutiveFailures} 句服務錯誤`;
      break;
    }
  }

  saveState({state: stopReason === undefined ? "finished" : "stopped",
    stopReason});
  return {
    roundId: plan.roundId,
    completed,
    remaining: plan.remaining.slice(completed).map(keyOf),
    stopReason,
    usedCost: ledger.totalCost,
    usedRequests: ledger.requests,
  };
}

interface CallOutcome {
  response: ProviderResponse;
  retries: number;
  totalMs: number;
  cost: number;
  isOverReserved: boolean;
}

async function callWithRetry(
  call: ScheduledCall,
  settings: ModelSettings,
  ledger: BudgetLedger,
  {apiKeys, request = fetch, sleep = wait}: RunDependencies,
  purpose: string,
  holdout?: HoldoutUse,
): Promise<CallOutcome> {
  const startedAt = performance.now();
  let cost = 0;
  for (let attempt = 1; ; attempt += 1) {
    const id = ledger.reserve(maxCostOf(call, settings), purpose, holdout);
    const response = await callProvider(
      call.item.input, settings, apiKeys[call.provider], request);
    const isOverReserved = response.usage !== undefined &&
      !ledger.settle(id, actualCost(settings, response.usage));
    cost += ledger.costOf(id);

    // A wrong estimate could break the budget, so it also ends the retries.
    if (isOverReserved || attempt === maxAttempts || !canRetry(response)) {
      const totalMs = Math.round(performance.now() - startedAt);
      return {response, retries: attempt - 1, totalMs, cost, isOverReserved};
    }
    await sleep(retryDelayMs);
  }
}

// Only connection failures, 429 and 5xx. Never a timeout or a bad answer.
function canRetry({stopKind, errorCode, httpStatus}: ProviderResponse) {
  if (stopKind !== "service_error" || errorCode === "insufficient_quota") {
    return false;
  }
  return errorCode === "network" || httpStatus === 429 ||
    (httpStatus !== undefined && httpStatus >= 500);
}

// The request itself is wrong, so this says nothing about the model.
function isSetupError({errorCode, httpStatus}: ProviderResponse): boolean {
  if (errorCode === "insufficient_quota") return true;
  return httpStatus !== undefined && httpStatus >= 400 && httpStatus < 500 &&
    httpStatus !== 408 && httpStatus !== 429;
}

function createRecord(
  {provider, item, repeat}: ScheduledCall,
  set: RunOptions["set"],
  settings: ModelSettings,
  {response, retries, totalMs, cost}: CallOutcome,
): ResponseRecord {
  return {
    caseId: item.id,
    set,
    provider,
    model: settings.model,
    repeat,
    at: new Date().toISOString(),
    input: item.input,
    stopKind: response.stopKind,
    outputText: response.outputText,
    modelEvaluation: evaluateModel(response),
    backendEvaluation: evaluateBackend(item.input, response),
    latencyMs: response.latencyMs,
    totalMs,
    errorCode: response.errorCode,
    httpStatus: response.httpStatus,
    retries,
    usage: response.usage,
    cost,
    rawResponse: response.rawResponse,
  };
}

function selectCases(
  cases: ComparisonCase[],
  ids: string[] | undefined,
): ComparisonCase[] {
  if (ids === undefined) return cases;
  const unknown = ids.filter((id) => !cases.some((item) => item.id === id));
  if (ids.length === 0 || unknown.length > 0) {
    throw new RunError(`這一組沒有這些編號：${unknown.join("、")}`);
  }
  return cases.filter((item) => ids.includes(item.id));
}

function maxCostOf(call: ScheduledCall, settings: ModelSettings): number {
  return maxCost(settings, buildRequestBody(call.item.input, settings));
}

function keyOf({provider, item, repeat}: ScheduledCall): string {
  return `${provider}/${item.id}/${repeat}`;
}

function readFinished(path: string): Set<string> {
  if (!existsSync(path)) return new Set();
  return new Set((readJsonLines(path) as ResponseRecord[]).map((record) =>
    `${record.provider}/${record.caseId}/${record.repeat}`));
}

function listResultFiles(path: string): string[] {
  return listDirectory(path).filter((name) => name.endsWith(".jsonl"))
    .map((name) => join(path, name));
}

function saveSettings(roundDir: string, settings: unknown): void {
  if (existsSync(join(roundDir, "settings.json"))) return;
  saveJson(roundDir, "settings.json", settings);
}

function statusFileName(set: RunOptions["set"]): string {
  return `${set}.status.json`;
}

function readStatus(
  roundDir: string,
  set: RunOptions["set"],
): RunStatus | undefined {
  const path = join(roundDir, statusFileName(set));
  return existsSync(path) ?
    JSON.parse(readFileSync(path, "utf8")) as RunStatus : undefined;
}

// Renamed into place, so a crash cannot leave a half-written file.
function saveJson(roundDir: string, name: string, value: unknown): void {
  const path = join(roundDir, name);
  mkdirSync(roundDir, {recursive: true});
  writeFileSync(`${path}.tmp`, `${JSON.stringify(value, null, 2)}\n`);
  renameSync(`${path}.tmp`, path);
}

function listDirectory(path: string): string[] {
  return existsSync(path) ? readdirSync(path) : [];
}

// A lock left by a crash is never removed automatically: another run may
// still be spending money.
function lock(resultsDir: string): () => void {
  const path = join(resultsDir, "run.lock");
  try {
    writeFileSync(path,
      `pid ${process.pid}, ${new Date().toISOString()}\n`, {flag: "wx"});
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code !== "EEXIST") throw error;
    throw new RunError(
      `另一個測試可能還在執行。確認沒有在執行後，再手動刪除 ${path}`);
  }
  return () => rmSync(path);
}

function wait(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}
