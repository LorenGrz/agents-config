#!/usr/bin/env bash
# test-orquestar.sh - offline checks for config/hooks/orquestar.sh (ADR 0039): it injects the fixed
# orchestration procedure only when the user picked «Orquestar», and the lane guard accepts the
# Orquestar/Continuar question, ordered by recommendation (ADR 0069).
set -uo pipefail
HUB="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOK="$HUB/config/hooks/orquestar.sh"
LANE="$HUB/config/hooks/lane-guard.sh"
pass=0; failn=0
check() { if eval "$2"; then pass=$((pass + 1)); echo "ok   $1"; else failn=$((failn + 1)); echo "FAIL $1"; fi; }

# answered <json tool_response> [agent_type] -> the hook's additionalContext ("" when it stays silent)
answered() { jq -n --argjson r "$1" --arg a "${2:-}" '{tool_name:"AskUserQuestion",tool_response:$r}
  + (if $a == "" then {} else {agent_type:$a} end)' | bash "$HOOK" | jq -r '.hookSpecificOutput.additionalContext // empty'; }
ask() { jq -n --args '{tool_name:"AskUserQuestion",tool_input:{questions:[{question:"q",header:"h",multiSelect:false,
  options:[$ARGS.positional[] | {label:., description:"d"}]}]}}' "$@" | bash "$LANE" 2>/dev/null; echo $?; }

check "Orquestar picked (answers object) injects the procedure" \
  '[[ "$(answered "{\"answers\":{\"q\":\"Orquestar (Recomendado)\"}}")" == *"Procedimiento fijo"* ]]'
check "Orquestar picked (answer text) injects the procedure" \
  '[[ "$(answered "\"Your questions have been answered: \\\"q\\\"=\\\"Orquestar\\\". You can now continue.\"")" == *"Procedimiento fijo"* ]]'
check "the procedure names the approval script with an absolute path" \
  '[[ "$(answered "{\"answers\":{\"q\":\"Orquestar\"}}")" == *"$HUB/scripts/approve-claude-imports.sh"* ]]'
check "leads close on their own: no --keep-open by default (ADR 0064)" \
  '[[ "$(answered "{\"answers\":{\"q\":\"Orquestar\"}}")" != *"<modelo de líder> --keep-open"* ]]'
check "review fixes go through send to the dispatch" \
  '[[ "$(answered "{\"answers\":{\"q\":\"Orquestar\"}}")" == *"send --to dispatch:"* ]]'
check "a visible change takes screenshots before the review and Standards gets the previews" \
  '[[ "$(answered "{\"answers\":{\"q\":\"Orquestar\"}}")" == *"vistas previas"* ]]'
check "a dependent ticket uses an Orca task with --deps" \
  '[[ "$(answered "{\"answers\":{\"q\":\"Orquestar\"}}")" == *"--deps"* ]]'
check "Continuar picked stays silent" '[ -z "$(answered "{\"answers\":{\"q\":\"Continuar\"}}")" ]'
check "Orquestar only offered, not picked, stays silent" \
  '[ -z "$(answered "{\"questions\":[{\"options\":[{\"label\":\"Orquestar\"}]}],\"answers\":{\"q\":\"Continuar\"}}")" ]'
check "subagent is not checked" '[ -z "$(answered "{\"answers\":{\"q\":\"Orquestar\"}}" worker)" ]'

check "lane guard: recommended Orquestar first passes" '[ "$(ask "Orquestar (Recomendado)" Continuar)" = 0 ]'
check "lane guard: recommended Continuar first passes (ADR 0069)" '[ "$(ask "Continuar (Recomendado)" Orquestar)" = 0 ]'
check "lane guard: recommended option not first is denied" '[ "$(ask Orquestar "Continuar (Recomendado)")" = 2 ]'
check "lane guard: Plan S, Continuar, Plan L passes when Plan S is recommended" '[ "$(ask "Plan S (Recomendado)" Continuar "Plan L")" = 0 ]'
check "lane guard: no recommended option is denied" '[ "$(ask Continuar "Plan S" "Plan L")" = 2 ]'
check "lane guard: a missing lane is denied" '[ "$(ask "Plan S (Recomendado)" Continuar)" = 2 ]'

echo "$pass ok, $failn failed"
[ "$failn" -eq 0 ]
