#!/usr/bin/env bash
# test-orca-settings.sh: orca-settings.py sobre una base de Orca armada a mano (ORCA_USER_DATA_PATH; ADR 0065 y
# 0080). `hooks` pone el hook archive de este sistema sin tocar las preferencias; `apply` aplica las dos cosas.
# Corre en Linux (python3) y en Git Bash (py -3 en UTF-8, la base con ruta de Windows).
set -uo pipefail
HUB=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
PY=python3 D=$T/orca
case "${OSTYPE:-}" in msys* | cygwin*) PY="py -3 -X utf8"; D=$(cygpath -m "$T")/orca ;; esac
fails=0
igual() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: «$2» en vez de «$3»"; fails=$((fails + 1)); fi; }
mkdir -p "$T/orca/profiles/local-default"
# consulta <sql>: la primera columna de la primera fila
consulta() { $PY -I -c 'import sqlite3, sys; print(sqlite3.connect(sys.argv[1]).execute(sys.argv[2]).fetchone()[0])' \
  "$D/profiles/local-default/profile-state.db" "$1"; }
settings() { ORCA_USER_DATA_PATH="$D" $PY -I "$HUB/scripts/orca-settings.py" "$@"; }

$PY -I -c '
import json, sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("create table profile_state_documents (domain text, payload text, content_hash text, revision int, updated_at int)")
c.execute("create table profile_state_meta (key text, value text)")
repos = [{"path": "/a"}, {"path": "/b", "hookSettings": {"scripts": {"archive": "mio"}}}, {"path": "/c", "kind": "folder"}]
c.execute("insert into profile_state_documents values (?, ?, ?, 1, 0)", ("settings", json.dumps({"theme": "viejo"}), "h"))
c.execute("insert into profile_state_documents values (?, ?, ?, 1, 0)", ("repos", json.dumps(repos), "h"))
c.execute("insert into profile_state_meta values (?, ?)", ("revision", "1"))
c.commit()' "$D/profiles/local-default/profile-state.db"

archive_de() { consulta "select json_extract(payload, '\$[$1].hookSettings.scripts.archive') from profile_state_documents where domain='repos'"; }
case "${OSTYPE:-}" in
msys* | cygwin*) esperado="\"$(cd / && pwd -W | sed 's#/$##')/bin/bash.exe\" -l \"$(cd ~ && pwd -W)/.claude/hooks/worktree-frenar.sh\"" ;;
*) esperado='bash "$HOME/.claude/hooks/worktree-frenar.sh"' ;;
esac

igual "hooks: aplica solo el hook" "$(settings hooks | cut -d' ' -f1-6)" "0 preferencias y 1 hooks archive"
igual "hooks: el archive de este sistema" "$(archive_de 0)" "$esperado"
igual "hooks: respeta un archive propio" "$(archive_de 1)" "mio"
igual "hooks: no toca una carpeta que no es git" "$(archive_de 2)" "None"
igual "hooks: no toca las preferencias" "$(consulta "select json_extract(payload, '\$.theme') from profile_state_documents where domain='settings'")" "viejo"
igual "hooks: la segunda vez no hay nada" "$(settings hooks)" "0 repos sin hook archive"
igual "diff: no escribe" "$(settings diff | tail -1)" "0 repos sin hook archive"
settings apply >/dev/null
igual "apply: aplica las preferencias" "$(consulta "select json_extract(payload, '\$.theme') from profile_state_documents where domain='settings'")" \
  "$($PY -I -c 'import json, sys; print(json.load(open(sys.argv[1], encoding="utf-8"))["theme"])' "$HUB/config/orca/settings.json")"

if [ "$fails" -gt 0 ]; then echo "$fails fallas"; exit 1; fi
echo "orca-settings: todo ok"
