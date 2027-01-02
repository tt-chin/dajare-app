// Usage, from functions/ after building:
//   node ai-comparison-build/tools/ai_comparison/main.js plan
//   node ai-comparison-build/tools/ai_comparison/main.js run --set main \
//     --cases 01 --repeat 1 --confirm

import {readFileSync} from "node:fs";
import {join} from "node:path";
import {parseArgs} from "node:util";

import {maxTotalCost, maxTotalRequests} from "./budget";
import {createReport, formatReport, saveReport} from "./report";
import {exportReview, exportSecondReview} from "./review";
import {
  RunContext,
  RunError,
  RunOptions,
  fullRepeat,
  planComparison,
  readRound,
  runComparison,
} from "./runner";

export interface CommandDependencies {
  context: RunContext;
  env: Record<string, string | undefined>;
  print: (line: string) => void;
  request?: typeof fetch;
}

const usage = `用法（都可以加上 --stage 1|2 與 --reasoning none|low）：
  plan [--set main|holdout] [--cases 01,02] [--repeat 1～5]
  run --set main|holdout [--cases 01,02] [--repeat 1～5] [--confirm]
  review --set main|holdout [--second]
  report --set main|holdout`;
const statusTexts = {pass: "通過", fail: "未通過", incomplete: "未完成"};

// Returns the exit code.
export async function runCommand(
  args: string[],
  {context, env, print, request}: CommandDependencies,
): Promise<number> {
  const {command, confirm, second, options} = readArguments(args);
  if (command === "review") {
    const round = readRound(options, context);
    const path = second ? exportSecondReview(round) : exportReview(round);
    print(path === undefined ? "沒有需要複核的評語。" : `已匯出：${path}`);
    return 0;
  }
  if (command === "report") {
    const round = readRound(options, context);
    const reports = createReport(round);
    for (const {model, status} of reports) {
      print(`${model}：${statusTexts[status]}`);
    }
    print(`報告：${saveReport(round, formatReport(round, reports))}`);
    return 0;
  }

  const plan = planComparison(options, context);

  print(`輪次：${plan.roundId}${plan.isTrial ? "（試跑，不計入正式結果）" : ""}`);
  for (const {model, reasoning} of Object.values(plan.settings)) {
    print(`模型：${model}，推理：${reasoning}`);
  }
  print(`請求：${plan.remaining.length} 次（全部 ${plan.calls.length} 次，不含重試）`);
  print(`這次的最高可能費用：${dollars(plan.maxRemainingCost)}（不含重試）`);
  print(`已使用：${dollars(plan.usedCost)}／${dollars(maxTotalCost)}，` +
    `${plan.usedRequests}／${maxTotalRequests} 次`);

  if (command === "plan") return 0;
  if (!confirm) {
    print("還沒有呼叫 API。確認後加上 --confirm 再執行。");
    return 0;
  }

  const result = await runComparison(options, context, {
    apiKeys: {
      claude: env.ANTHROPIC_API_KEY ?? "",
      openai: env.OPENAI_API_KEY ?? "",
    },
    request,
    onProgress: (done, total) => {
      if (done % 20 === 0 || done === total) print(`進度：${done}／${total}`);
    },
  });
  print(`完成 ${result.completed} 次。累計 ${dollars(result.usedCost)}，` +
    `${result.usedRequests} 次請求。`);
  if (result.stopReason === undefined) return 0;
  print(`已停止：${result.stopReason}`);
  print(`未完成 ${result.remaining.length} 次：${result.remaining.join("、")}`);
  return 1;
}

function readArguments(args: string[]) {
  let parsed;
  try {
    parsed = parseArgs({
      args,
      allowPositionals: true,
      options: {
        set: {type: "string"},
        stage: {type: "string", default: "1"},
        reasoning: {type: "string"},
        cases: {type: "string"},
        repeat: {type: "string"},
        confirm: {type: "boolean", default: false},
        second: {type: "boolean", default: false},
      },
    });
  } catch {
    throw new RunError(usage);
  }
  const {values, positionals} = parsed;
  const [command] = positionals;
  const set = values.set ?? (command === "plan" ? "main" : undefined);
  const reasoning = values.reasoning ?? (values.stage === "2" ? "low" : "none");
  const isCall = command === "plan" || command === "run";
  const repeat = values.repeat ?? String(fullRepeat);
  if (
    positionals.length !== 1 ||
    (!isCall && command !== "review" && command !== "report") ||
    (!isCall && (values.cases !== undefined || values.repeat !== undefined ||
      values.confirm)) ||
    (values.second && command !== "review") ||
    (set !== "main" && set !== "holdout") ||
    (values.stage !== "1" && values.stage !== "2") ||
    (reasoning !== "none" && reasoning !== "low") ||
    !/^\d+$/u.test(repeat)
  ) {
    throw new RunError(usage);
  }
  const options: RunOptions = {
    set,
    stage: values.stage === "1" ? 1 : 2,
    reasoning,
    caseIds: values.cases?.split(",").map((id) => id.trim()),
    repeat: Number(repeat),
  };
  return {command, confirm: values.confirm, second: values.second, options};
}

function dollars(value: number): string {
  return `${value.toFixed(4)} 美元`;
}

if (require.main === module) {
  // Compiled to functions/ai-comparison-build/tools/ai_comparison/.
  const functionsDir = join(__dirname, "../../..");
  runCommand(process.argv.slice(2), {
    context: {
      casesMarkdown: readFileSync(
        join(functionsDir, "../docs/AI_COMPARISON_CASES.md"), "utf8"),
      resultsDir: join(functionsDir, "ai-comparison-results"),
    },
    env: process.env,
    print: (line) => console.log(line),
  }).then((code) => {
    process.exitCode = code;
  }, (error: unknown) => {
    console.error(error instanceof Error ? error.message : "執行失敗");
    process.exitCode = 1;
  });
}
