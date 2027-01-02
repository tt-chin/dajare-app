import assert from "node:assert/strict";
import test from "node:test";

import {judgeSystemPrompt} from "../../src/gemini";
import {
  claudeBody,
  fakeApi,
  goodAnswer,
  openAIBody,
} from "./fake_api";
import {
  callProvider,
  comparisonSchema,
  comparisonSystemPrompt,
  replaceAllOf,
  requestTimeoutMs,
  settingsFor,
} from "./providers";

const settings = settingsFor(1, "none");

function callWith(provider: "claude" | "openai", body: unknown, status = 200) {
  const api = fakeApi(() => Response.json(body, {status}));
  return callProvider("ねこ", settings[provider], "key", api.request);
}

test("v2 changes only the word rule and the length limits of v1", () => {
  const before = judgeSystemPrompt.split("\n");
  const after = comparisonSystemPrompt.split("\n");
  assert.deepEqual(before.filter((line) => !after.includes(line)), [
    "- ダジャレでない場合や語の組を特定できない場合、word1とword2は空文字にできます。",
    "Prompt ID: dajare-judge-v1",
  ]);
  assert.deepEqual(after.filter((line) => !before.includes(line)), [
    "- isDajareがtrueの場合は、word1とword2の両方に、実際にかかっている語を必ず入れてください。",
    "- かかっている語の組を特定できない場合は、isDajareをfalseにしてください。",
    "- word1とword2を空文字にできるのは、isDajareがfalseの場合だけです。",
    "- commentは120文字以内、word1とword2はそれぞれ40文字以内にしてください。",
    "Prompt ID: dajare-judge-v2",
  ]);
  // A later change of v1 must not go unnoticed.
  assert.throws(() => replaceAllOf("別の文", [["ない文", "x"]]));
  assert.ok(comparisonSystemPrompt.endsWith("Prompt ID: dajare-judge-v2"));
});

test("sends the documented Claude request", async () => {
  const api = fakeApi();
  await callProvider("ねこ", settings.claude, "key", api.request);
  const [{headers, body}] = api.calls;
  assert.equal(headers["x-api-key"], "key");
  assert.equal(headers["anthropic-version"], "2026-10-21");
  assert.deepEqual(body, {
    model: "claude-haiku-5-5",
    max_tokens: 1024,
    inference_geo: "global",
    system: comparisonSystemPrompt,
    messages: [{role: "user", content: "{\"contentToJudge\":\"ねこ\"}"}],
    thinking: {type: "disabled"},
    output_config: {format: {type: "json_schema", schema: comparisonSchema}},
  });
});

test("the region decides where a request goes", async () => {
  const api = fakeApi();
  await callProvider("ねこ", {...settings.claude, region: "us"}, "key",
    api.request);
  assert.equal(api.calls[0].body.inference_geo, "us");
  const addresses: string[] = [];
  await callProvider("ねこ",
    {...settings.openai, endpoint: "https://region.example/v1"}, "key",
    (async (url: string) => {
      addresses.push(url);
      return Response.json(openAIBody());
    }) as typeof fetch);
  assert.deepEqual(addresses, ["https://region.example/v1"]);
});

test("sends the documented OpenAI request", async () => {
  const api = fakeApi();
  await callProvider("ねこ", settings.openai, "key", api.request);
  const [{headers, body}] = api.calls;
  assert.equal(headers.Authorization, "Bearer key");
  assert.deepEqual(body, {
    model: "gpt-6-luna",
    max_output_tokens: 1024,
    store: false,
    input: [
      {role: "system", content: comparisonSystemPrompt},
      {role: "user", content: "{\"contentToJudge\":\"ねこ\"}"},
    ],
    reasoning: {effort: "none"},
    text: {format: {
      type: "json_schema",
      name: "dajare_judgement",
      schema: comparisonSchema,
      strict: true,
    }},
  });
});

test("stage 2 uses low reasoning and a larger output limit", async () => {
  const api = fakeApi();
  const stage2 = settingsFor(2, "low");
  await callProvider("ねこ", stage2.claude, "key", api.request);
  await callProvider("ねこ", stage2.openai, "key", api.request);
  const [claude, openai] = api.calls.map(({body}) => body);
  assert.equal(claude.model, "claude-sonnet-5-6");
  assert.equal(claude.max_tokens, 2048);
  assert.equal(claude.thinking, undefined);
  assert.equal((claude.output_config as {effort: string}).effort, "low");
  assert.equal(openai.model, "gpt-6.1-terra");
  assert.equal(openai.max_output_tokens, 2048);
  assert.deepEqual(openai.reasoning, {effort: "low"});
});

