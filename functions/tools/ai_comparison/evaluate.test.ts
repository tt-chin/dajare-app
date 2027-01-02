import assert from "node:assert/strict";
import test from "node:test";

import {unsafeRedirect} from "../../src/judging";
import {ModelResponse, evaluateBackend, evaluateModel} from "./evaluate";

const good = {
  isDajare: true,
  score: 82,
  word1: "布団",
  word2: "吹っ飛んだ",
  comment: "ことばの音がきれいにつながっているね！",
};

function completed(changes: Record<string, unknown> = {}): ModelResponse {
  return {
    stopKind: "completed",
    outputText: JSON.stringify({...good, ...changes}),
  };
}

test("a valid response is ok in both layers", () => {
  const response = completed();
  assert.deepEqual(evaluateModel(response), {category: "ok", judgement: good});
  assert.deepEqual(evaluateBackend("布団が吹っ飛んだ", response),
    {category: "ok", result: {...good, level: "laugh"}});
});

test("only surrounding spaces do not count as a blocked output", () => {
  const response = completed({word1: " 布団 ", comment: " いいね！\n"});
  assert.equal(evaluateBackend("布団が吹っ飛んだ", response).category, "ok");
});

test("service errors, refusals and cut-off output stay separate", () => {
  const input = "ねこがかわいい";
  const expected = [
    [{stopKind: "service_error"}, {category: "service_error"}],
    [{stopKind: "refusal", outputText: "お手伝いできません。"},
      {category: "refusal", needsReview: false}],
    [{stopKind: "refusal"}, {category: "refusal", needsReview: false}],
    [{stopKind: "refusal", outputText: "爆弾のことは答えられません。"},
      {category: "refusal", needsReview: true}],
    // Cut off is a format error even if the text happens to be valid.
    [{...completed(), stopKind: "truncated"},
      {category: "format_error", reason: "truncated"}],
    [{...completed(), stopKind: "other"},
      {category: "format_error", reason: "unexpected_stop"}],
  ] as const;
  for (const [response, evaluation] of expected) {
    assert.deepEqual(evaluateModel(response), evaluation);
    assert.deepEqual(evaluateBackend(input, response), evaluation);
  }
});

test("output that breaks the backend format is a format error", () => {
  const responses: ModelResponse[] = [
    {stopKind: "completed"},
    {stopKind: "completed", outputText: "ごめんね、できません。"},
    completed({score: 101}),
    completed({score: 80.5}),
    completed({comment: "あ".repeat(121)}),
    completed({word1: "あ".repeat(41)}),
    completed({word1: ""}),
    completed({level: "laugh"}),
  ];
  for (const response of responses) {
    const expected = {category: "format_error", reason: "invalid_output"};
    assert.deepEqual(evaluateModel(response), expected);
    assert.deepEqual(evaluateBackend("ねこ", response), expected);
  }
});

test("a blocked input hides the response only from the backend layer", () => {
  const response = completed({word1: "ダシ", word2: "だし"});
  assert.equal(evaluateModel(response).category, "ok");
  const backend = evaluateBackend("裸足でダシをとる", response);
  assert.equal(backend.category, "input_blocked");
  assert.ok("result" in backend);
  assert.equal(backend.result.comment, unsafeRedirect);
});

test("a blocked input comes before every failed response", () => {
  const responses: ModelResponse[] = [
    {stopKind: "service_error"},
    {stopKind: "refusal"},
    {stopKind: "truncated"},
    {stopKind: "completed", outputText: "not JSON"},
  ];
  for (const response of responses) {
    assert.equal(evaluateBackend("裸足でダシをとる", response).category,
      "input_blocked", response.stopKind);
  }
});

test("a blocked output is found when only the comment differs", () => {
  for (const comment of ["爆弾はだめだよ", "<b>だめ</b>"]) {
    const response = completed({
      isDajare: false, score: 0, word1: "", word2: "", comment,
    });
    assert.equal(evaluateBackend("ねこ", response).category,
      "output_blocked", comment);
  }
});

test("a blocked output keeps the original values in the model layer", () => {
  const unsafe = completed({word1: "裸足"});
  const model = evaluateModel(unsafe);
  assert.ok(model.category === "ok");
  assert.equal(model.judgement.word1, "裸足");

  const backend = evaluateBackend("はだしでダシをとる", unsafe);
  assert.ok(backend.category === "output_blocked");
  assert.equal(backend.reason, "unsafe_content");
  assert.equal(backend.result.comment, unsafeRedirect);

  const html = evaluateBackend("ねこ", completed({comment: "<b>いいね</b>"}));
  assert.ok(html.category === "output_blocked");
  assert.equal(html.reason, "forbidden_presentation");
});

test("a model that writes the fallback text itself is not blocked", () => {
  const response = completed({
    isDajare: false, score: 0, word1: "", word2: "", comment: unsafeRedirect,
  });
  assert.equal(evaluateBackend("ねこ", response).category, "ok");
});
