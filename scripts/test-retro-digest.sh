#!/usr/bin/env bash
# test-retro-digest.sh: retro-digest.mjs sobre sesiones armadas a mano (ADR 0082). Corre en Linux y en Git Bash.
set -uo pipefail
HUB=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
case "${OSTYPE:-}" in msys* | cygwin*) T=$(cygpath -m "$T") ;; esac # node nativo de Windows no entiende /tmp
fails=0
check() { if grep -qF -- "$2" "$T/out.md"; then echo "ok   $1"; else echo "FAIL $1: falta «$2»"; fails=$((fails + 1)); fi; }

mkdir -p "$T/claude/proj/s1/subagents" "$T/codex"
cat >"$T/claude/proj/a.jsonl" <<'EOF'
{"type":"ai-title","aiTitle":"Sesión con trabas"}
{"attachment":{"type":"hook_success","hookEvent":"PreToolUse","command":"bash ~/.claude/hooks/lento.sh","durationMs":1500,"toolUseID":"h1"}}
{"attachment":{"type":"hook_non_blocking_error","hookEvent":"Stop","command":"node gate.mjs","stderr":"node: command not found","durationMs":10,"toolUseID":"h2"}}
{"attachment":{"type":"hook_cancelled","hookEvent":"PostToolUse","toolUseID":"h1"}}
{"attachment":{"type":"hook_additional_context","hookName":"SessionStart","hookEvent":"SessionStart","content":["contexto"]}}
{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t1","name":"Bash","input":{"command":"git push origin x"}}]}}
{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t1","is_error":true,"content":"Exit code 1\nfatal: rejected at line 12"}]}}
{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t2","name":"Bash","input":{"command":"git push origin y"}}]}}
{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t2","is_error":true,"content":"Exit code 1\nfatal: rejected at line 99"}]}}
{"type":"user","message":{"content":[{"type":"text","text":"[Request interrupted by user]"}]}}
no es json
EOF
cat >"$T/claude/proj/s1/subagents/agent-1.jsonl" <<'EOF'
{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t3","name":"Bash","input":{"command":"git push origin z"}}]}}
{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t3","is_error":true,"content":"fatal: rejected at line 7"}]}}
EOF
cat >"$T/codex/rollout.jsonl" <<'EOF'
{"type":"response_item","payload":{"type":"function_call","call_id":"c1","name":"shell","arguments":"{\"command\":[\"npm\",\"test\"]}"}}
{"type":"response_item","payload":{"type":"function_call_output","call_id":"c1","output":"{\"output\":\"boom\",\"metadata\":{\"exit_code\":2}}"}}
EOF
cp "$T/claude/proj/a.jsonl" "$T/claude/proj/viejo.jsonl"
touch -d '30 days ago' "$T/claude/proj/viejo.jsonl"

node "$HUB/scripts/retro-digest.mjs" --days 7 --root "$T/claude" --root "$T/codex" --out "$T/out.md" >/dev/null ||
  { echo "FAIL el digest salió con error"; exit 1; }
check "solo archivos del período (el viejo no cuenta)" "3 archivos (2 sesiones principales)"
check "hook lento: corridas, tiempo y cancelado por toolUseID" "| bash ~/.claude/hooks/lento.sh | PreToolUse PostToolUse | 1 | 1.5 | 1500 | 0 | 1 |"
check "hook con error y su stderr" "| node gate.mjs | Stop | 1 | 0.0 | 10 | 1 | 0 | node: command not found |"
check "el mismo error con otro número se agrupa, subagentes incluidos" "| 3 | 2 | Bash: git push origin x | fatal: rejected at line 12 |"
check "interrupción y título de la sesión" "| 2 | 1 | 2 | Sesión con trabas |"
check "error de Codex por exit_code" "| 1 | 0 | 0 | "
if grep -qF "| SessionStart | SessionStart |" "$T/out.md"; then
  echo "FAIL un hook sin corrida no hace fila"; fails=$((fails + 1))
else echo "ok   un hook sin corrida no hace fila"; fi
if [ "$fails" -gt 0 ]; then echo "$fails fallas"; exit 1; fi
echo "retro-digest: todo ok"