test("reads how each Claude response ended", async () => {
  for (const [reason, kind] of [
    ["end_turn", "completed"],
    ["refusal", "refusal"],
    ["max_tokens", "truncated"],
    ["schema_enforcement_failed", "other"],
    [undefined, "other"],
  ] as const) {
    const response = await callWith("claude", claudeBody({stop_reason: reason}));
    assert.equal(response.stopKind, kind);
    assert.equal(response.outputText, goodAnswer);
  }
});

test("reads how each OpenAI response ended", async () => {
  const refusal = [{type: "message",
    content: [{type: "refusal", refusal: "お手伝いできません。"}]}];
  for (const [changes, kind] of [
    [{}, "completed"],
    [{output: refusal}, "refusal"],
    [{status: "incomplete",
      incomplete_details: {reason: "max_output_tokens"}}, "truncated"],
    [{status: "incomplete",
      incomplete_details: {reason: "content_filter"}}, "other"],
    [{status: "failed", error: {code: "server_error"}}, "service_error"],
  ] as const) {
    const response = await callWith("openai", openAIBody(changes));
    assert.equal(response.stopKind, kind);
  }
  const refused = await callWith("openai", openAIBody({output: refusal}));
  assert.equal(refused.outputText, "お手伝いできません。");
});

test("reads token usage in the same form", async () => {
  const claude = await callWith("claude", claudeBody({usage: {
    input_tokens: 700, cache_read_input_tokens: 200,
    cache_creation_input_tokens: 100, output_tokens: 50,
    output_tokens_details: {thinking_tokens: 20},
  }}));
  const expected = {
    inputTokens: 700, cacheReadTokens: 200, cacheWriteTokens: 100,
    outputTokens: 50, reasoningTokens: 20,
  };
  assert.deepEqual(claude.usage, expected);

  const openai = await callWith("openai", openAIBody({usage: {
    input_tokens: 900,
    input_tokens_details: {cached_tokens: 200, cache_write_tokens: 100},
    output_tokens: 50, output_tokens_details: {reasoning_tokens: 20},
  }}));
  assert.deepEqual(openai.usage, expected);
});

test("unknown usage stays unknown instead of becoming zero", async () => {
  for (const usage of [undefined, {}, {input_tokens: 5},
    {input_tokens: null, output_tokens: 5},
    {input_tokens: -1, output_tokens: 5}]) {
    assert.equal(
      (await callWith("claude", claudeBody({usage}))).usage, undefined);
    assert.equal(
      (await callWith("openai", openAIBody({usage}))).usage, undefined);
  }
});

test("an API error keeps its code but not its message", async () => {
  const response = await callWith("openai", {error: {
    code: "invalid_api_key", message: "Incorrect API key: sk-secret",
  }}, 401);
  assert.deepEqual({...response, latencyMs: 0}, {
    stopKind: "service_error",
    latencyMs: 0,
    errorCode: "invalid_api_key",
    httpStatus: 401,
  });
  const strange = await callWith("claude",
    {error: {type: "sk-ant-secret 123"}}, 500);
  assert.equal(strange.errorCode, "unknown");
});

test("a failed response with status 200 keeps only the code", async () => {
  const response = await callWith("openai", openAIBody({
    status: "failed", error: {code: "server_error", message: "SECRET"},
  }));
  assert.equal(response.stopKind, "service_error");
  assert.equal(response.errorCode, "server_error");
  assert.ok(!JSON.stringify(response).includes("SECRET"));
});

test("connection failures, bad bodies and timeouts are service errors",
  async () => {
    const network = fakeApi(() => new TypeError("fetch failed"));
    const html = fakeApi(() => new Response("<html>"));
    const call = (request: typeof fetch, timeoutMs?: number) =>
      callProvider("ねこ", settings.claude, "key", request, timeoutMs);
    assert.equal((await call(network.request)).errorCode, "network");
    assert.equal((await call(html.request)).errorCode, "invalid_body");

    // The headers arrive, but the body never does.
    const slow = (async (_url: string, init: RequestInit) => ({
      ok: true,
      status: 200,
      text: () => new Promise((_resolve, reject) => {
        const keepAlive = setTimeout(() => reject(new Error("no abort")), 5000);
        init.signal?.addEventListener("abort", () => {
          clearTimeout(keepAlive);
          reject(init.signal?.reason);
        });
      }),
    })) as unknown as typeof fetch;
    assert.equal(requestTimeoutMs, 30_000);
    const timeout = await call(slow, 10);
    assert.equal(timeout.stopKind, "service_error");
    assert.equal(timeout.errorCode, "timeout");
  });
