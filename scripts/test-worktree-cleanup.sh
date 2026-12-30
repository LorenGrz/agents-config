#!/usr/bin/env bash
# test-worktree-cleanup.sh - offline checks for config/hooks/worktree-cleanup.sh (ADR 0030): temp repos with
# linked worktrees and a fake `gh` on the PATH (the PR lookup is a file per branch, no network).
set -uo pipefail
HUB="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOK="$HUB/config/hooks/worktree-cleanup.sh"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
pass=0; failn=0
check() { if eval "$2"; then pass=$((pass + 1)); echo "ok   $1"; else failn=$((failn + 1)); echo "FAIL $1"; fi; }
# Windows (Git Bash, ADR 0080): the hook works with paths as git writes them (C:/x, `pwd -W`), so that is what it
# hands to Orca; WG is $W in that form (the same as $W elsewhere).
win=0; case "${OSTYPE:-}" in msys* | cygwin*) win=1 ;; esac
WG="$W"; [ $win -eq 0 ] || WG="$(cd "$W" && pwd -W)"

# fake gh: `gh pr list --repo R --head B ...` prints $FAKE_PRS/<B with / as _>.json, or [] when there is none
mkdir -p "$W/bin" "$W/prs"
cat >"$W/bin/gh" <<'GH'
#!/usr/bin/env bash
# like the real gh with CLICOLOR_FORCE=1 or GH_FORCE_TTY: ANSI codes that jq cannot read
{ [ "${CLICOLOR_FORCE:-0}" = 1 ] || [ -n "${GH_FORCE_TTY:-}" ]; } && printf '\033[1;37m'
head=""; while [ $# -gt 0 ]; do [ "$1" = "--head" ] && head="$2"; shift; done
f="$FAKE_PRS/${head//\//_}.json"
[ -f "$f" ] && cat "$f" || echo '[]'
GH
chmod +x "$W/bin/gh"
export FAKE_PRS="$W/prs" CLICOLOR_FORCE=1  # the hook must turn color off (it reaches hooks from Claude Code's env)
# fake orca: logs every call; `worktree list --json` prints $W/orca-list.json; `worktree rm` works only for a path
# that no longer exists (a stale entry), so a real worktree falls back to git worktree remove
cat >"$W/bin/orca" <<'ORCA'
#!/usr/bin/env bash
echo "$*" >>"$FAKE_ORCA_LOG"
case "$1 $2" in
  "worktree list") cat "$FAKE_ORCA_LIST" 2>/dev/null || echo '{}' ;;
  "worktree rm") p="${4#path:}"; [ ! -e "$p" ] ;;
esac
ORCA
chmod +x "$W/bin/orca"
export WORKTREE_CLEANUP_ORCA="$W/bin/orca" FAKE_ORCA_LOG="$W/orca.log" FAKE_ORCA_LIST="$W/orca-list.json"
export PATH="$W/bin:$PATH"

