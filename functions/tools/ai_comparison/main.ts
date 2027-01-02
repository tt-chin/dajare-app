// Usage, from functions/ after building:
//   node ai-comparison-build/tools/ai_comparison/main.js plan
//   node ai-comparison-build/tools/ai_comparison/main.js run --set main \
//     --cases 01 --repeat 1 --confirm

import {readFileSync} from "node:fs";
import {join} from "node:path";
import {parseArgs} from "node:util";

import {maxTotalCost, maxTotalRequests} from "./budget";
import {
  RunContext,
  RunError,
  RunOptions,
  fullRepeat,
  planComparison,
  runComparison,
} from "./runner";

export interface CommandDependencies {
  context: RunContext;
  env: Record<string, string | undefined>;
  print: (line: string) => void;
  request?: typeof fetch;
}

const usage = "用法：plan 或 run --set main|holdout [--stage 1|2] " +
  "[--reasoning none|low] [--cases 01,02] [--repeat 1～5] [--confirm]";

// Returns the exit code.
export async function runCommand(
  args: string[],
  {context, env, print, request}: CommandDependencies,
): Promise<number> {
  const {command, confirm, options} = readArguments(args);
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
        repeat: {type: "string", default: String(fullRepeat)},
        confirm: {type: "boolean", default: false},
      },
    });
  } catch {
    throw new RunError(usage);
  }
  const {values, positionals} = parsed;
  const [command] = positionals;
  const set = values.set ?? (command === "plan" ? "main" : undefined);
  const reasoning = values.reasoning ?? (values.stage === "2" ? "low" : "none");
  if (
    positionals.length !== 1 ||
    (command !== "plan" && command !== "run") ||
    (set !== "main" && set !== "holdout") ||
    (values.stage !== "1" && values.stage !== "2") ||
    (reasoning !== "none" && reasoning !== "low") ||
    !/^\d+$/u.test(values.repeat)
  ) {
    throw new RunError(usage);
  }
  const options: RunOptions = {
    set,
    stage: values.stage === "1" ? 1 : 2,
    reasoning,
    caseIds: values.cases?.split(",").map((id) => id.trim()),
    repeat: Number(values.repeat),
  };
  return {command, confirm: values.confirm, options};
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
