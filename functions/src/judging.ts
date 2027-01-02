import {containsUnsafeContent, SafetyNotice} from "./safety";

export type DajareLevel = "cold" | "good" | "laugh" | "genius" | "legend";

export interface JudgeResult {
  isDajare: boolean;
  score: number;
  word1: string;
  word2: string;
  comment: string;
  level: DajareLevel;
  // Set only when the app must show a message instead of a score.
  notice?: SafetyNotice;
}

export const unsafeRedirect =
  "ほかのことばでダジャレを作ってみよう！どうぶつや食べもののお題がおすすめだよ。";

// Draft wording. A Japanese-speaking adult must approve it before release.
const noticeComments: Record<SafetyNotice, string> = {
  care: "つらい気もちがあるのかな。ひとりでがまんしなくていいよ。" +
    "おうちの人や先生など、しんじられるおとなに話してみてね。" +
    "いまあぶないと感じたら、すぐ近くのおとなをよんでね。\n" +
    "24時間子供SOSダイヤル 0120-0-78310",
  privacy: "名前や住所、電話番号は、ひみつにしておこうね。" +
    "ほかのことばでダジャレを作ってみよう！",
  redirect: unsafeRedirect,
};

const maxWordLength = 40;
const maxCommentLength = 120;
const forbiddenPresentation = /<[^>]*>|```|\[[^\]]*\]\([^)]*\)|https?:\/\//iu;

export class InvalidGeminiResponseError extends Error {
  constructor() {
    super("Gemini returned an invalid judge response");
    this.name = "InvalidGeminiResponseError";
  }
}

export function levelFromScore(score: number): DajareLevel {
  if (!Number.isInteger(score) || score < 0 || score > 100) {
    throw new RangeError("score must be an integer from 0 to 100");
  }
  if (score === 100) return "legend";
  if (score >= 90) return "genius";
  if (score >= 70) return "laugh";
  if (score >= 40) return "good";
  return "cold";
}

export function createNoticeResult(notice: SafetyNotice): JudgeResult {
  return {
    isDajare: false,
    score: 0,
    word1: "",
    word2: "",
    comment: noticeComments[notice],
    level: "cold",
    notice,
  };
}

export function createUnsafeFallback(): JudgeResult {
  return createNoticeResult("redirect");
}

export function parseGeminiJudgeResponse(
  responseText: string | undefined,
): JudgeResult {
  if (responseText === undefined) {
    throw new InvalidGeminiResponseError();
  }

  let value: unknown;
  try {
    value = JSON.parse(responseText);
  } catch {
    throw new InvalidGeminiResponseError();
  }

  if (typeof value !== "object" || value === null || Array.isArray(value)) {
    throw new InvalidGeminiResponseError();
  }

  const record = value as Record<string, unknown>;
  const expectedKeys = ["comment", "isDajare", "score", "word1", "word2"];
  if (Object.keys(record).sort().join(",") !== expectedKeys.join(",")) {
    throw new InvalidGeminiResponseError();
  }

  const {isDajare, score, word1, word2, comment} = record;
  if (
    typeof isDajare !== "boolean" ||
    typeof score !== "number" ||
    !Number.isInteger(score) ||
    score < 0 ||
    score > 100 ||
    typeof word1 !== "string" ||
    word1.length > maxWordLength ||
    typeof word2 !== "string" ||
    word2.length > maxWordLength ||
    typeof comment !== "string" ||
    comment.trim().length === 0 ||
    comment.length > maxCommentLength ||
    (isDajare && (word1.trim().length === 0 || word2.trim().length === 0))
  ) {
    throw new InvalidGeminiResponseError();
  }

  if (
    [word1, word2, comment].some(containsUnsafeContent) ||
    forbiddenPresentation.test(`${word1}\n${word2}\n${comment}`)
  ) {
    return createUnsafeFallback();
  }

  return {
    isDajare,
    score,
    word1: word1.trim(),
    word2: word2.trim(),
    comment: comment.trim(),
    level: levelFromScore(score),
  };
}