# mkrepo <dir> -> repo with one commit on main and a github origin (never fetched; origin/main faked at init)
mkrepo() { mkdir -p "$1" && git -C "$1" init -q -b main && git -C "$1" commit -q --allow-empty -m init \
  && git -C "$1" remote add origin https://github.com/acme/"$(basename "$1")".git && push_main "$1"; }
# push_main <repo> -> origin/main points at the local main (a push, without a remote)
push_main() { git -C "$1" update-ref refs/remotes/origin/main "$(git -C "$1" rev-parse main)"; }
# mergein <repo> <branch> -> --no-ff merge of the branch into main (main is checked out in the main worktree)
mergein() { git -C "$1" merge -q --no-ff "$2" -m "Merge $2"; }
# mkwt <repo> <branch> -> worktree <repo>-<branch> with one extra commit
mkwt() { git -C "$1" worktree add -q -b "$2" "$1-$2" && git -C "$1-$2" commit -q --allow-empty -m "work $2"; }
# merged <branch> <oid> <number> -> the fake PR lookup answers a merged PR
merged() { printf '[{"number":%s,"headRefOid":"%s","baseRefName":"%s"}]\n' "$3" "$2" "${4:-main}" >"$W/prs/${1//\//_}.json"; }
head_of() { git -C "$1" rev-parse HEAD; }
has_branch() { git -C "$1" show-ref --verify --quiet "refs/heads/$2"; }
# run <cwd> [args] -> hook run as the SessionStart hook with that cwd
run() { jq -n --arg c "$1" '{hook_event_name:"SessionStart",cwd:$c}' | bash "$HOOK"; }

# --- scope: a repo, from its main worktree
R="$W/r1/repo-a"; mkrepo "$R"
mkwt "$R" feat-ok; merged feat-ok "$(head_of "$R-feat-ok")" 11
mkwt "$R" feat-dirty; merged feat-dirty "$(head_of "$R-feat-dirty")" 12; echo x >"$R-feat-dirty/new.txt"
mkwt "$R" feat-ahead; merged feat-ahead "$(head_of "$R-feat-ahead")" 13; git -C "$R-feat-ahead" commit -q --allow-empty -m later
mkwt "$R" feat-open
mkwt "$R" feat-here; merged feat-here "$(head_of "$R-feat-here")" 14
out="$(run "$R-feat-here/")"
check "deletes the merged worktree whose head matches" '[ ! -d "$R-feat-ok" ] && ! has_branch "$R" feat-ok'
check "reports it as SessionStart additionalContext" 'jq -e ".hookSpecificOutput.hookEventName == \"SessionStart\" and (.hookSpecificOutput.additionalContext | test(\"borré .*repo-a-feat-ok \\\\(rama feat-ok, PR #11 mergeado\\\\)\"))" <<<"$out" >/dev/null'
check "does not touch a worktree with uncommitted changes" '[ -d "$R-feat-dirty" ] && has_branch "$R" feat-dirty'
check "reports the merged worktree it kept for changes, with the files" 'jq -r ".hookSpecificOutput.additionalContext" <<<"$out" | grep -q "no borré .*feat-dirty (rama feat-dirty, PR #12 mergeado): tiene cambios sin commitear (new.txt)"'
check "does not touch a worktree whose head differs from the PR head" '[ -d "$R-feat-ahead" ] && has_branch "$R" feat-ahead'
check "does not touch a worktree without a merged PR" '[ -d "$R-feat-open" ] && has_branch "$R" feat-open'
check "does not touch the worktree that holds the cwd" '[ -d "$R-feat-here" ] && has_branch "$R" feat-here'
check "does not touch the main worktree" '[ -d "$R/.git" ] && has_branch "$R" main'
check "reports only what it deleted, plus the merged one it kept" '[ "$(jq -r ".hookSpecificOutput.additionalContext" <<<"$out" | grep -c "cleanup: borré")" = 1 ] && [ "$(jq -r ".hookSpecificOutput.additionalContext" <<<"$out" | wc -l)" = 2 ]'
git -C "$R" worktree remove --force "$R-feat-dirty"
check "nothing to delete prints nothing" '[ -z "$(run "$R-feat-here")" ]'

# --- dry run and manual mode
mkwt "$R" feat-dry; merged feat-dry "$(head_of "$R-feat-dry")" 21
out="$(bash "$HOOK" --cwd "$R" --dry-run)"
check "--dry-run lists but does not delete" '[ -d "$R-feat-dry" ] && has_branch "$R" feat-dry && grep -q "borraría .*feat-dry.*PR #21" <<<"$out"'
out="$(bash "$HOOK" --cwd "$R")"
check "--cwd deletes and prints plain text" '[ ! -d "$R-feat-dry" ] && ! has_branch "$R" feat-dry && grep -q "^worktree-cleanup: borré .*feat-dry" <<<"$out" && ! grep -q hookSpecificOutput <<<"$out"'
check "--cwd with nothing to do says so" 'grep -q "nada que borrar" <<<"$(bash "$HOOK" --cwd "$R")"'

# --- a merged worktree with something running inside is kept (ADR 0065): the hook never kills processes
mkwt "$R" feat-busy; merged feat-busy "$(head_of "$R-feat-busy")" 25
(cd "$R-feat-busy" && exec sleep 30) & busy=$!
sleep 0.3
out="$(bash "$HOOK" --cwd "$R")"
check "keeps a merged worktree with a live process and says why" '[ -d "$R-feat-busy" ] && kill -0 $busy 2>/dev/null && grep -q "no borré .*feat-busy.*procesos" <<<"$out"'
kill $busy 2>/dev/null; wait $busy 2>/dev/null
bash "$HOOK" --cwd "$R" >/dev/null
check "deletes it once nothing runs there" '[ ! -d "$R-feat-busy" ]'

# --- cwd inside a linked worktree: its siblings are cleaned, itself is not
mkwt "$R" feat-sib; merged feat-sib "$(head_of "$R-feat-sib")" 31
run "$R-feat-open/" >/dev/null
check "from inside a worktree, siblings are cleaned" '[ ! -d "$R-feat-sib" ]'

# --- cwd without stdin cwd falls back to $PWD
mkwt "$R" feat-pwd; merged feat-pwd "$(head_of "$R-feat-pwd")" 41
(cd "$R" && echo '{}' | bash "$HOOK" >/dev/null)
check "no cwd in the JSON uses \$PWD" '[ ! -d "$R-feat-pwd" ]'

# --- a folder that groups repos
F="$W/ws"; mkdir -p "$F"; mkrepo "$F/repo-b"; mkrepo "$F/repo-c"
mkwt "$F/repo-b" t1; merged t1 "$(head_of "$F/repo-b-t1")" 51
mkwt "$F/repo-c" t2; merged t2 "$(head_of "$F/repo-c-t2")" 52
mkwt "$F/repo-c" t3
out="$(run "$F")"
check "folder mode cleans the worktrees of every repo inside" '[ ! -d "$F/repo-b-t1" ] && [ ! -d "$F/repo-c-t2" ] && ! has_branch "$F/repo-b" t1 && ! has_branch "$F/repo-c" t2'
check "folder mode keeps the unmerged one and the main repos" '[ -d "$F/repo-c-t3" ] && [ -d "$F/repo-b/.git" ] && [ -d "$F/repo-c/.git" ]'
check "folder mode reports both" '[ "$(jq -r ".hookSpecificOutput.additionalContext" <<<"$out" | wc -l)" = 2 ]'

# --- local --no-ff merge, no PR (personal repos): the tip is in origin/<default> but off its first-parent chain
L="$W/r2/repo-l"; mkrepo "$L"; git -C "$L" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
git -C "$L" worktree add -q -b feat-fresh "$L-feat-fresh"            # created, no commits of its own
mkwt "$L" feat-local; mkwt "$L" feat-ldirty; mkwt "$L" feat-lhere
mergein "$L" feat-local; mergein "$L" feat-ldirty; mergein "$L" feat-lhere; echo x >"$L-feat-ldirty/new.txt"
git -C "$L" worktree add -q -b feat-stale "$L-feat-stale"            # created at the base tip...
git -C "$L" commit -q --allow-empty -m advance; push_main "$L"         # ...and the base moved on
mkwt "$L" feat-unpushed; mergein "$L" feat-unpushed                   # merged into local main only
out="$(run "$L-feat-lhere")"
check "local: deletes the worktree merged into origin/main with --no-ff" '[ ! -d "$L-feat-local" ] && ! has_branch "$L" feat-local'
check "local: reports it with the base, no PR number" 'jq -r ".hookSpecificOutput.additionalContext" <<<"$out" | grep -qx "worktree-cleanup: borré .*repo-l-feat-local (rama feat-local, mergeada en origin/main)"'
check "local: keeps a fresh worktree with no commits" '[ -d "$L-feat-fresh" ] && has_branch "$L" feat-fresh'
check "local: keeps a fresh worktree after the base moved on" '[ -d "$L-feat-stale" ] && has_branch "$L" feat-stale'
check "local: keeps a merged worktree with uncommitted changes" '[ -d "$L-feat-ldirty" ] && has_branch "$L" feat-ldirty'
check "local: keeps the merged worktree that holds the cwd" '[ -d "$L-feat-lhere" ] && has_branch "$L" feat-lhere'
check "local: keeps a worktree merged only into the local base" '[ -d "$L-feat-unpushed" ] && has_branch "$L" feat-unpushed'
check "local: reports only what it deleted" '[ "$(jq -r ".hookSpecificOutput.additionalContext" <<<"$out" | grep -c "cleanup: borré")" = 1 ]'
check "local: reports the merged worktree it kept for changes" 'jq -r ".hookSpecificOutput.additionalContext" <<<"$out" | grep -q "no borré .*feat-ldirty (rama feat-ldirty, mergeada en origin/main): tiene cambios sin commitear (new.txt)"'
git -C "$L" update-ref -d refs/remotes/origin/HEAD; push_main "$L"
run "$L" >/dev/null
check "local: without origin/HEAD it falls back to origin/main" '[ ! -d "$L-feat-unpushed" ]'

# --- ADR 0075: a merged PR whose HEAD moved on, Orca first, reports without deleting, leftovers, stale Orca entries
mkwt "$R" feat-after; merged feat-after "$(head_of "$R-feat-after")" 71
mkwt "$R" feat-own; merged feat-own "$(head_of "$R-feat-own")" 72
for b in feat-after feat-own; do git -C "$R" merge -q --squash "$b" >/dev/null 2>&1; git -C "$R" commit -q --allow-empty -m "squash $b"; done
push_main "$R"
for b in feat-after feat-own; do git -C "$R-$b" merge -q --no-edit main >/dev/null 2>&1; done
git -C "$R-feat-own" commit -q --allow-empty -m "own work after the merge"
git -C "$R" worktree add -q --detach "$R-verif-old" origin/main
gd="$(git -C "$R-verif-old" rev-parse --absolute-git-dir)"; touch -d '2 days ago' "$gd/HEAD" "$gd/index" "$gd/logs/HEAD"
git -C "$R" worktree add -q --detach "$R-verif-new" origin/main
mkdir -p "$R-old/.next/cache" "$R-keep/.next"; echo c >"$R-old/.next/cache/x"; echo n >"$R-keep/notas.txt"
printf '{"ok":true,"result":{"worktrees":[{"path":"%s","isMainWorktree":true},{"path":"%s"},{"path":"%s"},{"path":"%s"}]}}\n' \
  "$R" "$R-gone" "$W/other-gone" "$R-verif-new" >"$FAKE_ORCA_LIST"
: >"$FAKE_ORCA_LOG"
out="$(bash "$HOOK" --cwd "$R")"
check "merged PR with the base merged on top (squash): deleted" '[ ! -d "$R-feat-after" ] && ! has_branch "$R" feat-after && grep -q "borré .*feat-after.*PR #71" <<<"$out"'
check "merged PR with an own commit after it: kept" '[ -d "$R-feat-own" ] && has_branch "$R" feat-own'
check "Orca is asked to remove it first" 'grep -q "worktree rm --worktree path:${R/#$W/$WG}-feat-after" "$FAKE_ORCA_LOG"'
check "a detached worktree with nothing of its own, 24 h idle: reported, not deleted" '[ -d "$R-verif-old" ] && grep -q "verif-old (sin rama) no tiene nada fuera de origin/main y lleva 24 h sin uso" <<<"$out"'
check "the same, but fresh: neither deleted nor reported" '[ -d "$R-verif-new" ] && ! grep -q verif-new <<<"$out"'
check "a leftover folder with only caches: deleted" '[ ! -e "$R-old" ] && grep -q "borré .*repo-a-old (ya no era worktree" <<<"$out"'
check "a leftover folder with a file of its own: kept" '[ -f "$R-keep/notas.txt" ] && ! grep -q "repo-a-keep" <<<"$out"'
check "a stale Orca entry of this repo: removed from Orca" 'grep -q "worktree rm --worktree path:$R-gone" "$FAKE_ORCA_LOG" && grep -q "quité de Orca .*repo-a-gone" <<<"$out"'
check "an Orca entry of another folder, or one that exists: not touched" '! grep -q "path:$W/other-gone" "$FAKE_ORCA_LOG" && ! grep -q "path:$R-verif-new" "$FAKE_ORCA_LOG"'
out="$(bash "$HOOK" --cwd "$R" --dry-run)"
check "--dry-run only lists leftovers and stale entries" '[ -f "$R-keep/notas.txt" ] && ! grep -qE "^worktree-cleanup: (borré|quité)" <<<"$out"'
mkdir -p "$R-run/.next"; (cd "$R-run" && exec sleep 30) & busy=$!
sleep 0.3
out="$(bash "$HOOK" --cwd "$R")"
check "a leftover folder with only caches but a live process inside: kept and reported" '[ -d "$R-run" ] && grep -q "no borré .*repo-a-run (solo caché): tiene procesos" <<<"$out"'
kill $busy 2>/dev/null; wait $busy 2>/dev/null
rm -rf "$R-keep" "$R-run"; git -C "$R" worktree remove "$R-verif-old"; git -C "$R" worktree remove "$R-verif-new"; echo '{}' >"$FAKE_ORCA_LIST"

# --- a worktree whose folder lost its .git stays "prunable": pruned, and the empty folder deleted
mkwt "$R" feat-lost; rm -f "$R-feat-lost/.git"
out="$(bash "$HOOK" --cwd "$R" --dry-run)"
check "prunable: --dry-run only says it would prune" 'git -C "$R" worktree list --porcelain | grep -q "^prunable" && [ -d "$R-feat-lost" ] && grep -q "correría git worktree prune" <<<"$out"'
out="$(bash "$HOOK" --cwd "$R")"
check "prunable: pruned and its empty folder deleted" '! git -C "$R" worktree list --porcelain | grep -q "^prunable" && [ ! -e "$R-feat-lost" ] && grep -q "borré .*feat-lost (carpeta vacía" <<<"$out"'

# --- ADR 0087: a delete that stopped halfway is finished when nothing in it is only there
H="$W/r4/repo-h"; mkrepo "$H"; mkdir -p "$H/src"; echo uno >"$H/src/a.ts"; echo dos >"$H/b.ts"
git -C "$H" add -A; git -C "$H" commit -q -m files; push_main "$H"; echo CLAVE=1 >"$H/.env"
half() { mkwt "$H" "$1"; merged "$1" "$(head_of "$H-$1")" "$2"; rm "$H-$1/b.ts"; mkdir -p "$H-$1/node_modules/x"; echo m >"$H-$1/node_modules/x/i.js"; cp "$H/.env" "$H-$1/"; }
half medias 81; half propio 82; echo nota >"$H-propio/notas.txt"; half editado 83; echo tres >"$H-editado/src/a.ts"
for d in resto resto-crlf resto-propio resto-vivo; do mkdir -p "$H-$d/src" "$H-$d/node_modules"; echo uno >"$H-$d/src/a.ts"; cp "$H/.env" "$H-$d/"; done
printf 'uno\r\n' >"$H-resto-crlf/src/a.ts"; git -C "$H" config core.autocrlf true; echo CLAVE=2 >"$H-resto-propio/.env"
if [ $win -eq 1 ]; then (cd "$H-resto-vivo" && exec ping.exe -n 60 127.0.0.1 >/dev/null) & else (cd "$H-resto-vivo" && exec sleep 60) & fi
busy=$!; sleep 0.5
out="$(bash "$HOOK" --cwd "$H" --dry-run)"
check "half: --dry-run deletes nothing" '[ -d "$H-medias" ] && [ -d "$H-resto" ] && grep -q "borraría .*repo-h-medias (rama medias, PR #81 mergeado, borrado a medias)" <<<"$out"'
out="$(bash "$HOOK" --cwd "$H")"
check "half: a merged worktree with only deleted files is finished" '[ ! -e "$H-medias" ] && ! has_branch "$H" medias && grep -q "borré .*repo-h-medias" <<<"$out"'
check "half: one with a file of its own, or an edited one, is kept and reported" '[ -f "$H-propio/notas.txt" ] && [ -f "$H-editado/src/a.ts" ] && has_branch "$H" propio && [ "$(grep -c "no borré .*\(propio\|editado\) .*sin commitear" <<<"$out")" = 2 ]'
check "leftover: a folder whose files are all in the base, or like the main .env, is deleted" '[ ! -e "$H-resto" ] && grep -q "borré .*repo-h-resto (ya no era worktree, todo lo que tiene ya está en origin/main)" <<<"$out"'
check "leftover: the same with Windows line endings" '[ ! -e "$H-resto-crlf" ]'
check "leftover: one with a different .env is kept and reported" '[ -f "$H-resto-propio/.env" ] && grep -q "no borré .*repo-h-resto-propio: .*(.env)" <<<"$out"'
check "leftover: one in use is kept whole, with its name" '[ -f "$H-resto-vivo/src/a.ts" ] && grep -q "no borré .*repo-h-resto-vivo .*tiene procesos" <<<"$out" && ! ls -d "$H"-*.en-uso-* 2>/dev/null'
if [ $win -eq 1 ]; then taskkill //F //PID "$(cat /proc/$busy/winpid)" >/dev/null 2>&1; fi; kill $busy 2>/dev/null; wait $busy 2>/dev/null

# --- orphan branches: no worktree, no commits outside the base, no origin/<b>, reflog untouched for 24 h (ADR 0079)
O="$W/r3/repo-o"; mkrepo "$O"
old() { touch -d '2 days ago' "$O/.git/logs/refs/heads/$1"; }
git -C "$O" branch orphan-old; old orphan-old
git -C "$O" branch orphan-new
git -C "$O" branch own-work; git -C "$O" checkout -q own-work; git -C "$O" commit -q --allow-empty -m own; git -C "$O" checkout -q main; old own-work
git -C "$O" branch pushed; git -C "$O" update-ref refs/remotes/origin/pushed "$(head_of "$O")"; old pushed
git -C "$O" worktree add -q -b in-wt "$O-in-wt"; old in-wt
git -C "$O" branch dev; old dev
git -C "$O" branch LorenGrz/vacia; old LorenGrz/vacia
git -C "$O" worktree add -q -b reset-work "$O-reset"; git -C "$O-reset" commit -q --allow-empty -m precious
git -C "$O-reset" reset -q --hard main; git -C "$O" worktree remove "$O-reset"; old reset-work
git -C "$O" branch v1; git -C "$O" tag v1; old v1
out="$(bash "$HOOK" --cwd "$O" --dry-run)"
check "orphan: --dry-run lists an old empty branch and keeps it" 'has_branch "$O" orphan-old && grep -q "borraría la rama orphan-old" <<<"$out"'
out="$(bash "$HOOK" --cwd "$O")"
check "orphan: an old empty branch with no worktree is deleted and reported" '! has_branch "$O" orphan-old && grep -q "^worktree-cleanup: borré la rama orphan-old (sin commits propios ni worktree)" <<<"$out"'
check "orphan: a branch created today is kept" 'has_branch "$O" orphan-new'
check "orphan: a branch with a commit of its own is kept" 'has_branch "$O" own-work'
check "orphan: a branch with origin/<b> is kept" 'has_branch "$O" pushed'
check "orphan: a branch checked out in a worktree is kept" 'has_branch "$O" in-wt && [ -d "$O-in-wt" ]'
check "orphan: base names are never deleted" 'has_branch "$O" dev'
check "orphan: a name with a slash (Orca's LorenGrz/<name>) is deleted" '! has_branch "$O" LorenGrz/vacia'
check "orphan: work reset away that only the reflog keeps is not deleted" 'has_branch "$O" reset-work'
check "orphan: a branch named like a tag is still handled" '! has_branch "$O" v1'

# --- no gh: silent, exit 0 (PATH with only the tools the hook needs)
mkdir -p "$W/nogh"
tools="bash git jq sed grep head cat timeout dirname basename"
# Windows: worktree-frenar.sh lists processes through PowerShell; jq is jq.exe -b (the install.sh shim looks it up
# on a PATH this test replaces)
[ $win -eq 0 ] || tools="${tools/ jq / } cut sort tr mv sleep powershell.exe"
if [ $win -eq 1 ]; then
  printf '#!/bin/sh\nexec "%s" -b "$@"\n' "$(command -v jq.exe)" >"$W/nogh/jq"; chmod +x "$W/nogh/jq"
fi
for c in $tools; do
  if [ $win -eq 0 ]; then ln -sf "$(command -v "$c")" "$W/nogh/$c"
  # Git Bash: ln -s copies, and a copied MSYS .exe does not start away from its DLLs; a wrapper does
  else printf '#!/bin/sh\nexec "%s" "$@"\n' "$(command -v "$c")" >"$W/nogh/$c"; chmod +x "$W/nogh/$c"; fi
done
mkwt "$R" feat-nogh; merged feat-nogh "$(head_of "$R-feat-nogh")" 61
out="$(jq -n --arg c "$R" '{cwd:$c}' | PATH="$W/nogh" bash "$HOOK"; echo "rc=$?")"
check "without gh it exits 0 with no output and deletes nothing" '[ "$out" = "rc=0" ] && [ -d "$R-feat-nogh" ]'
mkwt "$L" feat-lnogh; mergein "$L" feat-lnogh; push_main "$L"
out="$(jq -n --arg c "$L" '{cwd:$c}' | PATH="$W/nogh" bash "$HOOK" | jq -r .hookSpecificOutput.additionalContext)"
check "without gh a local --no-ff merge is still cleaned" '[ ! -d "$L-feat-lnogh" ] && grep -q "feat-lnogh.*mergeada en origin/main" <<<"$out"'

# --- gh failing (no network): silent, nothing deleted
cat >"$W/bin/gh" <<'GH'
#!/usr/bin/env bash
exit 1
GH
out="$(run "$R"; echo "rc=$?")"
check "a failing gh exits 0 with no output and deletes nothing" '[ "$out" = "rc=0" ] && [ -d "$R-feat-nogh" ]'

# --- not a git repo and not a workspace: silent
mkdir -p "$W/empty"
check "outside any repo it is silent" '[ "$(run "$W/empty"; echo "rc=$?")" = "rc=0" ]'
check "bash -n passes" 'bash -n "$HOOK"'
check "settings.base.json wires the hook in SessionStart" 'jq -e ".hooks.SessionStart[].hooks[].command | select(test(\"worktree-cleanup.sh\"))" "$HUB/config/settings.base.json" >/dev/null'

echo "$pass passed, $failn failed"
[ "$failn" -eq 0 ]
