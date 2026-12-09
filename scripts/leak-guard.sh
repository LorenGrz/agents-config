#!/usr/bin/env bash
# leak-guard.sh - keep private organization data out of this public repo.
#
# Usage: leak-guard.sh [--all | --staged | --message <file> | --log <git-log-args...> | --refs <name...>]
#   --all      every tracked file: names and content (default)
#   --staged   files being committed: names (renames included) and the staged blobs
#   --message  a commit message file (used by the commit-msg hook)
#   --log      commit messages, ref names and patches of a git log range, e.g. --log A..B
#   --refs     branch/tag names about to be pushed (the pre-push hook)
#
# Checks (exit 1 on any):
#   1. nothing tracked under organizations/ except README.md and _template/
#   2. no blocklist term in names or content, binary files included: a plain term is a case-insensitive fixed
#      string; a `re:<ERE>` term is a case-sensitive extended regex (e.g. re:\bABC\b for a short word; no ^ or $)
#   3. no obvious secret (AWS key, private key block, GitHub/OpenAI-style token)
#
# It NEVER prints a blocklist term: a path that contains one is shown as <path #id>, and in CI
# (CI set) every path is shown that way. Messages and content are reported as file:line only.
#
# Blocklist: one term per line (# comments ok), from $LEAK_BLOCKLIST (newline-separated, for a
# CI secret) and ~/.config/agents-config/blocklist (override: LEAK_BLOCKLIST_FILE); scripts/orgs.sh
# maintains the local file. Without any term: a warning locally, a failure in CI.
# Limits: it only knows the listed terms (renamed or abbreviated names pass) and it cannot see
# history that was already pushed.
set -uo pipefail
shopt -s lastpipe   # the last stage of a pipeline runs in this shell, so `fail` survives

