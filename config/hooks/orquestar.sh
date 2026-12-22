#!/usr/bin/env bash
# PostToolUse(AskUserQuestion) hook (ADR 0039): when the user picks «Orquestar», inject the fixed
# orchestration procedure, so every run is handled the same way instead of being improvised.
# Only reacts to a real answer that starts with "Orquestar"; anything else is a no-op.
# Subagents are not checked (they never orchestrate).
set -uo pipefail

input=$(cat)
[ -n "$(jq -r '.agent_type // empty' <<<"$input")" ] && exit 0
[ "$(jq -r '.tool_name // empty' <<<"$input")" = "AskUserQuestion" ] || exit 0

# The answer can come as an object ({answers: {question: label}}) or as the text Claude Code writes
# back ("…"="Orquestar (Recomendado)"…). Both are read; only the picked labels count, never the options.
picked=$(jq -r '
  .tool_response
  | if type == "object" then [(.answers // {})[]?]
    elif type == "string" then [scan("=\"([^\"]*)\"")[0]]
    else [] end
  | map(select(type == "string") | ascii_downcase | select(startswith("orquestar")))
  | length' <<<"$input" 2>/dev/null)
[ "${picked:-0}" != 0 ] || exit 0

read -r -d '' context <<'EOF'
Orquestar elegido (ADR 0036, 0039, 0064). Procedimiento fijo, sin variantes:
1. Esta sesión coordina y no escribe el código de los tickets. Antes de repartir: trae `dev` y mira los PR abiertos del usuario, lee cada ticket y lo pasa a «In Progress», fija el contrato si el trabajo cruza back y front (el back lo define), y crea una rama + worktree por ticket y repo, desde `origin/dev`, o anidada sobre la rama de un PR propio abierto si el ticket necesita su código (su PR apunta a esa rama; nunca sobre el PR de otro; ADR 0073). Si el repo tiene una skill de orquestación, la sigue, también para abrir el PR en borrador al empezar.
2. Un líder por worktree, como sesión aparte y no como subagente de esta sesión: Opus (el modelo de líder del perfil), con el contexto de su repo, que puede lanzar sus propios `worker` y `scout`. No lanza reviewer; commitea atómico y, al cerrar cada funcionalidad, corre solo sus tests, se autorrevisa con las skills del repo y hace un commit de cierre (ADR 0071); nunca lint, typecheck, build ni la suite entera: eso lo corre una vez esta sesión, o el reviewer cuando hay (ADR 0084), y no verifica en el navegador: eso gasta tokens y lo cubre la revisión del padre (ADR 0048). Transporte: en Orca, `orchestration worker-start --environment local --spec-file <brief> --worktree branch:<rama> --agent claude --model <modelo de líder>` (skill `orchestration`), sin `--keep-open`: el líder se cierra solo al reportar, y su `dispatch_id` (del recibo) se guarda para mandarle cosas después; `--keep-open` solo si el usuario quiere seguir charlando con ese líder (ADR 0064); en T3 Code, `t3_thread_launch` en el proyecto del repo; sin ninguno de los dos, avisar al usuario antes de usar un subagente.
3. Los independientes arrancan en paralelo. El front de un ticket cuyo back define el contrato también arranca a la par, contra el contrato escrito en su brief. Solo cuando el contrato no se puede escribir de antemano, el orden lo lleva Orca: `orchestration run-create --environment local --objective <ticket>`, una tarea por líder con `task-create --environment local --spec-file <brief>` (la dependiente con `--deps '["<id de la tarea del back>"]'`), y `worker-start --task <id>` para cada una de `task-list --environment local --ready`; al despertar, se lanzan las que pasaron a listas (ADR 0064).
4. Brief por líder, corto: el ticket textual, la causa si ya está ubicada (archivo y línea), el contrato si cambia, los archivos a tocar, las decisiones ya tomadas y las rutas de las skills del repo que no ve solo. Nada que el repo ya le da (su `CLAUDE.md`, sus skills). Cierra con «commits atómicos sin correr nada; al cerrar cada funcionalidad, solo sus tests y la autorrevisión con las skills del repo, y un commit de cierre (vacío si no hubo arreglos) con los tests corridos; sin lint, typecheck ni suite entera, sin reviewer, sin navegador; commit en la rama: `git add` en un comando y el commit solo en el suyo, `git commit -q -m "título" -m "cuerpo"`, sin `cd`, sin `&& git log` y sin heredoc; sin push, sin PR, sin Jira». Entrega: hash de los commits, archivos, decisiones fuera del brief y lo que quedó abierto.
5. Lanzados los líderes, terminar el turno: el harness despierta a esta sesión. Nunca pollear.
6. Al volver los líderes: si el ticket cambia algo visible, primero las capturas sin subir, con sus vistas previas (según la skill de orquestación del repo). Después, en un repo de una organización, la revisión de `review-handoff` por PR: un solo reviewer con los dos ejes (si back y front van juntos, los dos diffs en un brief; ADR 0084), con solo el diff (`git diff <base>...HEAD`), el ticket textual y las rutas absolutas de las vistas previas; corre una vez los comandos del CI del repo (`.github/workflows`) y revisa con la skill de review del repo. En un repo personal no hay reviewer salvo pedido: esta sesión corre una vez lint, typecheck y los tests de los módulos tocados; la suite completa es del CI remoto. Si un arreglo cambia algo visible, las capturas se sacan de nuevo. Nadie más vuelve a correr los checks. Lo chico se le manda al líder con `orchestration send --to dispatch:<dispatch_id> --subject <tema> --body-file <archivo>`, que lo reabre con su contexto aunque ya se haya cerrado, y commitea; lo grande, al usuario. Con la review limpia: push, las capturas revisadas subidas a la sección `Capturas` y el PR pasa a listo con su ticket a pruebas y el comentario, según la política del producto.
Antes de lanzar cada líder, aprobar los imports externos de su worktree con `bash __HUB__/scripts/approve-claude-imports.sh <worktree>` (el usuario lo autorizó para todo worktree nuevo, 2026-11-19): sin eso la sesión frena en «Allow external CLAUDE.md file imports?», que el bypass de permisos no saltea. Nunca se contesta ese aviso por la terminal del líder.
EOF

# The approval script lives in the hub; ~/.claude/hooks is a symlink to its config/hooks.
hub=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../.." && pwd)
context=${context//__HUB__/$hub}

jq -n --arg c "$context" '{hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: $c}}'
exit 0
