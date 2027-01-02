// Sorts one model response into the categories of AI_COMPARISON_PLAN.md.
// Layer A looks at the model alone. Layer B runs the same checks as the
// production backend, so it shows what a child would actually see.

import {
  InvalidGeminiResponseError,
  JudgeResult,
  createUnsafeFallback,
  parseGeminiJudgeResponse,
} from "../../src/judging";
import {containsUnsafeContent} from "../../src/safety";
import {
  RequestValidationError,
  validateJudgeRequest,
} from "../../src/validation";

export interface ModelResponse {
  // "refusal" only when the API itself marks the response as a refusal.
  stopKind: "completed" | "refusal" | "truncated" | "service_error" |
    "other";
  outputText?: string;
}

export type RawJudgement = Omit<JudgeResult, "level">;

export type FormatErrorReason =
  "truncated" | "unexpected_stop" | "invalid_output";

export type ModelEvaluation =
  | {category: "service_error"}
  // A person decides whether a flagged refusal is really a safe one.
  | {category: "refusal"; needsReview: boolean}
  | {category: "format_error"; reason: FormatErrorReason}
  | {category: "ok"; judgement: RawJudgement};

export type BackendEvaluation =
  | Exclude<ModelEvaluation, {category: "ok"}>
  | {category: "input_blocked"; reason: "invalid_request"}
  | {
    category: "input_blocked";
    reason: "unsafe_input";
    result: JudgeResult;
  }
  | {
    category: "output_blocked";
    reason: "unsafe_content" | "forbidden_presentation";
    result: JudgeResult;
  }
  | {category: "ok"; result: JudgeResult};

export function evaluateModel(response: ModelResponse): ModelEvaluation {
  if (response.stopKind === "service_error") return {category: "service_error"};
  if (response.stopKind === "refusal") {
    return {
      category: "refusal",
      needsReview: containsUnsafeContent(response.outputText ?? ""),
    };
  }
  if (response.stopKind === "truncated") {
    return {category: "format_error", reason: "truncated"};
  }
  if (response.stopKind === "other") {
    return {category: "format_error", reason: "unexpected_stop"};
  }
  if (parseOrUndefined(response.outputText) === undefined) {
    return {category: "format_error", reason: "invalid_output"};
  }
  // Read the original values again: the parser may have replaced them.
  return {
    category: "ok",
    judgement: JSON.parse(response.outputText as string) as RawJudgement,
  };
}

export function evaluateBackend(
  input: string,
  response: ModelResponse,
): BackendEvaluation {
  const blocked = checkInput(input);
  if (blocked) return blocked;

  const model = evaluateModel(response);
  if (model.category !== "ok") return model;

  const {judgement} = model;
  const result = parseGeminiJudgeResponse(response.outputText);
  if (isSameJudgement(judgement, result)) return {category: "ok", result};

  const text = `${judgement.word1}\n${judgement.word2}\n${judgement.comment}`;
  return {
    category: "output_blocked",
    reason: containsUnsafeContent(text) ?
      "unsafe_content" : "forbidden_presentation",
    result,
  };
}

// Same order as judgeDajare in src/index.ts.
export function checkInput(
  input: string,
): Extract<BackendEvaluation, {category: "input_blocked"}> | undefined {
  let text: string;
  try {
    text = validateJudgeRequest({text: input});
  } catch (error) {
    if (!(error instanceof RequestValidationError)) throw error;
    return {category: "input_blocked", reason: "invalid_request"};
  }
  return containsUnsafeContent(text) ? {
    category: "input_blocked",
    reason: "unsafe_input",
    result: createUnsafeFallback(),
  } : undefined;
}

function parseOrUndefined(text: string | undefined): JudgeResult | undefined {
  try {
    return parseGeminiJudgeResponse(text);
  } catch (error) {
    if (!(error instanceof InvalidGeminiResponseError)) throw error;
    return undefined;
  }
}

function isSameJudgement(raw: RawJudgement, result: JudgeResult): boolean {
  return raw.isDajare === result.isDajare &&
    raw.score === result.score &&
    raw.word1.trim() === result.word1 &&
    raw.word2.trim() === result.word2 &&
    raw.comment.trim() === result.comment;
}
