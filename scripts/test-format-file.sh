#!/usr/bin/env bash
# test-format-file.sh - offline checks for config/hooks/format-file.sh with a fake prettier: it runs the project's
# formatter, honors format-skip, and never hangs on a file with no formatter above it. The Windows-path cases
# (C:\x\y, as Claude Code sends them on Windows) run only where cygpath exists (Git Bash).
set -uo pipefail
REAL="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
H="$REAL/config/hooks/format-file.sh"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
pass=0; failn=0
check() { if eval "$2"; then pass=$((pass + 1)); echo "ok   $1"; else failn=$((failn + 1)); echo "FAIL $1"; fi; }

mkdir -p "$W/p/node_modules/.bin" "$W/p/src" "$W/q"
printf '#!/bin/sh\necho "$3" >> "%s/log"\n' "$W" >"$W/p/node_modules/.bin/prettier"
chmod +x "$W/p/node_modules/.bin/prettier"
echo x >"$W/p/src/a.md"; echo x >"$W/q/b.md"
# hook <path> [env...]: runs the hook on an Edit of <path> (10 s cap: a hang is a failure, not a stuck suite)
hook() { local f=$1; shift; jq -nc --arg f "$f" '{tool_input:{file_path:$f}}' | env "$@" timeout 10 bash "$H" >/dev/null; }

hook "$W/p/src/a.md"; rc=$?
check "runs the project's prettier on the file" '[ $rc = 0 ] && grep -q "a.md" "$W/log"'
hook "$W/q/b.md"; rc=$?
check "no formatter above the file: exits 0" '[ $rc = 0 ]'
rm -f "$W/log"; printf '%s/p\n' "$W" >"$W/skip"
hook "$W/p/src/a.md" CLAUDE_FORMAT_SKIP="$W/skip"
check "format-skip prefix: not formatted" '[ ! -e "$W/log" ]'

if command -v cygpath >/dev/null 2>&1; then
  win="$(cygpath -w "$W")"
  rm -f "$W/log"
  hook "$win\\p\\src\\a.md"; rc=$?
  check "Windows path: runs the project's prettier" '[ $rc = 0 ] && grep -q "a.md" "$W/log"'
  hook "$win\\q\\b.md"; rc=$?
  check "Windows path, no formatter: exits 0, no hang" '[ $rc = 0 ]'
  rm -f "$W/log"; printf '%s\\p\n' "$win" >"$W/skip"
  hook "$win\\p\\src\\a.md" CLAUDE_FORMAT_SKIP="$W/skip"
  check "Windows format-skip prefix: not formatted" '[ ! -e "$W/log" ]'
else
  echo "skip Windows-path cases (no cygpath)"
fi

echo "passed $pass, failed $failn"
[ "$failn" -eq 0 ]
