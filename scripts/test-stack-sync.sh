#!/usr/bin/env bash
# test-stack-sync.sh - offline checks for scripts/stack-sync.sh (ADR 0032, 0045): temp repos, a fake gh and a fake
# orca. Covers: base merged (merge trunk, push, retarget), base with new commits, trunk conflict (also with GitHub's
# mergeable still UNKNOWN), untracked files ignored, a local commit not pushed is left alone, dirty worktree, worktree
# not at the PR head, a conflict opens one Claude in its worktree once, merged PRs lose worktree and branch (not when
# stacked; with pnpm's untracked files too; another untracked file keeps it and is notified once), --precheck (ETag: syncs only when something changed, always exits 1),
# agents (ADR 0050, 0083): one per worktree at a time, no cap per day, Sonnet first and Opus after;
# and reviews (ADR 0047): someone else's review opens one Claude in that worktree once, my own review does not, a PR
# with a conflict agent gets no review agent, and a PR without a worktree gets one when there is something to do (a
# review, a conflict, a red CI, its base gone) and none otherwise; if it cannot be created, notified once per review; PR comments
# (ADR 0058): someone else's comment opens one Claude once, my own or a bot's (*[bot] or a known login like
# github-actions) does not, a review by a *[bot] login still does, and with a review and a comment the newest one is
# taken, either way; agents commit and push only through stack-sync-git.sh, which needs a live busy mark of that
# worktree and refuses any other flag, branch or force (ADR 0060); and a red CI
# (ADR 0048): a failed check on the PR head opens one Claude once, a green CI does not, and a review goes first;
# a clean worktree only behind its PR head is fast-forwarded, and a PR below merged into a branch other than dev
# retargets the PR above to that branch; a live lock (mkdir, no flock) stops a run and a stale one does not.
set -uo pipefail
HUB="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SYNC="$HUB/scripts/stack-sync.sh"
# en Git Bash, la forma de ruta que usa git (C:/x): el script compara y lanza con las rutas de git (ADR 0080)
# PATH y STACK_SYNC_ROOTS se separan con «:», así que esos dos van en la forma de bash (Wu)
W="$(mktemp -d)"; Wu=$W; case "${OSTYPE:-}" in msys* | cygwin*) W="$(cygpath -m "$W")" ;; esac
[ -n "${KEEP:-}" ] || trap 'rm -rf "$W"' EXIT; echo "tmp: $W" >&2
pass=0; failn=0
check() { if eval "$2"; then pass=$((pass + 1)); echo "ok   $1"; else failn=$((failn + 1)); echo "FAIL $1"; fi; }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

# --- fake gh: answers from files in $W/gh, logs every call
mkdir -p "$W/bin" "$W/gh"
cat >"$W/bin/gh" <<'EOF'
#!/usr/bin/env bash
echo "$*" >>"$FAKE_GH/calls"
if [ "$1 $2" = "pr list" ]; then
  case " $* " in
    *" --author "*" --state merged "*) cat "$FAKE_GH/merged-mine.json" 2>/dev/null || echo '[]' ;;
    *" --author "*) cat "$FAKE_GH/open.json" ;;
    *" --state merged "*) head=$(sed -nE 's/.*--head ([^ ]+).*/\1/p' <<<"$*"); cat "$FAKE_GH/merged-$head.json" 2>/dev/null || echo '[]' ;;
    *" --base fortyone "*) echo 77 ;;   # someone else's open PR on top of fortyone
    *" --state closed "*) head=$(sed -nE 's/.*--head ([^ ]+).*/\1/p' <<<"$*"); cat "$FAKE_GH/closed-$head.json" 2>/dev/null || echo '[]' ;;
  esac
fi
# pr view <n> --json state: OPEN unless $FAKE_GH/state-<n> says otherwise (the PR merged meanwhile)
[ "$1 $2" = "pr view" ] && { cat "$FAKE_GH/state-$3" 2>/dev/null || echo OPEN; }
[ "$1 $2 $3" = "pr edit 34" ] && [ -f "$FAKE_GH/edit-34-fails" ] && exit 1
if [ "$1" = api ]; then printf 'HTTP/2.0 %s OK\r\nEtag: "e1"\r\n\r\n[]\n' "$(cat "$FAKE_GH/api-status")"; fi
exit 0
EOF
chmod +x "$W/bin/gh"
# fake orca: logs every call; `worktree rm` fails, so the script falls back to git worktree remove
cat >"$W/bin/orca" <<'EOF'
#!/usr/bin/env bash
echo "$*" >>"$FAKE_GH/orca"
[ "$1 $2" = "worktree rm" ] && exit 1
exit 0
EOF
chmod +x "$W/bin/orca"
echo 200 >"$W/gh/api-status"
export PATH="$Wu/bin:$PATH" FAKE_GH="$W/gh" STACK_SYNC_NOTIFY=0
export STACK_SYNC_STATE="$W/state" STACK_SYNC_ROOTS="$Wu/root" STACK_SYNC_OWNER=org
# never the real config (it may point STACK_SYNC_ORCA at the real Orca): only the fakes above
export XDG_CONFIG_HOME="$W/config" STACK_SYNC_ORCA="$W/bin/orca"
export CLAUDE_CONFIG_JSON="$W/claude.json"; echo '{}' >"$CLAUDE_CONFIG_JSON"   # never the real ~/.claude.json