HUB="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$HUB"
MODE="${1:---all}"; [ $# -gt 0 ] && shift
BL_FILE="${LEAK_BLOCKLIST_FILE:-$HOME/.config/agents-config/blocklist}"
SECRETS='AKIA[0-9A-Z]{16}|-----BEGIN ([A-Z]+ )?PRIVATE KEY-----|ghp_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{40,}|sk-[A-Za-z0-9]{32,}'
fail=0
tf="$(mktemp)"; rf="$(mktemp)"; trap 'rm -f "$tf" "$rf" "$tf.all"' EXIT

{ printf '%s\n' "${LEAK_BLOCKLIST:-}"; [ -f "$BL_FILE" ] && cat "$BL_FILE"; } | sed -e 's/\r$//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e '/^\(#\|$\)/d' > "$tf.all"
grep -v '^re:' "$tf.all" > "$tf"; { grep '^re:' "$tf.all" || true; } | sed 's/^re://' > "$rf"
have_terms=0; { [ -s "$tf" ] || [ -s "$rf" ]; } && have_terms=1
# a broken re: term would silently disable every re: term: refuse to run (without printing it)
# (grep exits 2 on a syntax error, and only warns, exit 1, on a stray escape like \d that it then matches literally)
if [ -s "$rf" ]; then
  err="$(grep -E -f "$rf" </dev/null 2>&1 >/dev/null)"; rc=$?
  # a letter or digit escape other than \b \B \w \W \s \S (\d, \1...) is matched literally by some greps, silently
  bad="$(sed -e 's/\\\\//g' -e 's/\\[bBwWsS<>]//g' "$rf" | grep -c '\\[A-Za-z0-9]' || true)"
  { [ "$rc" -eq 2 ] || [ -n "$err" ] || [ "$bad" -gt 0 ]; } && { echo "leak-guard: an re: term in the blocklist is not a valid extended regex" >&2; exit 2; }
fi

# Fixed terms match as case-insensitive text, re: terms as case-sensitive ERE.
# tg <grep options>: lines of stdin that hold a term. Stdin goes to its own temp file (one per call: calls run
# at both ends of a pipe), so binary content keeps its NUL bytes.
tg() {
  local in; in="$(mktemp)"; cat > "$in"
  [ -s "$tf" ] && grep "$@" -iF -f "$tf" -- "$in"
  [ -s "$rf" ] && grep "$@" -E -f "$rf" -- "$in"
  rm -f "$in"; return 0
}
# tgz <grep options>: the same over the NUL-separated paths on stdin, through xargs (no ARG_MAX limit)
tgz() {
  local list; list="$(mktemp)"; cat > "$list"
  [ -s "$tf" ] && xargs -0 -r grep "$@" -iF -f "$tf" -- < "$list" 2>/dev/null
  [ -s "$rf" ] && xargs -0 -r grep "$@" -E -f "$rf" -- < "$list" 2>/dev/null
  rm -f "$list"; return 0
}
has_term() { [ "$have_terms" -eq 1 ] && { { [ -s "$tf" ] && grep -qiF -f "$tf" <<<"$1"; } || { [ -s "$rf" ] && grep -qE -f "$rf" <<<"$1"; }; }; }
# loc <path>: how a path may be shown (redacted when it holds a term, or always in CI)
loc() {
  if [ -n "${CI:-}" ] || has_term "$1"; then printf '<path #%s>' "$(printf '%s' "$1" | cksum | cut -d' ' -f1)"; else printf '%s' "$1"; fi
}
report() { echo "leak-guard: $*" >&2; fail=1; }
hit_list() { # hit_list <label> : reads "path:line" or "path" lines on stdin
  local n=0 shown=0 l p
  while IFS= read -r l; do
    n=$((n + 1)); [ "$shown" -lt 15 ] || continue
    shown=$((shown + 1))
    if [ -n "${CI:-}" ] || has_term "$l"; then echo "  <hit #$(printf '%s' "$l" | cksum | cut -d' ' -f1)>" >&2; else echo "  $l" >&2; fi
  done
  [ "$n" -gt 0 ] && report "$1: $n hit(s)"
  return 0
}

# --- 1. organizations/ must stay untracked (count only: the names can be org names)
n="$(git ls-files organizations | grep -cvE '^organizations/(README\.md|_template/)' || true)"
[ "${n:-0}" -gt 0 ] && report "$n tracked file(s) under organizations/ (each org is its own private repo)"

scan_names() { # scan_names : reads NUL-separated paths
  local f
  while IFS= read -r -d '' f; do has_term "$f" && echo "$f"; done | hit_list "blocklist term in a file name"
}

case "$MODE" in
  --all)
    git ls-files -z | scan_names
    [ "$have_terms" -eq 1 ] && { git ls-files -z | tgz -aHn | cut -d: -f1,2 | sort -u | hit_list "blocklist term in content"; }
    git ls-files -z | xargs -0 -r grep -aHnE "$SECRETS" -- 2>/dev/null | cut -d: -f1,2 | sort -u | hit_list "possible secret"
    ;;
  --staged)
    git diff --cached --name-only -z --diff-filter=ACMR | scan_names
    while IFS= read -r -d '' f; do
      if [ "$have_terms" -eq 1 ]; then git show ":$f" 2>/dev/null | tg -an | cut -d: -f1 | sort -un | while read -r n; do printf '%s:%s\n' "$f" "$n"; done; fi
    done < <(git diff --cached --name-only -z --diff-filter=ACMR) | hit_list "blocklist term in staged content"
    while IFS= read -r -d '' f; do
      git show ":$f" 2>/dev/null | grep -anE "$SECRETS" | cut -d: -f1 | while read -r n; do printf '%s:%s\n' "$f" "$n"; done
    done < <(git diff --cached --name-only -z --diff-filter=ACMR) | hit_list "possible secret in staged content"
    ;;
  --message)
    f="${1:-}"; [ -f "$f" ] || { echo "leak-guard: --message needs a file" >&2; exit 2; }
    msg="$(grep -av '^#' "$f" || true)"   # git comments (and the -v diff) are not part of the message
    [ "$have_terms" -eq 1 ] && { tg -a <<<"$msg" | sort -u | sed 's|.*|commit message|' | hit_list "blocklist term in the commit message"; }
    grep -aE "$SECRETS" <<<"$msg" | sed 's|.*|commit message|' | hit_list "possible secret in the commit message"
    ;;
  --log)
    [ $# -gt 0 ] || { echo "leak-guard: --log needs git log arguments" >&2; exit 2; }
    if ! out="$(git log --format='%H%n%B%n%D%n--' "$@" 2>/dev/null)"; then
      echo "leak-guard: git log failed for the given range (unknown commit?); nothing was checked" >&2; exit 2
    fi
    # patches too: a term added in one commit and removed in the next is still in the pushed history.
    # Only added lines count: a removed line was already in the parent tree (public, or added by
    # another commit of the same range, whose patch is scanned too), so removing a leak never fails.
    if ! patches="$(git log -p --format= "$@" 2>/dev/null)"; then echo "leak-guard: git log -p failed" >&2; exit 2; fi
    patches="$(grep -a '^+' <<<"$patches" | grep -av '^+++ ' || true)"
    [ "$have_terms" -eq 1 ] && { tg -an <<<"$out" | cut -d: -f1 | sort -un | sed 's|^|log line |' | hit_list "blocklist term in commit messages or ref names"; }
    [ "$have_terms" -eq 1 ] && { tg -a <<<"$patches" | sort -u | sed 's|.*|patch|' | hit_list "blocklist term in the patches of the range"; }
    grep -anE "$SECRETS" <<<"$out" | cut -d: -f1 | sed 's|^|log line |' | hit_list "possible secret in commit messages"
    grep -aE "$SECRETS" <<<"$patches" | sed 's|.*|patch|' | hit_list "possible secret in the patches of the range"
    ;;
  --refs)
    for r in "$@"; do has_term "$r" && echo "$r"; done | sed 's|.*|ref|' | hit_list "blocklist term in a branch or tag name"
    ;;
  *) echo "usage: leak-guard.sh [--all | --staged | --message <file> | --log <args> | --refs <name...>]" >&2; exit 2 ;;
esac

if [ "$have_terms" -eq 0 ]; then
  if [ -n "${CI:-}" ]; then report "no blocklist configured in CI (set the LEAK_BLOCKLIST secret); term checks did not run"
  else echo "leak-guard: no blocklist configured (organization and secret checks only)" >&2; fi
fi

[ "$fail" -eq 0 ] && echo "leak-guard: ok ($MODE)"
exit "$fail"
