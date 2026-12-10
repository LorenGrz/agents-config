#!/usr/bin/env bash
# test-paste-preview-patch.sh - offline checks for config/patches/paste-preview-no-autoedit.sh on fake plugin
# trees: the pre-0.3.0 and 0.3.0 forms of the target line, CRLF files, idempotence, and the Edit button left alone.
set -uo pipefail
REAL="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
P="$REAL/config/patches/paste-preview-no-autoedit.sh"
pass=0; failn=0
check() { if eval "$2"; then pass=$((pass + 1)); echo "ok   $1"; else failn=$((failn + 1)); echo "FAIL $1"; fi; }
MARK="local patch (agents-config)"

# plugin <dir> <eol> <line...>: writes <dir>/cache/paste-preview/paste-preview/x/hooks/register.tsx
plugin() {
  local d="$1" eol="$2"; shift 2
  local f="$d/cache/paste-preview/paste-preview/x/hooks/register.tsx"
  mkdir -p "$(dirname "$f")"
  printf "%s$eol" "$@" >"$f"
  echo "$f"
}
BUTTON="  <Button onPress={() => conversationNow(\$).then(at => enqueue(\$, n, at, shot.file))} />"

# pre-0.3.0 form, LF
f=$(plugin "$W/old" '\n' "const capture = () => {" "  if (file !== '') enqueue(\$, n, file)" "}" "$BUTTON")
CLAUDE_PLUGINS_DIR="$W/old" bash "$P" >/dev/null 2>&1
check "old form: marker added" 'grep -qF "  // $MARK" "$f"'
check "old form: line commented" 'grep -qxF "  // if (file !== '"''"') enqueue(\$, n, file)" "$f"'
check "old form: button untouched" 'grep -qxF "$BUTTON" "$f"'

# 0.3.0 form, CRLF (Windows checkout)
f=$(plugin "$W/new" '\r\n' "  if (file !== '') {" "    enqueue(\$, n, at, file)" "    known.add(x)" "  }" "$BUTTON")
CLAUDE_PLUGINS_DIR="$W/new" bash "$P" >/dev/null 2>&1
# Byte-for-byte (cmp): grep on Git Bash ignores the CR, so it cannot tell CRLF from LF.
printf '%s\r\n' "  if (file !== '') {" "    // $MARK: the editor no longer opens on paste; the Edit button still does." \
  "    // enqueue(\$, n, at, file)" "    known.add(x)" "  }" "$BUTTON" >"$W/expected"
check "0.3.0 CRLF: line commented with marker, indent and every CR kept" 'cmp -s "$f" "$W/expected"'

# idempotent
before=$(md5sum <"$f")
out=$(CLAUDE_PLUGINS_DIR="$W/new" bash "$P" 2>&1)
check "second run: no change" '[ "$(md5sum <"$f")" = "$before" ]'
check "second run: says already patched" 'grep -q "already patched" <<<"$out"'

# dry-run changes nothing
f=$(plugin "$W/dry" '\n' "    enqueue(\$, n, at, file)")
before=$(md5sum <"$f")
CLAUDE_PLUGINS_DIR="$W/dry" bash "$P" --dry-run >/dev/null 2>&1
check "dry-run: no change" '[ "$(md5sum <"$f")" = "$before" ]'

# unknown form: warns, no change
f=$(plugin "$W/unk" '\n' "    openEditor(file)")
out=$(CLAUDE_PLUGINS_DIR="$W/unk" bash "$P" 2>&1)
check "unknown form: warns" 'grep -q "^warn:" <<<"$out"'
check "unknown form: no marker" '! grep -qF "$MARK" "$f"'

echo "passed $pass, failed $failn"
[ "$failn" -eq 0 ]