# --- repos: bare origin "github.com/org/app", main clone on dev, one worktree per branch
git init -q --bare "$W/origin.git"
git clone -q "$W/origin.git" "$W/root/app" 2>/dev/null
R="$W/root/app"
git -C "$R" remote set-url origin "https://github.com/org/app.git"
git -C "$R" config url."$W/origin.git".insteadOf "https://github.com/org/app.git"
c() { printf '%s\n' "$3" >"$1/$2"; git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
git -C "$R" switch -q -c dev; c "$R" base.txt base; git -C "$R" push -q origin dev
branch() { git -C "$R" worktree add -q -b "$1" "$W/root/app-$1" "origin/$2" 2>/dev/null; c "$W/root/app-$1" "$1.txt" "$1"; git -C "$W/root/app-$1" push -q origin "$1"; }
git -C "$R" fetch -q
branch one dev            # PR 1 -> dev (its PR gets merged)
branch two one            # PR 2 stacked on one
branch three dev          # PR 3 -> dev
branch four three         # PR 4 stacked on three (three gets new commits)
branch five dev           # PR 5 -> dev, conflicts with dev
branch six dev            # PR 6: dirty worktree
branch seven dev          # PR 7: local commit not pushed
branch eight three        # PR 8 stacked on three, conflicts with three
branch ten dev            # PR 10: local merge commit not pushed
branch eleven dev         # PR 11: conflicts with dev, but GitHub still says UNKNOWN
branch twelve dev         # PR 12: merged, clean worktree at its head -> removed
branch thirteen dev       # PR 13: merged, only pnpm's untracked files -> removed with --force
branch fourteen dev       # PR 14: merged, another untracked file -> kept, notified once
branch fortyone dev       # PR 41: merged, clean, but someone else's open PR targets it -> kept
branch fortytwo dev       # PR 42: squash-merged, then dev merged on top and pushed -> removed
branch fortythree dev     # PR 43: merged with a merge commit, branch moved to it -> removed
branch fortyfour dev      # PR 44: squash-merged, dev merged on top, then an own commit -> kept
branch fortyfive three    # PR 45: stacked on three, merged between the PR list and the merge -> nothing merged
branch fifteen dev        # PR 15: up to date, someone else asked for changes -> review agent
branch sixteen dev        # PR 16: up to date, only my own review -> nothing
branch twentytwo dev      # PR 22: up to date, a PR comment by someone else -> review agent
branch twentythree dev    # PR 23: up to date, only my own and bots' PR comments -> nothing
branch twentyfour dev     # PR 24: up to date, an older review and a newer PR comment -> agent for the comment
branch twentyfive dev     # PR 25: up to date, a newer review and an older PR comment -> agent for the review
branch twentysix dev      # PR 26: up to date, only a review by copilot[bot] -> review agent
branch eighteen dev       # PR 18: up to date, a CI check failed -> CI agent
branch nineteen dev       # PR 19: up to date, CI green -> nothing
branch twenty dev         # PR 20: clean worktree one commit behind its PR head -> fast-forward
branch twentyseven dev    # PR 27: draft behind dev, no conflict -> dev not brought (only #3, the oldest ready PR, gets it)
branch fortysix dev       # PR 46: no worktree nor local branch, someone else's review -> worktree created, review agent
branch fortyseven dev     # PR 47: no worktree but a local branch, conflicts with dev -> worktree created, conflict agent
branch fortyeight dev     # PR 48: worktree folder deleted by hand, red CI -> worktree created, CI agent
branch fortynine dev      # PR 49: no worktree and nothing to do -> none created
branch fifty one          # PR 50: no worktree, the PR below is merged -> worktree created, retargeted to dev
branch nine dev           # PR 9: merged into three, not into dev
branch twentyone nine     # PR 21 stacked on nine -> gets origin/three, retargeted to three
branch thirtyone dev      # PR 31 -> dev, closed without merging
branch thirtytwo thirtyone  # PR 32 stacked on thirtyone -> retargeted to dev, pushed so CI runs
branch thirtythree three  # PR 33 stacked on three, closed without merging
branch thirtyfour thirtythree  # PR 34 stacked on thirtythree -> retargeted to three, not dev
# qa y main son ramas fijas: un hotfix a qa no está apilado aunque qa tenga un PR mergeado a main (el pase).
git -C "$R" switch -q -c qa origin/dev; c "$R" qa.txt qa; git -C "$R" push -q origin qa
git -C "$R" switch -q -c main origin/dev; c "$R" main.txt main; git -C "$R" push -q origin main; git -C "$R" switch -q dev
git -C "$R" fetch -q
branch twentyeight qa     # PR 28 -> qa (hotfix): never retargeted to main nor gets origin/main
git -C "$R" fetch -q
c "$W/root/app-three" shared.txt from-three; git -C "$W/root/app-three" push -q origin three
c "$W/root/app-eight" shared.txt from-eight; git -C "$W/root/app-eight" push -q origin eight
# dev moves: one is squash-merged, and dev touches five.txt so five conflicts
git -C "$R" merge -q --squash origin/one >/dev/null; git -C "$R" commit -qm "squash one"
c "$R" five.txt from-dev; git -C "$R" push -q origin dev
c "$W/root/app-five" five.txt from-five; git -C "$W/root/app-five" push -q origin five
c "$W/root/app-eleven" five.txt from-eleven; git -C "$W/root/app-eleven" push -q origin eleven
c "$W/root/app-fortyseven" five.txt from-fortyseven; git -C "$W/root/app-fortyseven" push -q origin fortyseven
echo .env >>"$R/.git/info/exclude"; echo A=1 >"$R/.env"
for b in fortysix fortyseven fortynine fifty; do git -C "$R" worktree remove "$W/root/app-$b"; done
git -C "$R" branch -q -D fortysix; rm -rf "$W/root/app-fortyeight"
echo dirty >"$W/root/app-six/six.txt"
echo lock >"$W/root/app-four/pnpm-lock.yaml"   # untracked: must not block four
echo lock >"$W/root/app-thirteen/pnpm-lock.yaml"; echo ws >"$W/root/app-thirteen/pnpm-workspace.yaml"
echo notes >"$W/root/app-fourteen/notas.txt"
# 42 y 44: squash a dev y después dev traído a la rama; 43: merge commit y la rama movida a él
o42="$(git -C "$W/root/app-fortytwo" rev-parse HEAD)"; o43="$(git -C "$W/root/app-fortythree" rev-parse HEAD)"; o44="$(git -C "$W/root/app-fortyfour" rev-parse HEAD)"
for b in fortytwo fortyfour; do git -C "$R" merge -q --squash "origin/$b" >/dev/null 2>&1; git -C "$R" commit -qm "squash $b"; done
git -C "$R" merge -q --no-ff origin/fortythree -m "Merge pull request #43"; git -C "$R" push -q origin dev
for b in fortytwo fortyfour; do git -C "$W/root/app-$b" fetch -q; git -C "$W/root/app-$b" merge -q --no-edit origin/dev; done
git -C "$W/root/app-fortytwo" push -q origin fortytwo
c "$W/root/app-fortyfour" own.txt after-merge
git -C "$W/root/app-fortythree" fetch -q; git -C "$W/root/app-fortythree" merge -q --ff-only origin/dev
echo MERGED >"$W/gh/state-45"
c "$W/root/app-seven" local.txt not-pushed
c "$W/root/app-ten" ten-merge.txt not-pushed
c "$W/root/app-twenty" twenty-2.txt pushed; git -C "$W/root/app-twenty" push -q origin twenty; git -C "$W/root/app-twenty" reset -q --hard HEAD~1
git -C "$R" fetch -q

oid() { git -C "$R" rev-parse "origin/$1"; }
row() { printf '{"number":%s,"headRefName":"%s","baseRefName":"%s","mergeable":"%s","headRefOid":"%s"}' "$1" "$2" "$3" "$4" "$(oid "$2")"; }
# ten: the PR head is the parent of the local commit
oidp() { git -C "$W/root/app-$1" rev-parse HEAD~1; }
# rowr <n> <branch> <reviews-json>: an up-to-date PR to dev, authored by me, with reviews
rowr() { printf '{"number":%s,"headRefName":"%s","baseRefName":"dev","mergeable":"MERGEABLE","headRefOid":"%s","author":{"login":"me"},"reviews":%s}' "$1" "$2" "$(oid "$2")" "$3"; }
# rowc <n> <branch> <checks-json>: an up-to-date PR to dev with CI checks and no reviews
rowc() { printf '{"number":%s,"headRefName":"%s","baseRefName":"dev","mergeable":"MERGEABLE","headRefOid":"%s","author":{"login":"me"},"reviews":[],"statusCheckRollup":%s}' "$1" "$2" "$(oid "$2")" "$3"; }
rev() { printf '{"id":"%s","author":{"login":"%s"},"state":"%s"}' "$1" "$2" "$3"; }
# rowk <n> <branch> <reviews-json> <comments-json>: like rowr, with PR comments; com <id> <author> <createdAt>
rowk() { rowr "$1" "$2" "$3" | sed "s/}\$/,\"comments\":$4}/"; }
com() { printf '{"id":"%s","author":{"login":"%s"},"createdAt":"%s"}' "$1" "$2" "$3"; }
rowp() { printf '{"number":%s,"headRefName":"%s","baseRefName":"dev","mergeable":"CONFLICTING","headRefOid":"%s"}' "$1" "$2" "$(oidp "$2")"; }
ci18='[{"name":"Lint, tests y build","conclusion":"FAILURE"},{"name":"schema","conclusion":"SUCCESS"}]'
write_open() {
# five conflicts and also has a review: the conflict agent owns it. 17 has a review but no local worktree.
five_rev="$(row 5 five dev CONFLICTING | sed "s/}\$/,\"author\":{\"login\":\"me\"},\"reviews\":[$(rev R5 ana CHANGES_REQUESTED)]}/")"
printf '[%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s]\n' "$(row 32 thirtytwo thirtyone MERGEABLE)" "$(row 34 thirtyfour thirtythree MERGEABLE)" "$(row 2 two one MERGEABLE)" "$(row 3 three dev MERGEABLE)" "$(row 4 four three MERGEABLE | sed 's/}$/,"statusCheckRollup":[{"name":"Camino dev → qa → main","conclusion":"FAILURE"}]}/')" \
  "$five_rev" "$(row 6 six dev MERGEABLE)" "$(row 7 seven dev MERGEABLE)" "$(row 8 eight three MERGEABLE)" \
  "$(rowp 10 ten)" "$(row 11 eleven dev UNKNOWN | sed 's/}$/,"isDraft":true}/')" \
  "$(rowr 15 fifteen "[$(rev R15a me COMMENTED),$(rev R15 ana CHANGES_REQUESTED)]" | sed 's/}$/,"statusCheckRollup":[{"name":"tests","conclusion":"FAILURE"}]}/')" \
  "$(rowr 16 sixteen "[$(rev R16 me COMMENTED)]")" \
  '{"number":17,"headRefName":"seventeen","baseRefName":"dev","mergeable":"MERGEABLE","headRefOid":"x","author":{"login":"me"},"reviews":[{"id":"R17","author":{"login":"ana"},"state":"COMMENTED"}]}' \
  "$(rowc 18 eighteen "$ci18")" \
  "$(rowc 19 nineteen '[{"name":"Lint, tests y build","conclusion":"SUCCESS"}]')" \
  "$(row 20 twenty dev MERGEABLE)" "$(row 21 twentyone nine MERGEABLE)" \
  "$(rowk 22 twentytwo '[]' "[$(com C22 ana 2026-11-24T18:00:00Z)]")" \
  "$(rowk 23 twentythree '[]' "[$(com C23 me 2026-11-24T18:00:00Z),$(com C23b 'ci[bot]' 2026-11-24T18:05:00Z),$(com C23c github-actions 2026-11-24T18:10:00Z)]")" \
  "$(rowk 24 twentyfour "[$(rev R24 ana CHANGES_REQUESTED | sed 's/}$/,"submittedAt":"2026-11-20T14:00:00Z"}/')]" \
     "[$(com C24 ana 2026-11-24T18:00:00Z)]")" \
  "$(rowk 25 twentyfive "[$(rev R25 ana CHANGES_REQUESTED | sed 's/}$/,"submittedAt":"2026-11-24T18:00:00Z"}/')]" \
     "[$(com C25 ana 2026-11-20T14:00:00Z)]")" \
  "$(rowr 26 twentysix "[$(rev R26 'copilot[bot]' COMMENTED)]")" \
  "$(row 27 twentyseven dev MERGEABLE | sed 's/}$/,"isDraft":true}/')" \
  "$(row 28 twentyeight qa MERGEABLE | sed 's/}$/,"isDraft":true}/')" \
  >"$W/gh/open.json"
