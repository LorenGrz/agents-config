#!/usr/bin/env bash
# PreToolUse(AskUserQuestion|ExitPlanMode) hook: enforces the workflow-lane rules of config/CLAUDE.md
# (ADR 0022, ADR 0025, ADR 0081) instead of leaving them as prompt text.
#  - AskUserQuestion: a question offering the lanes must offer all of them (Continuar and Plan Matt, or,
#    for the follow-up question of ADR 0039, Orquestar and Continuar), ordered by recommendation: the first
#    option is the recommended one and carries "(Recomendado)" in its label (ADR 0069).
#  - ExitPlanMode: a Plan Matt is presented only after a grilling interview: the
#    `mattpocock-skills:grilling` skill must have been loaded since the session last entered plan mode.
#    Only checked when the last lane picked was Plan Matt (ADR 0081).
# Denies with exit 2; stderr goes back to the agent. Subagents are not checked.
set -uo pipefail

input=$(cat)
[ -n "$(jq -r '.agent_type // empty' <<<"$input")" ] && exit 0
tool=$(jq -r '.tool_name // empty' <<<"$input")

case "$tool" in
  AskUserQuestion)
    # For every question whose options mention a lane: all of them are offered (Continuar, Plan Matt
    # — or Orquestar, Continuar) and the first one is the recommended one (ADR 0039, 0069, 0081).
    bad=$(jq -r '
      [.tool_input.questions[]?
        | [.options[]?.label] as $labels
        | [$labels[]
           | ascii_downcase
           | if startswith("continuar") then "C"
             elif startswith("plan ") then "M"
             elif startswith("orquestar") then "O"
             else empty end] as $lanes
        | select(($lanes | length) > 0)
        | select((($lanes | sort) != ["C","M"] and ($lanes | sort) != ["C","O"])
                 or (($labels[0] // "") | test("\\(Recomendado\\)") | not))] | length' <<<"$input")
    if [ "${bad:-0}" != 0 ]; then
      echo "lane-guard: las preguntas de carril ofrecen todas sus opciones (Continuar y Plan Matt, u Orquestar y Continuar), ordenadas por recomendación: primero la recomendada, con \"(Recomendado)\" en su label, y después el resto de la más a la menos adecuada (ADR 0069)." >&2
      exit 2
    fi ;;
  ExitPlanMode)
    tp=$(jq -r '.transcript_path // empty' <<<"$input")
    [ -n "$tp" ] && [ -r "$tp" ] || exit 0
    # One letter per relevant event, in transcript order: E = EnterPlanMode, G = grilling loaded
    # (Skill tool call or the user typing the slash command), M = Plan Matt picked in an AskUserQuestion
    # answer (`="Plan Matt…"`). Continuar is not tracked: the Orquestar question also has a Continuar.
    seq=$(jq -r '
      # Only real AskUserQuestion answers count: tool output that merely quotes `="Plan Matt"` must not.
      def lanes: if test("^(The user answered|Your questions have been answered)")
        then [scan("=\"Plan Matt") | "M"] | join("") else "" end;
      if .type == "assistant" then
        .message.content[]? | select(.type == "tool_use")
        | if .name == "EnterPlanMode" then "E"
          elif .name == "Skill" and ((.input.skill // "") | test("grill")) then "G"
          else empty end
      elif .type == "user" then
        (.message.content
          | if type == "string" then .
            else ([.[]? | (.text? // empty), (.content? | if type == "string" then . elif type == "array" then ([.[]? | .text? // empty] | join(" ")) else empty end)] | join(" ")) end)
        | ((if test("<command-name>/?[^<]*grill") then "G" else "" end) + lanes)
        | select(. != "")
      else empty end' "$tp" 2>/dev/null | tr -d '\n')
    # Only a Plan Matt needs the interview (never picked in this session = not checked).
    [[ "$seq" == *M* ]] || exit 0
    # Plan mode entered with EnterPlanMode: the interview must come after the last entry.
    # Entered by hand (shift+tab, no EnterPlanMode call): any interview in the session counts.
    after=${seq##*E}
    if [[ "$after" != *G* ]]; then
      echo "lane-guard: antes de presentar un Plan Matt hace falta la entrevista: cargá la skill \`mattpocock-skills:grilling\` y entrevistá al usuario con AskUserQuestion, una pregunta por vez, hasta que no quede nada por suponer. Recién después llamá a ExitPlanMode." >&2
      exit 2
    fi ;;
esac
exit 0
