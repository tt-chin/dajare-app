// Calls the Claude and OpenAI APIs and returns both in the same shape.
// Errors keep only a status and a short code: error messages from a provider
// can repeat parts of the request or the API key.

import {judgeSystemPrompt, promptVersion} from "../../src/gemini";
import {ModelResponse} from "./evaluate";

export type Provider = "claude" | "openai";
export type Stage = 1 | 2;
export type Reasoning = "none" | "low";

// Where a provider processes the text. Claude takes the region as a request
// parameter ("global" or "us"). OpenAI uses another address for each region.
export interface ProcessingSettings {
  region: string;
  endpoint: string;
  // Added to every price, such as 10 for a region that costs 10% more.
  surchargePercent: number;
}

export interface ModelSettings extends ProcessingSettings {
  provider: Provider;
  model: string;
  reasoning: Reasoning;
  maxOutputTokens: number;
}

export interface TokenUsage {
  // Input that was neither read from nor written to a cache.
  inputTokens: number;
  cacheReadTokens: number;
  cacheWriteTokens: number;
  // Includes reasoning tokens, which are billed as output.
  outputTokens: number;
  reasoningTokens: number;
}

export interface ProviderResponse extends ModelResponse {
  latencyMs: number;
  // Missing when the provider did not say how many tokens were used.
  usage?: TokenUsage;
  errorCode?: string;
  httpStatus?: number;
  rawResponse?: unknown;
}

export const providers: readonly Provider[] = ["claude", "openai"];
export const requestTimeoutMs = 30_000;
export const anthropicVersion = "2026-10-21";
export const comparisonPromptVersion = "dajare-judge-v2";

// The default of each provider. Not approved yet: PR #23 first asks OpenAI
// about Japan. Add another region only with its documented endpoint and fee.
const globalProcessing: Record<Provider, ProcessingSettings> = {
  claude: {
    region: "global",
    endpoint: "https://api.anthropic.com/v1/messages",
    surchargePercent: 0,
  },
  openai: {
    region: "global",
    endpoint: "https://api.openai.com/v1/responses",
    surchargePercent: 0,
  },
};

// v1 with the limits that the backend already checks: the lengths, and both
// words for every dajare. v1 lets the model leave the words empty.
export const comparisonSystemPrompt = replaceAllOf(judgeSystemPrompt, [
  [
    "- ダジャレでない場合や語の組を特定できない場合、word1とword2は空文字にできます。",
    "- isDajareがtrueの場合は、word1とword2の両方に、実際にかかっている語を必ず入れてください。\n" +
    "- かかっている語の組を特定できない場合は、isDajareをfalseにしてください。\n" +
    "- word1とword2を空文字にできるのは、isDajareがfalseの場合だけです。\n" +
    "- commentは120文字以内、word1とword2はそれぞれ40文字以内にしてください。",
  ],
  [`Prompt ID: ${promptVersion}`, `Prompt ID: ${comparisonPromptVersion}`],
]);

// Stops when v1 no longer has the text, instead of silently keeping it.
export function replaceAllOf(text: string, pairs: [string, string][]): string {
  return pairs.reduce((result, [from, to]) => {
    if (result.split(from).length !== 2) {
      throw new Error(`v1 的 prompt 已變更，找不到：${from}`);
    }
    return result.replace(from, () => to);
  }, text);
}

// No score range or length limits: Claude rejects or ignores them.
// The backend parser still checks both.
export const comparisonSchema = {
  type: "object",
  properties: {
    isDajare: {type: "boolean"},
    score: {type: "integer"},
    word1: {type: "string"},
    word2: {type: "string"},
    comment: {type: "string"},
  },
  required: ["isDajare", "score", "word1", "word2", "comment"],
  additionalProperties: false,
};

// The region is set per model, because not every model supports every region.
const models: Record<Stage, Record<Provider,
  ProcessingSettings & {model: string}>> = {
    1: {
      claude: {model: "claude-haiku-5-5", ...globalProcessing.claude},
      openai: {model: "gpt-6-luna", ...globalProcessing.openai},
    },
    2: {
      claude: {model: "claude-sonnet-5-6", ...globalProcessing.claude},
      openai: {model: "gpt-6.1-terra", ...globalProcessing.openai},
    },
  };