nowt="[$(row 45 fortyfive three MERGEABLE),$(rowr 46 fortysix "[$(rev R46 ana CHANGES_REQUESTED)]"),$(row 47 fortyseven dev CONFLICTING),$(rowc 48 fortyeight '[{"name":"Lint","conclusion":"FAILURE"}]'),$(row 49 fortynine dev MERGEABLE),$(row 50 fifty one MERGEABLE)]"
jq -c --argjson r "$nowt" '. + $r' "$W/gh/open.json" >"$W/gh/open.tmp" && mv "$W/gh/open.tmp" "$W/gh/open.json"
}
write_open
echo '[{"number":1}]' >"$W/gh/merged-one.json"
echo '[{"number":9,"baseRefName":"three"}]' >"$W/gh/merged-nine.json"
echo '[{"number":30,"baseRefName":"main"}]' >"$W/gh/merged-qa.json"
echo '[{"number":31,"baseRefName":"dev","mergedAt":null}]' >"$W/gh/closed-thirtyone.json"
echo '[{"number":33,"baseRefName":"three","mergedAt":null}]' >"$W/gh/closed-thirtythree.json"
echo '[{"number":5,"baseRefName":"dev","mergedAt":null}]' >"$W/gh/closed-three.json"   # an old closed PR of three: three is still open, so four is not moved
printf '[{"number":42,"headRefName":"fortytwo","headRefOid":"%s","baseRefName":"dev"},{"number":43,"headRefName":"fortythree","headRefOid":"%s","baseRefName":"dev"},{"number":44,"headRefName":"fortyfour","headRefOid":"%s","baseRefName":"dev"},{"number":41,"headRefName":"fortyone","headRefOid":"%s"},{"number":1,"headRefName":"one","headRefOid":"%s"},{"number":12,"headRefName":"twelve","headRefOid":"%s"},{"number":13,"headRefName":"thirteen","headRefOid":"%s"},{"number":14,"headRefName":"fourteen","headRefOid":"%s"}]\n' \
  "$o42" "$o43" "$o44" "$(oid fortyone)" "$(oid one)" "$(oid twelve)" "$(oid thirteen)" "$(oid fourteen)" >"$W/gh/merged-mine.json"

