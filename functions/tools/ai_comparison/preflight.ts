// Checks the conditions that only people can confirm before any real request.
// approvals.json keeps dates and hashes only: this repository is public, so it
// must never hold names, account details or API keys.

import {createHash} from "node:crypto";

import {OverReserved, prices} from "./budget";
import {loadCases} from "./cases";
import {ModelSettings, Provider, providers} from "./providers";

// The date of the confirmation, as 2027-01-02. null means not confirmed.
type Confirmed = string | null;

export interface Approvals {
  // PR #13.
  uiMerged: Confirmed;
  // Every sentence and expected result, by a Japanese-speaking adult.
  cases: {confirmedOn: Confirmed; sha256: string | null};
  providers: Record<Provider, {
    // Written answer from the provider, see AI_ACCOUNT_ELIGIBILITY.md.
    eligibility: Confirmed;
    // The right account and a key that only this comparison uses.
    account: Confirmed;
    terms: Confirmed;
  }>;
  // Model ID, prices and where the data is processed.
  models: Record<string, {confirmedOn: Confirmed; sha256: string | null}>;
  // The final prompt and settings, before the holdout may be sent. Holds the
  // hash of every setting of the round, so any change needs a new approval.
  holdout: {confirmedOn: Confirmed; sha256: string | null};
  // Requests that cost more than reserved and whose cause was found. Every
  // other one blocks all further requests.
  acceptedOverReserved: OverReserved[];
}

export class ApprovalsError extends Error {
  constructor(message: string) {
    super(`approvals.json：${message}`);
    this.name = "ApprovalsError";
  }
}

export function readApprovals(text: string): Approvals {
  let value: unknown;
  try {
    value = JSON.parse(text);
  } catch {
    throw new ApprovalsError("無法讀取");
  }
  const root = fields(value, "最外層",
    ["uiMerged", "cases", "providers", "models", "holdout",
      "acceptedOverReserved"]);
  const byProvider = fields(root.providers, "providers", [...providers]);
  const models = fields(root.models, "models", Object.keys(prices));
  const accepted = root.acceptedOverReserved;
  if (!Array.isArray(accepted)) {
    throw new ApprovalsError("acceptedOverReserved 要是清單");
  }
  const readProvider = (provider: Provider) => {
    const entry = fields(byProvider[provider], provider,
      ["eligibility", "account", "terms"]);
    return {
      eligibility: date(entry.eligibility, `${provider}.eligibility`),
      account: date(entry.account, `${provider}.account`),
      terms: date(entry.terms, `${provider}.terms`),
    };
  };
  return {
    uiMerged: date(root.uiMerged, "uiMerged"),
    cases: hashed(root.cases, "cases"),
    providers: {claude: readProvider("claude"), openai: readProvider("openai")},
    models: Object.fromEntries(Object.entries(models).map(([model, entry]) =>
      [model, hashed(entry, model)])),
    holdout: hashed(root.holdout, "holdout"),
    acceptedOverReserved: accepted.map((value) => {
      const {request, cost} =
        fields(value, "acceptedOverReserved", ["request", "cost"]);
      if (!Number.isSafeInteger(request) || !Number.isFinite(cost)) {
        throw new ApprovalsError("acceptedOverReserved 要填請求編號與費用");
      }
      return {request, cost} as OverReserved;
    }),
  };
}

// Everything still missing. Trials follow the same rules, because PR #23 allows
// the first request only after all of them are confirmed.
export function findBlockers(
  approvals: Approvals,
  casesMarkdown: string,
  settings: Record<Provider, ModelSettings>,
): string[] {
  const blockers: string[] = [];
  const need = (isConfirmed: boolean, text: string) => {
    if (!isConfirmed) blockers.push(text);
  };

  const pending = loadCases(casesMarkdown)
    .filter((item) => item.pendingConfirmation).map(({id}) => `#${id}`);
  need(pending.length === 0, `題庫還有待成人確認的句子：${pending.join("、")}`);
  const {cases} = approvals;
  need(cases.confirmedOn !== null && cases.sha256 === sha256(casesMarkdown),
    cases.confirmedOn === null ? "題庫還沒有由懂日文的成人驗收" :
      "題庫在驗收後有修改，要重新驗收");
  need(approvals.uiMerged !== null, "還沒有確認 #13 已合併");

  for (const provider of providers) {
    const {eligibility, account, terms} = approvals.providers[provider];
    need(eligibility !== null, `${provider}：還沒有確認使用資格`);
    need(account !== null, `${provider}：還沒有確認帳戶與測試專用的金鑰`);
    need(terms !== null, `${provider}：還沒有確認條款`);
    const {model} = settings[provider];
    const approval = approvals.models[model];
    need(approval.confirmedOn !== null &&
      approval.sha256 === modelSha256(settings[provider]),
    approval.confirmedOn === null ? `${model}：還沒有確認模型、價格與處理地區` :
      `${model}：模型、價格或處理地區在確認後有修改，要重新確認`);
  }
  return blockers;
}

// Checked for the holdout only, also for its trials.
export function findHoldoutBlockers(
  {holdout}: Approvals,
  settingsSha256: string,
): string[] {
  if (holdout.confirmedOn === null) {
    return ["獨立回歸：還沒有核准最終的 prompt 與比較設定"];
  }
  return holdout.sha256 === settingsSha256 ? [] :
    ["獨立回歸：prompt、題庫或設定和核准的不同，要重新核准"];
}

// Both values must match, so a number from another computer's ledger, or one
// written down in advance, accepts nothing.
export function findUnaccepted(
  {acceptedOverReserved}: Approvals,
  overReserved: OverReserved[],
): OverReserved[] {
  return overReserved.filter(({request, cost}) => !acceptedOverReserved.some(
    (accepted) => accepted.request === request && accepted.cost === cost));
}

export function describeOverReserved({request, cost}: OverReserved): string {
  return `第 ${request} 次請求的實際費用（${cost} 美元）高於預留，還沒有確認原因`;
}

// Changes whenever something that the confirmation covered changes.
export function modelSha256(
  {model, region, endpoint, surchargePercent}: ModelSettings,
): string {
  return sha256(JSON.stringify(
    {model, region, endpoint, surchargePercent, price: prices[model]}));
}

export function sha256(text: string): string {
  return createHash("sha256").update(text).digest("hex");
}

// Unknown names are refused, so that nothing extra ends up in the file.
function fields(
  value: unknown,
  name: string,
  keys: string[],
): Record<string, unknown> {
  if (typeof value !== "object" || value === null ||
      Object.keys(value).sort().join() !== [...keys].sort().join()) {
    throw new ApprovalsError(`${name} 的欄位不正確`);
  }
  return value as Record<string, unknown>;
}

function date(value: unknown, name: string): Confirmed {
  if (value === null) return null;
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/u.test(value) ||
      new Date(`${value}T00:00:00Z`).toJSON()?.slice(0, 10) !== value) {
    throw new ApprovalsError(`${name} 要填 YYYY-MM-DD 或 null`);
  }
  return value;
}

function hashed(value: unknown, name: string) {
  const entry = fields(value, name, ["confirmedOn", "sha256"]);
  const hash = entry.sha256;
  if (hash !== null &&
      (typeof hash !== "string" || !/^[0-9a-f]{64}$/u.test(hash))) {
    throw new ApprovalsError(`${name}.sha256 不正確`);
  }
  return {confirmedOn: date(entry.confirmedOn, `${name}.confirmedOn`), sha256: hash};
}
