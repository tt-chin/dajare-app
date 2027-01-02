// Test helper: answers like the two APIs without any network access.

import {prices} from "./budget";
import {Approvals, modelSha256, sha256} from "./preflight";
import {Stage, providers, settingsFor} from "./providers";

const day = "2027-01-02";

// As if an adult had accepted every sentence.
export function acceptCases(markdown: string): string {
  return markdown.replaceAll("待成人確認", "已確認");
}

// As if everything had been confirmed for these sentences.
export function approve(casesMarkdown: string): Approvals {
  const done = {eligibility: day, account: day, terms: day};
  const models = ([1, 2] as Stage[]).flatMap((stage) =>
    providers.map((provider) => settingsFor(stage, "low")[provider]));
  return {
    uiMerged: day,
    cases: {confirmedOn: day, sha256: sha256(casesMarkdown)},
    providers: {claude: {...done}, openai: {...done}},
    models: Object.fromEntries(Object.keys(prices).map((name) => {
      const settings = models.find(({model}) => model === name);
      return [name, {
        confirmedOn: day, sha256: settings ? modelSha256(settings) : null,
      }];
    })),
    // The holdout is approved on its own, after the main test.
    holdout: {confirmedOn: null, sha256: null},
    acceptedOverReserved: [],
  };
}

export const fakeKeys = {claude: "fake-claude-key", openai: "fake-openai-key"};

export const goodAnswer = JSON.stringify({
  isDajare: true,
  score: 82,
  word1: "布団",
  word2: "吹っ飛んだ",
  comment: "音がそっくりで楽しいね！",
});

export function claudeBody(changes: Record<string, unknown> = {}) {
  return {
    model: "claude-haiku-5-5",
    content: [{type: "text", text: goodAnswer}],
    stop_reason: "end_turn",
    usage: {
      input_tokens: 1000,
      cache_creation_input_tokens: 0,
      cache_read_input_tokens: 0,
      output_tokens: 100,
      output_tokens_details: {thinking_tokens: 0},
    },
    ...changes,
  };
}

export function openAIBody(changes: Record<string, unknown> = {}) {
  return {
    model: "gpt-6-luna",
    status: "completed",
    output: [
      {type: "reasoning"},
      {type: "message", content: [{type: "output_text", text: goodAnswer}]},
    ],
    usage: {
      input_tokens: 1000,
      input_tokens_details: {cached_tokens: 0, cache_write_tokens: 0},
      output_tokens: 100,
      output_tokens_details: {reasoning_tokens: 0},
    },
    ...changes,
  };
}

export interface FakeCall {
  provider: "claude" | "openai";
  headers: Record<string, string>;
  body: Record<string, unknown>;
  text: string;
}

// answer returns undefined for a normal successful response.
export function fakeApi(
  answer: (call: FakeCall, index: number) =>
    Response | Error | undefined = () => undefined,
) {
  const calls: FakeCall[] = [];
  const request = (async (url: string, init: RequestInit) => {
    const provider = url === "https://api.anthropic.com/v1/messages" ?
      "claude" : "openai";
    if (provider === "openai" && url !== "https://api.openai.com/v1/responses") {
      throw new Error(`unexpected address: ${url}`);
    }
    const body = JSON.parse(init.body as string);
    const messages = body.messages ?? body.input;
    const call: FakeCall = {
      provider,
      headers: init.headers as Record<string, string>,
      body,
      text: JSON.parse(messages.at(-1).content).contentToJudge,
    };
    calls.push(call);
    const result = answer(call, calls.length - 1);
    if (result instanceof Error) throw result;
    return result ??
      Response.json(provider === "claude" ? claudeBody() : openAIBody());
  }) as typeof fetch;
  return {calls, request};
}