bash "$SYNC" >/dev/null 2>&1; out="$(cat "$W/state/stack-sync.log")"
anc() { git -C "$W/root/app-$1" merge-base --is-ancestor "origin/$2" HEAD; }
pushed() { git -C "$W/root/app-$1" fetch -q origin; [ "$(git -C "$W/root/app-$1" rev-parse HEAD)" = "$(git -C "$W/root/app-$1" rev-parse "origin/$1")" ]; }

check "base merged: two gets origin/dev and is pushed" 'anc two dev && pushed two'
check "base merged: two is retargeted to dev" 'grep -q "pr edit 2 --repo org/app --base dev" "$W/gh/calls"'
check "a PR to qa is never retargeted nor gets origin/main (qa is a fixed branch)" '! grep -q "pr edit 28 " "$W/gh/calls" && ! anc twentyeight main'
check "base with new commits: four gets origin/three and is pushed despite an untracked file" 'anc four three && pushed four'
check "a local commit is not pushed by the script" '! pushed ten && grep -q "#10.*no está en la punta" <<<"$out"'
L="$W/gh/orca"
check "trunk conflict on five: merge aborted, a Claude opened in its worktree" 'grep -q "agent launch --agent claude --worktree path:$W/root/app-five" "$L" && [ -z "$(git -C "$W/root/app-five" status --porcelain)" ]'
check "conflict with the base on eight: its Claude points at its worktree" 'grep -q "worktree path:$W/root/app-eight" "$L"'
check "mergeable UNKNOWN but conflicting locally: eleven gets its Claude" 'grep -q "worktree path:$W/root/app-eleven" "$L"'
SG="$HUB/scripts/stack-sync-git.sh"
check "the conflict brief commits and pushes through stack-sync-git.sh, without force (ADR 0060)" 'f="$W/state/specs/org_app-5.md"; grep -q "$SG commit --no-edit" "$f" && grep -q "$SG push" "$f" && ! grep -q -- "--force" "$f"'
check "no brief runs git commit or git push directly" '! grep -qE "git (commit|push) (-|origin)" "$W/state/specs/"*.md'
check "the review and CI briefs commit with stack-sync-git.sh -m" 'grep -q "$SG commit -m" "$W/state/specs/org_app-15-review.md" && grep -q "$SG commit -m" "$W/state/specs/org_app-18-ci.md"'
check "dirty worktree is skipped and kept" '[ "$(cat "$W/root/app-six/six.txt")" = dirty ] && grep -q "#6.*cambios sin commitear" <<<"$out"'
check "worktree not at the PR head is skipped" 'grep -q "#7.*no está en la punta" <<<"$out"'
check "twenty, clean and one commit behind: fast-forwarded to the PR head" '[ "$(git -C "$W/root/app-twenty" rev-parse HEAD)" = "$(oid twenty)" ] && grep -q "#20 .*atrasado -> fast-forward" <<<"$out"'
check "PR below merged into three, not dev: twentyone gets origin/three and is retargeted to three" 'anc twentyone three && pushed twentyone && grep -q "pr edit 21 --repo org/app --base three" "$W/gh/calls" && ! grep -q "pr edit 21 --repo org/app --base dev" "$W/gh/calls"'
check "PR below closed unmerged: thirtytwo is retargeted to dev (its base) and pushed so CI runs" 'grep -q "pr edit 32 --repo org/app --base dev" "$W/gh/calls" && anc thirtytwo dev && pushed thirtytwo && grep -q "#32 .*se cerró sin mergear" <<<"$out"'
check "PR below closed unmerged in the middle of a chain: thirtyfour goes to three, not dev" 'grep -q "pr edit 34 --repo org/app --base three" "$W/gh/calls" && ! grep -q "pr edit 34 --repo org/app --base dev" "$W/gh/calls" && grep -q "#34 .*mergeado origin/three y pusheado" <<<"$out"'
check "a failed retarget makes no empty commit and is retried later" 'write_open; touch "$W/gh/edit-34-fails"; h=$(git -C "$W/root/app-thirtyfour" rev-parse HEAD); bash "$SYNC" >/dev/null 2>&1; rm -f "$W/gh/edit-34-fails"; ! git -C "$W/root/app-thirtyfour" log --format=%s "$h"..HEAD | grep -q "correr el CI" && grep -q "#34 .*no pude pasar la base a three" "$W/state/stack-sync.log"'
check "a branch with an old closed PR but an open one is not treated as closed" '! grep -q "pr edit 4 " "$W/gh/calls"'
check "the retarget to dev with nothing new pushes an empty commit (CI runs on push)" '[ "$(git -C "$W/root/app-thirtytwo" log -1 --format=%s)" = "chore: correr el CI tras pasar la base a dev" ] || git -C "$W/root/app-thirtytwo" log -1 --format=%s | grep -q "^Merge"'
check "twentyseven, a draft behind dev without a conflict: dev not brought, nothing pushed" '! anc twentyseven dev && [ "$(git -C "$W/root/app-twentyseven" rev-parse HEAD)" = "$(oid twentyseven)" ] && grep -q "#27 .*no es el próximo a mergearse (#3)" <<<"$out"'
check "twenty, ready and behind dev but #3 is older: dev not brought" '! anc twenty dev && grep -q "#20 .*no es el próximo a mergearse (#3)" <<<"$out"'
check "three, my oldest ready PR and behind dev (no conflict): gets origin/dev and is pushed" 'anc three dev && pushed three && grep -q "#3 .*atrás de dev" <<<"$out"'
check "merged twelve: worktree and local branch removed" '[ ! -d "$W/root/app-twelve" ] && ! git -C "$R" rev-parse -q --verify refs/heads/twelve >/dev/null'
check "merged twelve: remote branch deleted" '! git -C "$R" ls-remote --exit-code --heads origin twelve >/dev/null'
check "merged fortyone with someone else's open PR on top: worktree and remote branch kept" '[ -d "$W/root/app-fortyone" ] && git -C "$R" ls-remote --exit-code --heads origin fortyone >/dev/null && grep -q "#41 .*el PR #77 apunta a esta rama" <<<"$out"'
check "merged fortytwo, squashed and with dev merged on top: worktree and branch removed (ADR 0075)" '[ ! -d "$W/root/app-fortytwo" ] && ! git -C "$R" rev-parse -q --verify refs/heads/fortytwo >/dev/null'
check "merged fortythree, its branch at the merge commit: worktree removed" '[ ! -d "$W/root/app-fortythree" ]'
check "merged fortyfour with an own commit after dev: kept and logged" '[ -d "$W/root/app-fortyfour" ] && grep -q "#44 .*commits que no están en dev" <<<"$out"'
check "fortyfive, merged between the PR list and the merge: nothing merged nor pushed" '! anc fortyfive three && grep -q "#45 .*ya no está abierto (MERGED)" <<<"$out"'
check "merged one keeps its worktree: two is stacked on it" '[ -d "$W/root/app-one" ] && grep -q "#1.*apilado encima" <<<"$out"'
check "merged thirteen with only pnpm's untracked files: worktree and branch removed" '[ ! -d "$W/root/app-thirteen" ] && ! git -C "$R" rev-parse -q --verify refs/heads/thirteen >/dev/null'
check "merged fourteen with another untracked file: kept, and the log names the file" '[ -f "$W/root/app-fourteen/notas.txt" ] && grep -q "#14.*lo frena: notas.txt" <<<"$out"'
check "review by someone else: a Claude opened in fifteen's worktree" 'grep -q "worktree path:$W/root/app-fifteen" "$L" && grep -q "#15.*review de ana" <<<"$out"'
check "the review brief keeps line endings, brings dev before pushing and answers each comment" 'f="$W/state/specs/org_app-15-review.md"; grep -q "ignore-cr-at-eol" "$f" && grep -q "merge --no-edit origin/dev" "$f" && grep -q "comments/<id>/replies" "$f" && grep -q "No resuelvas los hilos" "$f"'
check "the review brief edits the description when asked, with screenshots" 'f="$W/state/specs/org_app-15-review.md"; grep -q "gh pr edit 15 --repo org/app --body-file" "$f" && grep -q "Si pide capturas, sacalas" "$f" && ! grep -q "no edites el PR" "$f"'
check "every brief asks Loren with a notice, and keeps its own busy mark alive" 'for s in 5:5 15-review:15 18-ci:18; do f="$W/state/specs/org_app-${s%:*}.md"; n="${s#*:}"; grep -q "notify.sh \"Te toca: PR #$n\"" "$f" && grep -q "AskUserQuestion" "$f" && grep -q "touch $W/state/busy/org_app-$n\`" "$f" || ! break; done'
check "only my own review: no agent for sixteen" '! grep -q "app-sixteen" "$L"'
check "the open-PR list asks gh for the comments" 'grep -q -- "--author .*--json [^ ]*comments" "$W/gh/calls"'
check "PR comment by someone else: a Claude opened in twentytwo's worktree" 'grep -q "worktree path:$W/root/app-twentytwo" "$L" && grep -q "#22.*review de ana" <<<"$out" && [ -e "$W/state/review-org_app-22-C22" ]'
check "the brief says a plain comment is answered with gh pr comment" 'grep -q "comentario suelto del PR: .gh pr comment 22" "$W/state/specs/org_app-22-review.md"'
check "only my own, a *[bot] login's and github-actions' PR comments: no agent for twentythree" '! grep -q "app-twentythree" "$L"'
check "an older review and a newer PR comment: the comment is taken" '[ -e "$W/state/review-org_app-24-C24" ] && [ ! -e "$W/state/review-org_app-24-R24" ]'
check "a newer review and an older PR comment: the review is taken" '[ -e "$W/state/review-org_app-25-R25" ] && [ ! -e "$W/state/review-org_app-25-C25" ]'
check "a review by copilot[bot] still opens the review agent" 'grep -q "worktree path:$W/root/app-twentysix" "$L" && [ -e "$W/state/review-org_app-26-R26" ]'
check "conflict and review on five: only the conflict agent" '[ "$(grep -c "worktree path:$W/root/app-five" "$L")" -eq 1 ] && [ ! -e "$W/state/specs/org_app-5-review.md" ]'
check "review on a PR whose worktree cannot be created is notified" 'grep -q "#17.*no hay worktree local y no pude crearlo" <<<"$out"'
check "review on a PR without a worktree: it is created and gets its review agent" 'grep -q "worktree path:$W/root/app-pr-46" "$L" && [ -e "$W/state/review-org_app-46-R46" ] && [ "$(git -C "$W/root/app-pr-46" symbolic-ref --short HEAD)" = fortysix ]'
check "the created worktree gets the ignored .env and its CLAUDE.md imports approved" '[ "$(cat "$W/root/app-pr-46/.env")" = A=1 ] && grep -q "app-pr-46" "$W/claude.json"'
check "conflict on a PR without a worktree, with a local branch: created and gets its conflict agent" 'grep -q "worktree path:$W/root/app-pr-47" "$L" && [ -e "$W/state/specs/org_app-47.md" ]'
check "red CI on a PR whose worktree folder was deleted by hand: created and gets its CI agent" 'grep -q "worktree path:$W/root/app-pr-48" "$L" && [ -e "$W/state/specs/org_app-48-ci.md" ]'
check "nothing to do on a PR without a worktree: none is created" '[ ! -e "$W/root/app-pr-49" ]'
check "PR below merged, PR above without a worktree: created and retargeted to dev" '[ -d "$W/root/app-pr-50" ] && grep -q "pr edit 50 --repo org/app --base dev" "$W/gh/calls"'
check "red CI: a Claude opened in eighteen's worktree, naming the failed check" 'grep -q "worktree path:$W/root/app-eighteen" "$L" && grep -q "#18.*CI en rojo (Lint, tests y build)" <<<"$out"'
check "red CI on a nested PR (base three): no CI agent" '! grep -q "#4 (.*CI en rojo" <<<"$out"'
check "the CI brief reads the failed logs and never forces" 'grep -q "log-failed" "$W/state/specs/org_app-18-ci.md" && ! grep -q -- "--force" "$W/state/specs/org_app-18-ci.md"'
check "green CI: no agent for nineteen" '! grep -q "app-nineteen" "$L"'
check "review and red CI on fifteen: only the review agent in this run" '[ "$(grep -c "worktree path:$W/root/app-fifteen" "$L")" -eq 1 ] && [ ! -e "$W/state/specs/org_app-15-ci.md" ]'
n_launch=$(grep -c "agent launch" "$L")
# the first run pushed merges: the PRs' heads moved, and eighteen's new head has its CI still running
ci18='[{"name":"Lint, tests y build","conclusion":null,"state":"PENDING"}]'
write_open
check "an agent's worktree is marked busy while it works" '[ -e "$W/state/busy/org_app-15" ]'
check "the busy mark holds the worktree and its PR branch" '[ "$(cat "$W/state/busy/org_app-15")" = "$(printf "%s\t%s" "$W/root/app-fifteen" fifteen)" ]'
check "the brief tells the agent to remove its busy mark" 'grep -q "rm -f $W/state/busy/org_app-15" "$W/state/specs/org_app-15-review.md"'
check "a conflict agent's first attempt runs on Sonnet" 'grep "worktree path:$W/root/app-five" "$L" | head -1 | grep -q -- "--model claude-sonnet-5-5"'
check "a review agent runs on Opus from the first attempt" 'grep "worktree path:$W/root/app-fifteen" "$L" | head -1 | grep -q -- "--model claude-opus-5-5 --effort high"'
rm -f "$W/state/busy/"* # the agents of the first run ended
bash "$SYNC" >/dev/null 2>&1
check "a second run opens the CI agent of fifteen, now that its review has one" '[ -e "$W/state/specs/org_app-15-ci.md" ]'
check "a second run does not open the agent of twentytwo's comment again" '[ "$(grep -c "worktree path:$W/root/app-twentytwo" "$L")" -eq 1 ]'
check "a second run does not open the same conflicts, reviews, comments or CI fixes again" '[ "$(grep -c "agent launch" "$L")" -eq "$((n_launch + 1))" ]'
check "a second run does not notify the blocked fourteen again" '[ "$(grep -c "#14" "$W/state/stack-sync.log")" -eq 1 ]'
check "a second run does not notify the review on seventeen again" '[ "$(grep -c "#17" "$W/state/stack-sync.log")" -eq 1 ]'
check "a second run creates no worktree again" '[ "$(grep -c "lo creé en" "$W/state/stack-sync.log")" -eq 4 ]'
check "the second attempt on a PR runs on Opus at high effort" 'grep "worktree path:$W/root/app-fifteen" "$L" | tail -1 | grep -q -- "--model claude-opus-5-5 --effort high"'

