// Keeps the whole comparison under 10 US dollars and 4,000 requests.
// The ledger is append-only and shared by every round, trial and restart.

import {existsSync} from "node:fs";

import {appendJsonLine, readJsonLines} from "./json_lines";
import {ModelSettings, TokenUsage} from "./providers";

export const maxTotalCost = 10;
export const maxTotalRequests = 4000;

// US dollars per 1 million tokens, checked on 2027-01-02.
// Check them again before the first real request.
export const prices: Record<string, {
  input: number;
  cacheRead: number;
  cacheWrite: number;
  output: number;
}> = {
  "claude-haiku-5-5": {
    input: 0.1, cacheRead: 0.01, cacheWrite: 0.125, output: 0.5,
  },
  "gpt-6-luna": {
    input: 0.1, cacheRead: 0.01, cacheWrite: 0.125, output: 0.5,
  },
  "claude-sonnet-5-6": {
    input: 2, cacheRead: 0.1, cacheWrite: 2.5, output: 10,
  },
  "gpt-6.1-terra": {
    input: 1, cacheRead: 0.05, cacheWrite: 1.25, output: 5,
  },
};

// Covers text that the provider adds, such as the format instructions.
const extraInputTokens = 2000;

export class BudgetLimitError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "BudgetLimitError";
  }
}

export class LedgerError extends Error {
  constructor(message: string) {
    super(`費用紀錄有問題，已停止：${message}`);
    this.name = "LedgerError";
  }
}

// A token is at least one byte, so the body size is a safe upper limit.
export function maxCost(settings: ModelSettings, body: string): number {
  const price = priceOf(settings.model);
  const inputTokens = Buffer.byteLength(body, "utf8") + extraInputTokens;
  return withSurcharge(settings,
    inputTokens * Math.max(price.input, price.cacheWrite) +
    settings.maxOutputTokens * price.output);
}

export function actualCost(settings: ModelSettings, usage: TokenUsage): number {
  const price = priceOf(settings.model);
  return withSurcharge(settings,
    usage.inputTokens * price.input +
    usage.cacheReadTokens * price.cacheRead +
    usage.cacheWriteTokens * price.cacheWrite +
    usage.outputTokens * price.output);
}

// Some regions cost more for the same tokens.
function withSurcharge({surchargePercent}: ModelSettings, cost: number) {
  return cost * (100 + surchargePercent) / 100 / 1_000_000;
}

function priceOf(model: string) {
  if (!Object.hasOwn(prices, model)) throw new Error(`沒有 ${model} 的價格`);
  return prices[model];
}

// A request that cost more than reserved. The cost ties it to one ledger.
export interface OverReserved {
  request: number;
  cost: number;
}

// Saved together with the request, so neither can be lost without the other.
export interface HoldoutUse {
  stage: number;
  settingsSha256: string;
  promptSha256: string;
  input: string;
}

interface LedgerEntry {
  type: "reserve" | "settle";
  id: number;
  cost: number;
  at: string;
  purpose?: string;
  holdout?: HoldoutUse;
}

export class BudgetLedger {
  private readonly costs = new Map<number, number>();
  private readonly settled = new Set<number>();
  // Requests that cost more than reserved, so the estimate cannot be trusted.
  readonly overReserved: OverReserved[] = [];
  // Every holdout sentence that was sent, with its settings.
  readonly holdoutUses: HoldoutUse[] = [];

  // Every saved result used at least one request, so fewer requests than
  // results mean that the ledger was deleted or replaced by an older copy.
  constructor(private readonly path: string, savedResults: number) {
    if (!existsSync(path)) {
      if (savedResults > 0) {
        throw new LedgerError("已有測試結果，但找不到費用紀錄");
      }
      return;
    }
    let entries: unknown[];
    try {
      entries = readJsonLines(path);
    } catch {
      throw new LedgerError("檔案損壞");
    }
    for (const entry of entries) this.load(entry as LedgerEntry);
    if (this.requests < savedResults) {
      throw new LedgerError("請求次數少於已保存的測試結果");
    }
  }

  get requests(): number {
    return this.costs.size;
  }

  get totalCost(): number {
    return [...this.costs.values()].reduce((sum, cost) => sum + cost, 0);
  }

  // Call before every request, retries included.
  reserve(cost: number, purpose: string, holdout?: HoldoutUse): number {
    if (this.requests + 1 > maxTotalRequests) {
      throw new BudgetLimitError(`已達請求數上限 ${maxTotalRequests} 次`);
    }
    if (this.totalCost + cost > maxTotalCost) {
      throw new BudgetLimitError(`下一次呼叫可能超過 ${maxTotalCost} 美元`);
    }
    const id = this.requests + 1;
    this.append({type: "reserve", id, cost, at: now(), purpose, holdout});
    this.costs.set(id, cost);
    if (holdout) this.holdoutUses.push(holdout);
    return id;
  }

  // Without a settle, the highest possible cost stays reserved.
  // Returns false when the real cost is higher than the reserved one.
  settle(id: number, cost: number): boolean {
    const reserved = this.costs.get(id);
    if (reserved === undefined || this.settled.has(id)) {
      throw new LedgerError(`無法結算第 ${id} 次請求`);
    }
    this.append({type: "settle", id, cost, at: now()});
    this.applySettle(id, cost, reserved);
    return cost <= reserved;
  }

  costOf(id: number): number {
    return this.costs.get(id) ?? 0;
  }

  private load(entry: LedgerEntry): void {
    const {type, id, cost} = entry ?? {};
    const isNext = type === "reserve" && id === this.requests + 1;
    const isOpen = type === "settle" && this.costs.has(id) &&
      !this.settled.has(id);
    if (!(isNext || isOpen) || !Number.isFinite(cost) || cost < 0) {
      throw new LedgerError("內容不一致");
    }
    if (type === "settle") {
      this.applySettle(id, cost, this.costs.get(id) as number);
      return;
    }
    this.costs.set(id, cost);
    const {purpose, holdout} = entry;
    if (holdout === undefined && !purpose?.includes("/holdout/")) return;
    if (!isHoldoutUse(holdout)) {
      throw new LedgerError("獨立回歸的使用紀錄不完整");
    }
    this.holdoutUses.push(holdout);
  }

  private applySettle(id: number, cost: number, reserved: number): void {
    if (cost > reserved) this.overReserved.push({request: id, cost});
    this.costs.set(id, cost);
    this.settled.add(id);
  }

  private append(entry: LedgerEntry): void {
    appendJsonLine(this.path, entry);
  }
}

function isHoldoutUse(value: unknown): value is HoldoutUse {
  const {stage, settingsSha256, promptSha256, input} =
    (value ?? {}) as Partial<HoldoutUse>;
  return (stage === 1 || stage === 2) &&
    [settingsSha256, promptSha256].every((hash) =>
      typeof hash === "string" && /^[0-9a-f]{64}$/u.test(hash)) &&
    typeof input === "string" && input !== "";
}

function now(): string {
  return new Date().toISOString();
}
