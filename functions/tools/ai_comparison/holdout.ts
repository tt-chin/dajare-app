// The holdout only shows how a finished prompt does on sentences it was never
// adjusted to, so they must not be sent again after the prompt or a setting
// was changed. The ledger keeps every use.

import {HoldoutUse} from "./budget";
import {sha256} from "./preflight";
import {
  comparisonPromptVersion,
  comparisonSchema,
  comparisonSystemPrompt,
} from "./providers";

export function hashPrompt(
  version = comparisonPromptVersion,
  systemPrompt = comparisonSystemPrompt,
  schema: unknown = comparisonSchema,
): string {
  return sha256(JSON.stringify([version, systemPrompt, schema]));
}

// Sentences that need a replacement before these settings can be tested.
// Stage 2 sends the sentences of stage 1 to other models, which the plan
// allows as long as the prompt is still the same. The runner also checks that
// stage 1 finished them.
export function findUsedInputs(
  uses: readonly HoldoutUse[],
  current: Omit<HoldoutUse, "input">,
): Set<string> {
  const isAllowed = (use: HoldoutUse) =>
    use.settingsSha256 === current.settingsSha256 ||
    (current.stage === 2 && use.stage === 1 &&
      use.promptSha256 === current.promptSha256);
  return new Set(
    uses.filter((use) => !isAllowed(use)).map(({input}) => input));
}
