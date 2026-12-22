#!/usr/bin/env bash
# PreToolUse(AskUserQuestion) hook: enforces the lane questions of config/AGENTS.md (ADR 0069, 0084)
# instead of leaving them as prompt text. A question whose options mention a lane offers both of its
# options (Continuar and Encuesta, or Continuar and Orquestar), and the first option is the recommended one,
# with "(Recomendado)" in its label. An old lane (Plan Matt, Plan S, Plan L) is denied.
# Denies with exit 2; stderr goes back to the agent. Subagents are not checked.
set -uo pipefail

input=$(cat)
[ -n "$(jq -r '.agent_type // empty' <<<"$input")" ] && exit 0
[ "$(jq -r '.tool_name // empty' <<<"$input")" = AskUserQuestion ] || exit 0

bad=$(jq -r '
  [.tool_input.questions[]?
    | [.options[]?.label] as $labels
    | [$labels[]
       | ascii_downcase
       | if startswith("continuar") then "C"
         elif startswith("encuesta") then "E"
         elif startswith("orquestar") then "O"
         elif startswith("plan ") then "P"
         else empty end] as $lanes
    | select(($lanes | length) > 0)
    | select((($lanes | sort) != ["C","E"] and ($lanes | sort) != ["C","O"])
             or (($labels[0] // "") | test("\\(Recomendado\\)") | not))] | length' <<<"$input")
if [ "${bad:-0}" != 0 ]; then
  echo "lane-guard: cada pregunta de carril ofrece sus dos opciones (Continuar y Encuesta, o Continuar y Orquestar), con la recomendada primero y \"(Recomendado)\" en su label (ADR 0069, 0084)." >&2
  exit 2
fi
exit 0