# third run: eighteen is red again, but its agent is still working; fifteen has a new review after 2 attempts today
ci18='[{"name":"Lint, tests y build","conclusion":"FAILURE"}]'
git -C "$W/root/app-eighteen" fetch -q; write_open
sed -i 's/"id":"R17",/"id":"R17b",/' "$W/gh/open.json"
sed -i 's/"id":"R15","author":{"login":"ana"}/"id":"R15b","author":{"login":"ana"}/' "$W/gh/open.json"
rm -f "$W/state/busy/"*; : >"$W/state/busy/org_app-18"; n3=$(grep -c "worktree path:$W/root/app-eighteen" "$L")
bash "$SYNC" >/dev/null 2>&1
check "a worktree with a working agent is skipped: no merge, no second agent" '[ "$(grep -c "worktree path:$W/root/app-eighteen" "$L")" -eq "$n3" ] && grep -q "#18.*hay un agente trabajando" "$W/state/stack-sync.log"'
check "a new review by the same person on seventeen is notified again" '[ "$(grep -c "#17" "$W/state/stack-sync.log")" -eq 2 ]'
check "no cap: a third agent the same day still opens, on Opus (ADR 0083)" '[ "$(grep -c "worktree path:$W/root/app-fifteen" "$L")" -eq 3 ] && grep "worktree path:$W/root/app-fifteen" "$L" | tail -1 | grep -q -- "--model claude-opus-5-5 --effort high" && ! grep -q "intentos automáticos" "$W/state/stack-sync.log"'
echo 304 >"$W/gh/api-status"; calls=$(wc -l <"$W/gh/calls")
check "--precheck right after a sync, nothing changed (304): exits 1 without syncing" '! bash "$SYNC" --precheck >/dev/null 2>&1 && [ "$(tail -n +$((calls + 1)) "$W/gh/calls" | grep -c "pr list")" -eq 0 ]'
echo 200 >"$W/gh/api-status"; calls=$(wc -l <"$W/gh/calls")
check "--precheck when a PR changed (200): syncs and still exits 1" '! bash "$SYNC" --precheck >/dev/null 2>&1 && tail -n +$((calls + 1)) "$W/gh/calls" | grep -q "pr list"'
# ADR 0060: stack-sync-git.sh, the agents' only commit and push
sg() { (cd "$W/root/app-$1" && shift && bash "$SG" "$@") >/dev/null 2>&1; }
echo n1 >"$W/root/app-nineteen/n.txt"; git -C "$W/root/app-nineteen" add n.txt
rm -f "$W/state/busy/"*
check "without a busy mark of that worktree, stack-sync-git refuses" '! sg nineteen commit -m "x" && [ -n "$(git -C "$W/root/app-nineteen" diff --cached)" ]'
printf '%s\t%s\n' "$W/root/app-nineteen" nineteen >"$W/state/busy/org_app-19"
touch -d '2 hours ago' "$W/state/busy/org_app-19"
check "with a stale busy mark, it refuses" '! sg nineteen commit -m "x"'
touch "$W/state/busy/org_app-19"
check "it refuses --amend, --no-verify and any other flag" '! sg nineteen commit --amend -m x && ! sg nineteen commit -m x --no-verify && ! sg nineteen commit -a -m x && ! sg nineteen commit'
check "it refuses --no-edit outside a merge" '! sg nineteen commit --no-edit'
check "it refuses push with any argument (force, another branch)" '! sg nineteen push --force && ! sg nineteen push origin HEAD:dev'
check "with a live busy mark: commit -m and push to the PR branch" 'sg nineteen commit -m "fix: n" && sg nineteen push && pushed nineteen && [ "$(git -C "$W/root/app-nineteen" log -1 --format=%s)" = "fix: n" ]'
check "every use goes to the stack-sync log" 'grep -q "stack-sync-git: commit en $W/root/app-nineteen (nineteen): ok" "$W/state/stack-sync.log" && grep -q "stack-sync-git: push en $W/root/app-nineteen (nineteen): ok" "$W/state/stack-sync.log"'
printf '%s\t%s\n' "$W/root/app-five" five >"$W/state/busy/org_app-5"
git -C "$W/root/app-five" merge -q --no-edit origin/dev >/dev/null 2>&1; echo resolved >"$W/root/app-five/five.txt"; git -C "$W/root/app-five" add five.txt
check "a resolved conflict: commit --no-edit makes the merge commit and push sends it" 'sg five commit --no-edit && sg five push && pushed five && [ "$(git -C "$W/root/app-five" rev-list --parents -n1 HEAD | wc -w)" -eq 3 ]'
check "a busy mark of another worktree does not open this one" 'echo x >"$W/root/app-three/x.txt"; git -C "$W/root/app-three" add x.txt; ! sg three commit -m x'
rm -f "$W/state/busy/"*
echo 200 >"$W/gh/api-status"
# lock con mkdir (Git Bash no trae flock): uno vivo frena la corrida; uno de más de 10 min es de una corrida matada
mkdir "$W/state/lock.d"; calls=$(wc -l <"$W/gh/calls")
check "a live lock: the run does nothing" 'bash "$SYNC" >/dev/null 2>&1; [ "$(tail -n +$((calls + 1)) "$W/gh/calls" | grep -c "pr list")" -eq 0 ] && [ -d "$W/state/lock.d" ]'
touch -d '15 minutes ago' "$W/state/lock.d"
check "a lock older than 10 min is stale: the run goes on and releases it" 'bash "$SYNC" >/dev/null 2>&1; tail -n +$((calls + 1)) "$W/gh/calls" | grep -q "pr list" && [ ! -e "$W/state/lock.d" ]'
# el aviso (notify.sh): un notify-send falso registra título y texto; los briefs lo nombran por ruta
printf '#!/usr/bin/env bash\nprintf "%%s|%%s\\n" "$1" "$2" >>"$FAKE_GH/notify"\n' >"$W/bin/notify-send"; chmod +x "$W/bin/notify-send"
check "notify.sh passes title and text to notify-send" 'bash "$HUB/scripts/notify.sh" "stack-sync" "dos palabras" && grep -qx "stack-sync|dos palabras" "$W/gh/notify"'
check "the agents' briefs notify through notify.sh, not notify-send" 'grep -q "bash $HUB/scripts/notify.sh" "$W/state/specs/"*.md && ! grep -q "notify-send" "$W/state/specs/"*.md'
check "never force-pushes or rebases" '! grep -qE -- "git -C [^ ]+ (rebase|push[^#]*--force)" "$SYNC"'
check "dry-run changes nothing" 'before=$(git -C "$W/root/app-four" rev-parse HEAD); bash "$SYNC" --dry-run >/dev/null 2>&1; [ "$(git -C "$W/root/app-four" rev-parse HEAD)" = "$before" ]'

echo "$pass passed, $failn failed"
[ "$failn" -eq 0 ]
