#!/usr/bin/env bash
# test-gen-check-crlf.sh: gen-plugin.sh --check y gen-intents.sh --check sobre un checkout con CRLF (ADR 0080). En
# Windows (OSTYPE msys) pasan y siguen viendo un cambio real; en Linux un CRLF sigue contando como cambio. Corre en
# los dos sistemas: OSTYPE se fija por caso.
set -uo pipefail
HUB=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fails=0
caso() { # caso <descripción> <OSTYPE> <exit esperado> <script>
  local rc
  OSTYPE=$2 bash "$T/hub/scripts/$4" --check >/dev/null 2>&1
  rc=$?
  if [ "$rc" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: salió $rc, se esperaba $3"; fails=$((fails + 1)); fi
}
crlf() { sed 's/\r\{0,1\}$/\r/' "$1" >"$1.tmp" && mv "$1.tmp" "$1"; }

mkdir -p "$T/hub/scripts" "$T/hub/.claude-plugin" "$T/hub/hooks" "$T/hub/config"
git -C "$HUB" archive HEAD skills | tar -x -C "$T/hub"
cp "$HUB/scripts/gen-plugin.sh" "$HUB/scripts/gen-intents.sh" "$T/hub/scripts/"
for f in .claude-plugin/plugin.json hooks/hooks.json config/scopes.json config/settings.base.json config/intents.json \
  config/AGENTS.md config/intents.plugins.md; do
  git -C "$HUB" show "HEAD:$f" >"$T/hub/$f"
done
caso "plugin: LF al día pasa" msys 0 gen-plugin.sh
caso "intents: LF al día pasa" msys 0 gen-intents.sh

for f in .claude-plugin/plugin.json hooks/hooks.json config/intents.json config/AGENTS.md; do crlf "$T/hub/$f"; done
caso "plugin: CRLF en Windows pasa" msys 0 gen-plugin.sh
caso "intents: CRLF en Windows pasa" msys 0 gen-intents.sh
caso "plugin: CRLF en Linux sigue fallando" linux-gnu 1 gen-plugin.sh
caso "intents: CRLF en Linux sigue fallando" linux-gnu 1 gen-intents.sh

sed -i 's|./skills/meta/retro-semanal"|./skills/meta/retro-semanal-x"|' "$T/hub/.claude-plugin/plugin.json"
sed -i '0,/"skill"/s/"skill"/"skil"/' "$T/hub/config/intents.json"
caso "plugin: un cambio real en Windows falla" msys 1 gen-plugin.sh
caso "intents: un cambio real en Windows falla" msys 1 gen-intents.sh

if [ "$fails" -gt 0 ]; then echo "$fails fallas"; exit 1; fi
echo "gen --check con CRLF: todo ok"