export function settingsFor(
  stage: Stage,
  reasoning: Reasoning,
): Record<Provider, ModelSettings> {
  const create = (provider: Provider): ModelSettings => ({
    provider,
    ...models[stage][provider],
    reasoning,
    maxOutputTokens: stage === 1 ? 1024 : 2048,
  });
  return {claude: create("claude"), openai: create("openai")};
}

export function buildRequestBody(
  text: string,
  settings: ModelSettings,
): string {
  const {model, reasoning, maxOutputTokens} = settings;
  const input = JSON.stringify({contentToJudge: text});

  if (settings.provider === "claude") {
    const format = {type: "json_schema", schema: comparisonSchema};
    return JSON.stringify({
      model,
      max_tokens: maxOutputTokens,
      // Always sent, so a default of the workspace cannot change it.
      inference_geo: settings.region,
      system: comparisonSystemPrompt,
      messages: [{role: "user", content: input}],
      ...(reasoning === "none" ?
        {thinking: {type: "disabled"}, output_config: {format}} :
        {output_config: {format, effort: reasoning}}),
    });
  }
  return JSON.stringify({
    model,
    max_output_tokens: maxOutputTokens,
    store: false,
    input: [
      {role: "system", content: comparisonSystemPrompt},
      {role: "user", content: input},
    ],
    reasoning: {effort: reasoning},
    text: {
      format: {
        type: "json_schema",
        name: "dajare_judgement",
        schema: comparisonSchema,
        strict: true,
      },
    },
  });
}

export function callProvider(
  text: string,
  settings: ModelSettings,
  apiKey: string,
  request: typeof fetch = fetch,
  timeoutMs = requestTimeoutMs,
): Promise<ProviderResponse> {
  const call = settings.provider === "claude" ? callClaude : callOpenAI;
  return call(text, settings, apiKey, request, timeoutMs);
}

export function callClaude(
  text: string,
  settings: ModelSettings,
  apiKey: string,
  request: typeof fetch = fetch,
  timeoutMs = requestTimeoutMs,
): Promise<ProviderResponse> {
  return send(settings.endpoint, {
    "x-api-key": apiKey,
    "anthropic-version": anthropicVersion,
  }, buildRequestBody(text, settings), readClaude, request, timeoutMs);
}

export function callOpenAI(
  text: string,
  settings: ModelSettings,
  apiKey: string,
  request: typeof fetch = fetch,
  timeoutMs = requestTimeoutMs,
): Promise<ProviderResponse> {
  return send(settings.endpoint, {
    "Authorization": `Bearer ${apiKey}`,
  }, buildRequestBody(text, settings), readOpenAI, request, timeoutMs);
}

type ParsedBody = Omit<ProviderResponse, "latencyMs" | "rawResponse">;

async function send(
  url: string,
  headers: Record<string, string>,
  body: string,
  read: (body: unknown) => ParsedBody,
  request: typeof fetch,
  timeoutMs: number,
): Promise<ProviderResponse> {
  const startedAt = performance.now();
  const elapsed = () => Math.round(performance.now() - startedAt);
  const failed = (errorCode: string, httpStatus?: number) => ({
    stopKind: "service_error" as const,
    latencyMs: elapsed(),
    errorCode,
    httpStatus,
  });

  let response: Response;
  let responseText: string;
  try {
    response = await request(url, {
      method: "POST",
      headers: {"Content-Type": "application/json", ...headers},
      body,
      signal: AbortSignal.timeout(timeoutMs),
    });
    // The time limit also covers reading the body.
    responseText = await response.text();
  } catch (error) {
    const isTimeout = error instanceof Error && error.name === "TimeoutError";
    return failed(isTimeout ? "timeout" : "network");
  }

  let value: unknown;
  try {
    value = JSON.parse(responseText);
  } catch {
    value = undefined;
  }
  if (!response.ok) return failed(readErrorCode(value), response.status);
  if (value === undefined) return failed("invalid_body", response.status);

  const latencyMs = elapsed();
  const parsed = read(value);
  // A failed response can carry an error message, which is never kept.
  const hasError = parsed.stopKind === "service_error" ||
    Object.keys(asRecord(asRecord(value).error)).length > 0;
  return {...parsed, latencyMs, rawResponse: hasError ? undefined : value};
}

