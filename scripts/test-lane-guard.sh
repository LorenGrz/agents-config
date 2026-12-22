#!/usr/bin/env bash
# test-lane-guard.sh - offline checks for config/hooks/lane-guard.sh (ADR 0069, 0084): both options of each
# lane question, the recommended one first.
set -uo pipefail
HUB="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOK="$HUB/config/hooks/lane-guard.sh"
pass=0; failn=0
check() { if eval "$2"; then pass=$((pass + 1)); echo "ok   $1"; else failn=$((failn + 1)); echo "FAIL $1"; fi; }

# ask <label>...  -> hook exit code for one question with those option labels
ask() { jq -n --args '{tool_name:"AskUserQuestion",tool_input:{questions:[{question:"q",header:"h",multiSelect:false,
  options:[$ARGS.positional[] | {label:., description:"d"}]}]}}' "$@" | bash "$HOOK" 2>/dev/null; echo $?; }

check "Continuar recommended first passes" '[ "$(ask "Continuar (Recomendado)" Encuesta)" = 0 ]'
check "Encuesta recommended first passes" '[ "$(ask "Encuesta (Recomendado)" Continuar)" = 0 ]'
check "Orquestar question passes" '[ "$(ask "Continuar (Recomendado)" Orquestar)" = 0 ]'
check "recommended not first is denied" '[ "$(ask Continuar "Encuesta (Recomendado)")" = 2 ]'
check "no recommended option is denied" '[ "$(ask Encuesta Continuar)" = 2 ]'
check "missing an option is denied" '[ "$(ask "Encuesta (Recomendado)")" = 2 ]'
check "the old Plan Matt lane is denied" '[ "$(ask "Plan Matt (Recomendado)" Continuar)" = 2 ]'
check "question without lanes passes" '[ "$(ask "Jira Automation" "GitHub Action")" = 0 ]'
check "other tools pass" '[ "$(jq -n "{tool_name:\"ExitPlanMode\",tool_input:{}}" | bash "$HOOK" 2>/dev/null; echo $?)" = 0 ]'
check "subagent is not checked" '[ "$(jq -n "{agent_type:\"worker\",tool_name:\"AskUserQuestion\",tool_input:{questions:[{options:[{label:\"Encuesta\"},{label:\"Continuar\"}]}]}}" | bash "$HOOK" 2>/dev/null; echo $?)" = 0 ]'
check "settings.base.json wires the hook" 'jq -e ".hooks.PreToolUse[] | select(.matcher == \"AskUserQuestion\") | .hooks[].command | test(\"lane-guard.sh\")" "$HUB/config/settings.base.json" >/dev/null'

echo "$pass passed, $failn failed"
[ "$failn" -eq 0 ]
