#!/usr/bin/env bash
# SessionStart: delete the linked git worktrees whose branch is already merged (ADR 0030, 0053).
# Merged means either of:
#   - a merged PR on GitHub whose head is exactly the worktree's HEAD (squash merges leave the branch
#     unmerged for git, so PR repos are read from GitHub);
#   - no PR: the HEAD is in origin/<default> but off its first-parent chain, i.e. it came in through a
#     --no-ff merge that was pushed (the personal-repo flow). A fresh branch with no commits of its own sits
#     on that chain, so it is never taken; a fast-forward merge is not detected either (kept, the safe side).
#   - a merged PR whose head differs, when the worktree has nothing outside the PR's base (a base merged in after
#     the PR merged, or the branch left at the merge commit; worktree-sin-nada-propio.sh, ADR 0075).
# A worktree is removed only when it is clean, so nothing uncommitted is lost. No fetch: a stale origin ref
# only delays the cleanup. Never breaks the session: any failure exits 0 in silence, ~10 s budget.
# Also (ADR 0075): Orca removes it first, so its list stays clean; a worktree with no merged PR, or detached, that
# has nothing outside the base and saw no use in 24 h is only reported; a sibling folder <repo>-* that is no longer
# a worktree and holds only build caches is deleted; an Orca entry <repo>-* whose folder is gone is removed.
# Also (ADR 0079): a local branch with no worktree, no commits outside the base, no origin/<branch> and a reflog
# untouched for 24 h is deleted (left behind when a worktree with no commits is removed by hand).
# Also (ADR 0087): what a half-done delete left behind is finished: a merged worktree whose only changes are deleted
# files, or a folder <repo>-* that is no longer a worktree, when every file left in it is in the base's history, is the
# same as the main worktree's copy (.env) or is a build cache. One with anything else is kept and reported.
# Also: a merged worktree kept for uncommitted changes is reported; a worktree whose folder lost its .git
# (prunable) is pruned, and the empty folder it leaves is deleted.
#
# Usage (hook): reads the SessionStart JSON on stdin (`cwd`), prints additionalContext when it deleted something.
#   worktree-cleanup.sh --cwd <dir> [--dry-run]   manual run: plain-text summary; --dry-run only lists.
set -uo pipefail

win=0; case "${OSTYPE:-}" in msys* | cygwin*) win=1 ;; esac  # Git Bash; $OSTYPE needs no PATH
# seconds for the whole run. Windows: 30, every process spawn is slow there and worktree-frenar.sh asks
# PowerShell for the process list (~2 s a worktree); still under the 60 s hook timeout (ADR 0080).
BUDGET=10; [ "$win" -eq 0 ] || BUDGET=30
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CALL_MAX=5  # seconds for one gh call
ORCA="${WORKTREE_CLEANUP_ORCA:-orca}"  # the tests point it at a fake
CACHES='.next node_modules .turbo'    # a leftover folder with only these is deleted

manual=0; dry=0; cwd=""
while [ $# -gt 0 ]; do
  case "$1" in
    --cwd) manual=1; cwd="${2:-}"; shift; [ $# -gt 0 ] && shift ;;
    --dry-run) dry=1; shift ;;
    *) shift ;;
  esac
done

deadline=$((SECONDS + BUDGET))
lines=()
have_gh=0

say_note() { [ "$manual" -eq 1 ] && echo "worktree-cleanup: $1"; return 0; }

left() { echo $((deadline - SECONDS)); }

# gh_merged <owner/repo> <branch> -> JSON array on stdout (empty on any failure or timeout). Without color:
# CLICOLOR_FORCE=1 reaches the hooks from Claude Code's environment, gh then prints ANSI codes and jq cannot read
# them (ADR 0075).
gh_merged() {
  local -x NO_COLOR=1 CLICOLOR_FORCE=0; unset GH_FORCE_TTY
  local t; t="$(left)"; [ "$t" -gt 0 ] || return 1
  [ "$t" -le "$CALL_MAX" ] || t="$CALL_MAX"
  if command -v timeout >/dev/null 2>&1; then
    timeout "$t" gh pr list --repo "$1" --head "$2" --state merged --json number,headRefOid,baseRefName --limit 1
  else
    gh pr list --repo "$1" --head "$2" --state merged --json number,headRefOid,baseRefName --limit 1
  fi
}

