#!/usr/bin/env bash
# paste-preview-no-autoedit.sh - stop paste-preview from opening its editor on every paste.
# The "Edit" button next to each pasted image still opens it on demand.
#
# paste-preview (alan890104/claude-code-paste-preview) has no setting for this, so we comment the one
# line that queues the editor in `capture()` (hooks/register.tsx). Idempotent; a plugin update
# overwrites the file, so install.sh re-runs this after installing plugins.
#
# The target line, by plugin version (indentation is kept; CRLF files, as on Windows, are handled):
#   < 0.3.0   `  if (file !== '') enqueue($, n, file)`
#   0.3.0     `    enqueue($, n, at, file)`          (inside an `if (file !== '') {` block)
# The Edit button's own `enqueue(...)` call is mid-line, so the anchored match never touches it.
#
# Usage: paste-preview-no-autoedit.sh [--dry-run]
set -euo pipefail

DRY_RUN=0
[ "${1:-}" = "--dry-run" ] && DRY_RUN=1

# ERE for a whole line (optional trailing CR): indentation, then one of the forms above.
TARGET='^[[:space:]]*(if \(file !== '"''"'\) )?enqueue\(\$, n, (at, )?file\)'$'\r''?$'
MARK="// local patch (agents-config): the editor no longer opens on paste; the Edit button still does."
PLUGINS="${CLAUDE_PLUGINS_DIR:-$HOME/.claude/plugins}"

patched=0
while IFS= read -r f; do
  if grep -qF -- "local patch (agents-config)" "$f" || grep -qF -- "local patch (Loren)" "$f"; then
    echo "ok:      already patched: ${f#"$HOME"/}"
    continue
  fi
  if [ "$(grep -cE -- "$TARGET" "$f")" -ne 1 ]; then
    echo "warn:    target line not found exactly once (plugin changed?): ${f#"$HOME"/}" >&2
    continue
  fi
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "  [dry-run] would patch ${f#"$HOME"/}"
    continue
  fi
  tmp="$(mktemp)"
  # The regex goes through ENVIRON: `awk -v` would eat its backslashes. BINMODE=3: gawk on Windows (Git Bash)
  # reads and writes in text mode and would strip every CR of the file; no effect elsewhere.
  RE="$TARGET" awk -v BINMODE=3 -v mark="$MARK" '
    $0 ~ ENVIRON["RE"] {
      match($0, /^[[:space:]]*/); indent = substr($0, 1, RLENGTH); rest = substr($0, RLENGTH + 1)
      cr = (substr($0, length($0)) == "\r") ? "\r" : ""
      print indent mark cr
      print indent "// " rest
      next
    }
    { print }' "$f" >"$tmp"
  cat "$tmp" >"$f" && rm -f "$tmp"
  echo "patched: ${f#"$HOME"/}"
  patched=$((patched + 1))
done < <(find "$PLUGINS/cache/paste-preview" "$PLUGINS/marketplaces/paste-preview" -name register.tsx -path '*hooks*' -not -path '*/node_modules/*' 2>/dev/null)

[ "$patched" -gt 0 ] && echo "restart Claude Code or run /reload-plugins for the patch to take effect"
exit 0