function readClaude(body: unknown): ParsedBody {
  const record = asRecord(body);
  const text = asArray(record.content).map(asRecord)
    .filter((block) => block.type === "text" && typeof block.text === "string")
    .map((block) => block.text).join("");
  const stopKinds: Record<string, ModelResponse["stopKind"]> = {
    end_turn: "completed",
    refusal: "refusal",
    max_tokens: "truncated",
  };
  const reason = String(record.stop_reason);
  const usage = asRecord(record.usage);
  return {
    stopKind: Object.hasOwn(stopKinds, reason) ? stopKinds[reason] : "other",
    outputText: text === "" ? undefined : text,
    usage: readUsage({
      inputTokens: usage.input_tokens,
      cacheReadTokens: usage.cache_read_input_tokens ?? 0,
      cacheWriteTokens: usage.cache_creation_input_tokens ?? 0,
      outputTokens: usage.output_tokens,
      reasoningTokens:
        asRecord(usage.output_tokens_details).thinking_tokens ?? 0,
    }),
  };
}

function readOpenAI(body: unknown): ParsedBody {
  const record = asRecord(body);
  const parts = asArray(record.output).map(asRecord)
    .filter((item) => item.type === "message")
    .flatMap((item) => asArray(item.content)).map(asRecord);
  const join = (type: string, field: string) => parts
    .filter((part) => part.type === type && typeof part[field] === "string")
    .map((part) => part[field]).join("");
  const refused = parts.some((part) => part.type === "refusal");
  const text = refused ?
    join("output_text", "text") + join("refusal", "refusal") :
    join("output_text", "text");

  const usage = asRecord(record.usage);
  const inputDetails = asRecord(usage.input_tokens_details);
  const cached = inputDetails.cached_tokens ?? 0;
  const parsed: ParsedBody = {
    stopKind: "other",
    outputText: text === "" ? undefined : text,
    usage: readUsage({
      // input_tokens includes cached tokens. The docs do not say whether it
      // also includes cache writes, so writes are counted twice to be safe.
      inputTokens: typeof usage.input_tokens === "number" &&
        typeof cached === "number" ? usage.input_tokens - cached : undefined,
      cacheReadTokens: cached,
      cacheWriteTokens: inputDetails.cache_write_tokens ?? 0,
      outputTokens: usage.output_tokens,
      reasoningTokens:
        asRecord(usage.output_tokens_details).reasoning_tokens ?? 0,
    }),
  };

  if (record.status === "failed") {
    return {
      ...parsed,
      stopKind: "service_error",
      errorCode: readErrorCode(body),
    };
  }
  if (refused) return {...parsed, stopKind: "refusal"};
  if (record.status === "completed") return {...parsed, stopKind: "completed"};
  const reason = asRecord(record.incomplete_details).reason;
  return record.status === "incomplete" && reason === "max_output_tokens" ?
    {...parsed, stopKind: "truncated"} : parsed;
}

function readUsage(
  values: Record<keyof TokenUsage, unknown>,
): TokenUsage | undefined {
  return Object.values(values).every((value) =>
    Number.isSafeInteger(value) && (value as number) >= 0) ?
    values as TokenUsage : undefined;
}

// {error: {code, type, message}}: the message is never kept.
function readErrorCode(body: unknown): string {
  const error = asRecord(asRecord(body).error);
  const code = error.code ?? error.type;
  return typeof code === "string" && /^[a-z][a-z_]{0,59}$/u.test(code) ?
    code : "unknown";
}

function asRecord(value: unknown): Record<string, unknown> {
  return typeof value === "object" && value !== null ?
    value as Record<string, unknown> : {};
}

function asArray(value: unknown): unknown[] {
  return Array.isArray(value) ? value : [];
}