# orca_call <args...>: the Orca CLI within the budget; fails when it is missing, slow or refuses
orca_call() {
  local t; t="$(left)"; [ "$t" -gt 0 ] || return 1
  [ "$t" -le "$CALL_MAX" ] || t="$CALL_MAX"
  command -v "$ORCA" >/dev/null 2>&1 || return 1
  timeout "$t" "$ORCA" "$@"
}

# idle_24h <worktree>: no checkout, commit or index change in 24 h (the mtimes of its git dir's HEAD, index, log)
idle_24h() {
  local gd; gd="$(git -C "$1" rev-parse --absolute-git-dir 2>/dev/null)" || return 1
  local recent; recent="$(find "$gd/HEAD" "$gd/index" "$gd/logs/HEAD" -maxdepth 0 -mmin -1440 2>/dev/null)" || return 1
  [ -z "$recent" ]
}

# runs_inside <dir>: some process has its cwd there. A live `next dev` leaves exactly a folder with only .next
# (ADR 0065). Without /proc (macOS) it answers yes, so nothing is deleted. On Windows /proc only shows MSYS processes:
# worktree-frenar.sh also looks at the native ones and at whether the folder can be renamed (ADR 0087).
runs_inside() {
  [ -d /proc/self ] || return 0
  if [ "$win" -eq 1 ]; then ! bash "$HERE/worktree-frenar.sh" --listar "$1" >/dev/null 2>&1; return; fi
  local p c
  for p in /proc/[0-9]*; do
    c="$(readlink "$p/cwd" 2>/dev/null)" || continue
    case "$c" in "$1" | "$1"/*) return 0 ;; esac
  done
  return 1
}

# pushed_base <repo> -> the pushed default branch: origin/HEAD, else origin/main or origin/master (empty if none)
pushed_base() {
  local b
  git -C "$1" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null && return
  for b in main master; do
    git -C "$1" show-ref --verify --quiet "refs/remotes/origin/$b" && { echo "origin/$b"; return; }
  done
}

# load_known <main-worktree> <base>: the objects of the base's history in $known, once per repo (~2 s in a big one)
load_known() {
  [ "$known_of" = "$1 $2" ] && return
  known=""; known_of="$1 $2"
  [ -z "$2" ] || known="$(git -C "$1" rev-list --objects "$2" 2>/dev/null | cut -c1-40)"
}

# own_files <main-worktree> <dir>: the files of <dir>, outside build caches and its .git, whose content is not in
# the base's history nor in the same path of the main worktree; the first line is how many files it looked at. Fails when
# it cannot tell (a broken link, no base): the caller keeps the folder. Hashed with and without git's line-ending
# conversion, because a checkout may have either. Needs load_known first.
own_files() {
  local main="$1" d="$2" c files filtered raw f prune=(-path "$2/.git" -o)
  for c in $CACHES; do prune+=(-path "$d/$c" -o); done
  files="$(find "$d" \( "${prune[@]}" -false \) -prune -o ! -type d -print 2>/dev/null)" || return 1
  [ -n "$files" ] || { echo 0; return 0; }
  filtered="$(git -C "$main" hash-object --stdin-paths <<<"$files" 2>/dev/null)" || return 1
  raw="$(git -C "$main" hash-object --no-filters --stdin-paths <<<"$files" 2>/dev/null)" || return 1
  wc -l <<<"$files" | tr -d ' '
  [ -n "$known" ] || return 1
  while IFS= read -r f; do
    [ -n "$f" ] && ! cmp -s "$f" "$main/${f#"$d"/}" && printf '%s\n' "${f#"$d"/}"
  done < <(awk -F'\t' 'NR == FNR { ok[$1] = 1; next } !($1 in ok) && !($2 in ok) { print $3 }' \
    <(printf '%s\n' "$known") <(paste <(printf '%s\n' "$filtered") <(printf '%s\n' "$raw") <(printf '%s\n' "$files")))
  return 0
}

# half_deleted <main-worktree> <worktree> <base> <status>: a delete that stopped halfway, with nothing to lose
half_deleted() {
  grep -q '^.D' <<<"$4" || return 1
  grep -qvE '^( D|D |\?\?) ' <<<"$4" && return 1
  load_known "$1" "$3"
  local own; own="$(own_files "$1" "$2")" && [ "$(wc -l <<<"$own")" -eq 1 ]
}

# leftovers <main-worktree>: sibling folders <repo>-* that are no longer worktrees and hold nothing of their own
leftovers() {
  local main="$1" d base own total what
  base="$(pushed_base "$main")"
  local registered; registered="$(git -C "$main" worktree list --porcelain 2>/dev/null | sed -n 's/^worktree //p')"
  for d in "$main"-*/; do
    d="${d%/}"
    [ -d "$d" ] && [ ! -L "$d" ] && [ ! -e "$d/.git" ] || continue
    grep -qxF "$d" <<<"$registered" && continue
    case "$cwd_real/" in "$d"/*) continue ;; esac
    # Vacía (lo que queda de un worktree borrado a medias): rmdir falla solo si algo la usa, también en Windows.
    if [ -z "$(ls -A "$d" 2>/dev/null)" ]; then
      if [ "$dry" -eq 1 ]; then lines+=("worktree-cleanup (dry-run): borraría $d (carpeta vacía)"); continue; fi
      rmdir "$d" 2>/dev/null && lines+=("worktree-cleanup: borré $d (carpeta vacía, ya no era worktree)")
      continue
    fi
    [ "$(left)" -gt 0 ] || return 0
    # si no se puede saber qué hay adentro, no se borra
    load_known "$main" "$base"
    own="$(own_files "$main" "$d")" || continue
    total="$(head -n1 <<<"$own")"; own="$(tail -n +2 <<<"$own")"
    if [ -n "$own" ]; then
      # Con algún archivo del repo es un resto de worktree y se avisa; si no, es una carpeta ajena y no se nombra.
      [ "$(wc -l <<<"$own")" -lt "$total" ] &&
        lines+=("worktree-cleanup: no borré $d: ya no es worktree y tiene archivos que no están en $base ($(head -n3 <<<"$own" | paste -sd ' ' -))")
      continue
    fi
    what="solo caché"; [ "$total" -eq 0 ] || what="todo lo que tiene ya está en $base"
    if runs_inside "$d"; then lines+=("worktree-cleanup: no borré $d ($what): tiene procesos corriendo"); continue; fi
    if [ "$dry" -eq 1 ]; then lines+=("worktree-cleanup (dry-run): borraría $d (ya no es worktree, $what)"); continue; fi
    rm -rf "$d" && lines+=("worktree-cleanup: borré $d (ya no era worktree, $what)")
  done
}

# orca_stale <prefix...>: Orca entries under <main>-* whose folder no longer exists
orca_stale() {
  [ "$#" -gt 0 ] || return 0
  local json p pre cmp
  json="$(orca_call worktree list --json 2>/dev/null)" || return 0
  while IFS= read -r p; do
    [ -n "$p" ] && [ ! -e "$p" ] || continue
    # Windows: Orca may list C:\x, C:/x or /c/x; the prefixes come from git as C:/x (ADR 0080)
    cmp="$p"; [ "$win" -eq 0 ] || cmp="$(cygpath -m "$p" 2>/dev/null || printf '%s' "$p")"
    for pre in "$@"; do
      case "$cmp" in "$pre"*) ;; *) continue ;; esac
      if [ "$dry" -eq 1 ]; then lines+=("worktree-cleanup (dry-run): quitaría de Orca $p (la carpeta ya no existe)"); break; fi
      orca_call worktree rm --worktree "path:$p" --json >/dev/null 2>&1 &&
        lines+=("worktree-cleanup: quité de Orca $p (la carpeta ya no existía)")
      break
    done
  done < <(jq -r '.result.worktrees[]? | select(.isMainWorktree | not) | .path // empty' <<<"$json" 2>/dev/null)
}

# Process the linked worktrees of one repo (any of its worktrees as $1).
clean_repo() {
  local any="$1" main="" path="" branch="" line
  local slug="" url="" base="" firstparent=""
  url="$(git -C "$any" remote get-url origin 2>/dev/null)" || url=""
  [ "$have_gh" -eq 1 ] && slug="$(printf '%s' "$url" | sed -nE 's#^.*github\.com[:/]+([^/]+/[^/]+)$#\1#p' | sed -E 's#\.git$##')"
  base="$(pushed_base "$any")"
  [ -n "$base" ] && firstparent="$(git -C "$any" rev-list --first-parent "$base" 2>/dev/null)"
  [ -n "$slug" ] || [ -n "$firstparent" ] || return 0

  local porcelain; porcelain="$(git -C "$any" worktree list --porcelain 2>/dev/null)" || return 0
  main="$(printf '%s\n' "$porcelain" | sed -n '1s/^worktree //p')"
  [ -n "$main" ] || return 0
  prefixes+=("$main-")
  # Un worktree cuya carpeta perdió su .git queda «prunable» para siempre: git lo olvida y leftovers borra la carpeta.
  if grep -q '^prunable' <<<"$porcelain"; then
    if [ "$dry" -eq 1 ]; then
      lines+=("worktree-cleanup (dry-run): correría git worktree prune en $main (worktrees que perdieron su .git)")
    elif git -C "$main" worktree prune >/dev/null 2>&1; then
      porcelain="$(git -C "$any" worktree list --porcelain 2>/dev/null)" || return 0
    fi
  fi

  # one record per blank-line-separated block; the first block is the main worktree
  local -a recs=()
  local block=""
  while IFS= read -r line || [ -n "$line" ]; do
    if [ -z "$line" ]; then [ -n "$block" ] && recs+=("$block"); block=""; else block="$block$line"$'\n'; fi
  done <<<"$porcelain"
  [ -n "$block" ] && recs+=("$block")

  local rec i=0
  for rec in "${recs[@]}"; do
    i=$((i + 1)); [ "$i" -gt 1 ] || continue
    [ "$(left)" -gt 0 ] || return 0
    path="$(printf '%s' "$rec" | sed -n 's/^worktree //p' | head -n1)"
    branch="$(printf '%s' "$rec" | sed -n 's#^branch refs/heads/##p' | head -n1)"
    printf '%s' "$rec" | grep -qE '^(locked|prunable|bare)' && continue
    [ -n "$path" ] && [ -d "$path" ] || continue
    case "$branch" in main|master|dev|develop) continue ;; esac
    # never the worktree that holds the session
    case "$cwd_real/" in "$path"/*) continue ;; esac
    # a. dirty: not touched (if it is merged, it is reported below)
    local json num oid mbase head reason="" dirty half=0
    dirty="$(git -C "$path" status --porcelain 2>/dev/null)"
    head="$(git -C "$path" rev-parse HEAD 2>/dev/null)" || continue
    # b. merged PR whose head is what is checked out here, or with nothing outside the PR's base (ADR 0075)
    if [ -n "$branch" ] && [ -n "$slug" ] && json="$(gh_merged "$slug" "$branch" 2>/dev/null)"; then
      IFS=$'\t' read -r num oid mbase <<<"$(jq -r '.[0] // empty | [.number, .headRefOid, (.baseRefName // "")] | @tsv' <<<"$json" 2>/dev/null)"
      if [ -n "$num" ] && { [ "$head" = "$oid" ] ||
           { [ -n "$mbase" ] && bash "$HERE/worktree-sin-nada-propio.sh" "$path" "origin/$mbase" "$oid"; }; }; then
        reason="PR #$num mergeado"
      fi
    fi
    # c. no PR: pushed --no-ff merge (in the base, off its first-parent chain)
    if [ -z "$reason" ] && [ -n "$branch" ] && [ -n "$firstparent" ] \
      && git -C "$path" merge-base --is-ancestor "$head" "$base" 2>/dev/null \
      && ! grep -qxF "$head" <<<"$firstparent"; then
      reason="mergeada en $base"
    fi
    [ -n "$dirty" ] && [ -n "$reason" ] && half_deleted "$main" "$path" "$base" "$dirty" && { half=1; dirty=""; reason+=", borrado a medias"; }
    if [ -n "$dirty" ]; then
      # Mergeado pero con cambios: no se pierde nada sin avisar; se nombran hasta 3 archivos (p. ej. el AGENTS.md de next dev).
      [ -n "$reason" ] && lines+=("worktree-cleanup: no borré $path (rama $branch, $reason): tiene cambios sin commitear ($(printf '%s\n' "$dirty" | cut -c4- | head -n3 | paste -sd ' ' -))")
      continue
    fi
    if [ -z "$reason" ]; then
      # Sin PR mergeado (o sin rama): solo se avisa, Loren decide si terminó (ADR 0075).
      [ -n "$base" ] && bash "$HERE/worktree-sin-nada-propio.sh" "$path" "$base" && idle_24h "$path" &&
        lines+=("worktree-cleanup: $path (${branch:-sin rama}) no tiene nada fuera de $base y lleva 24 h sin uso; si terminó: $ORCA worktree rm --worktree path:$path")
      continue
    fi
    # d. remove (no --force: git refuses when it is not safe); -D because a squash merge leaves the branch "unmerged"
    if [ "$dry" -eq 1 ]; then
      lines+=("worktree-cleanup (dry-run): borraría $path (rama $branch, $reason)")
      continue
    fi
    # Con algo corriendo adentro no se borra: un dev server vivo deja la carpeta a medias, y este hook no mata
    # procesos por su cuenta (puede ser una sesión abierta ahí). ADR 0065.
    if ! bash "$HERE/worktree-frenar.sh" --listar "$path" >/dev/null 2>&1; then
      lines+=("worktree-cleanup: no borré $path (rama $branch, $reason): tiene procesos corriendo")
      continue
    fi
    # Orca primero, así no queda en su lista; sin Orca (o si no lo maneja), git. La rama se borra aparte: el
    # --delete-branch de Orca conserva la que no puede probar mergeada (squash) y falla al reintentar.
    # A medias, git lo ve con cambios: ahí sí --force, que half_deleted ya comprobó que no pierde nada.
    if [ "$half" -eq 1 ]; then
      git -C "$main" worktree remove --force "$path" >/dev/null 2>&1 || rm -rf "$path"
      [ ! -e "$path" ] || continue
    else
      orca_call worktree rm --worktree "path:$path" --json >/dev/null 2>&1 ||
        git -C "$main" worktree remove "$path" >/dev/null 2>&1 || continue
    fi
    git -C "$main" worktree prune >/dev/null 2>&1
    [ -n "$branch" ] && git -C "$main" branch -D "$branch" >/dev/null 2>&1
    lines+=("worktree-cleanup: borré $path (rama $branch, $reason)")
  done

  # Ramas huérfanas (ADR 0079): sin worktree, sin commits fuera de la base, sin origin/<rama> y con el reflog quieto
  # 24 h. Su punta y todo su reflog ya están en la base (un reset deja trabajo solo en el reflog), así que borrarlas
  # no pierde nada; quedan cuando un worktree se borra a mano.
  [ -n "$base" ] || return 0
  local gcd used b
  gcd="$(git -C "$main" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || return 0
  used="$(git -C "$main" worktree list --porcelain 2>/dev/null | sed -n 's#^branch refs/heads/##p')"
  while IFS= read -r b; do
    [ "$(left)" -gt 0 ] || return 0
    case "$b" in ''|main|master|dev|develop) continue ;; esac
    grep -qxF "$b" <<<"$used" && continue
    git -C "$main" show-ref --verify --quiet "refs/remotes/origin/$b" && continue
    [ -f "$gcd/logs/refs/heads/$b" ] && [ -z "$(find "$gcd/logs/refs/heads/$b" -maxdepth 0 -mmin -1440 2>/dev/null)" ] || continue
    local logged; logged="$(git -C "$main" reflog show --format=%H "refs/heads/$b" 2>/dev/null)" || continue
    # shellcheck disable=SC2086  # one oid per word
    [ "$(git -C "$main" rev-list --count "refs/heads/$b" $logged --not "$base" 2>/dev/null)" = 0 ] || continue
    if [ "$dry" -eq 1 ]; then lines+=("worktree-cleanup (dry-run): borraría la rama $b (sin commits propios ni worktree)"); continue; fi
    git -C "$main" branch -D "$b" >/dev/null 2>&1 && lines+=("worktree-cleanup: borré la rama $b (sin commits propios ni worktree)")
  done < <(git -C "$main" for-each-ref --format='%(refname:lstrip=2)' refs/heads/)
  return 0
}

main() {
  command -v git >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || return 0
  # without gh only the local-merge check runs
  if command -v gh >/dev/null 2>&1; then have_gh=1; else say_note "gh no está disponible: solo merges locales"; fi

  if [ "$manual" -eq 0 ] && [ ! -t 0 ]; then
    cwd="$(jq -r '.cwd // empty' 2>/dev/null || true)"
  fi
  [ -n "$cwd" ] && [ -d "$cwd" ] || { [ "$manual" -eq 1 ] && [ -n "$cwd" ] && return 0; cwd="$PWD"; }
  # On Windows as git writes paths (C:/x/y, `pwd -W`), not /c/x/y: compared with `git worktree list`, a /c/ path
  # never matched and the worktree holding the session was not protected (ADR 0080).
  local pwd_flag=-P; [ "$win" -eq 0 ] || pwd_flag=-W
  cwd_real="$(cd "$cwd" 2>/dev/null && pwd $pwd_flag)" || return 0

  if git -C "$cwd_real" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    clean_repo "$cwd_real"
    [ "${#prefixes[@]}" -gt 0 ] && leftovers "${prefixes[0]%-}"
  else
    # a folder that groups repos: each direct child with its own .git directory (dedup by main worktree)
    local d seen=$'\n' mainwt
    for d in "$cwd_real"/*/; do
      [ -d "${d}.git" ] || continue
      mainwt="$(git -C "$d" worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
      case "$seen" in *$'\n'"$mainwt"$'\n'*) continue ;; esac
      seen="$seen$mainwt"$'\n'
      clean_repo "${d%/}"
    done
    local pre; for pre in "${prefixes[@]}"; do leftovers "${pre%-}"; done
  fi
  orca_stale "${prefixes[@]}"
  return 0
}

cwd_real=""
prefixes=()
known=""; known_of=""  # load_known
main 2>/dev/null || true

if [ "${#lines[@]}" -gt 0 ]; then
  msg="$(printf '%s\n' "${lines[@]}")"
  if [ "$manual" -eq 1 ] || [ "$dry" -eq 1 ]; then
    printf '%s\n' "$msg"
  else
    jq -n --arg c "$msg" '{hookSpecificOutput:{hookEventName:"SessionStart",additionalContext:$c}}' 2>/dev/null
  fi
elif [ "$manual" -eq 1 ] || [ "$dry" -eq 1 ]; then
  echo "worktree-cleanup: nada que borrar"
fi
exit 0
