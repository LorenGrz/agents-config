#!/usr/bin/env bash
# test-orca-setup.sh: orca-setup.sh contra un orca y un python de mentira (pasos 4 y 5; ADR 0080 y 0082). Corre en
# Linux y en Git Bash: cada sistema prueba su propio paso 4.
set -uo pipefail
HUB=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/home" "$T/bin"
fails=0
ok() { echo "ok   $1"; }
ko() { echo "FAIL $1"; fails=$((fails + 1)); }
has() { if grep -qF -- "$2" "$3"; then ok "$1"; else ko "$1: falta «$2»"; fi; }
hasnt() { if grep -qF -- "$2" "$3"; then ko "$1: sobra «$2»"; else ok "$1"; fi; }

# orca: anota cada llamada; `automations list` devuelve $T/lista
cat >"$T/bin/orca" <<EOF
#!/usr/bin/env bash
echo "orca \$*" >>"$T/log"
[ "\$1 \$2" = "automations list" ] && cat "$T/lista" 2>/dev/null
exit 0
EOF
# python: anota la llamada; con $T/falla, sale con 1 (como con Orca abierto)
for p in python3 py python; do
  printf '#!/usr/bin/env bash\necho "%s $*" >>"%s/log"\n[ -e "%s/falla" ] && { echo "Orca está abierto"; exit 1; }\nexit 0\n' \
    "$p" "$T" "$T" >"$T/bin/$p"
done
chmod +x "$T/bin/"*

correr() { # correr <archivo de salida>
  : >"$T/log"
  HOME="$T/home" XDG_CONFIG_HOME="" ORCA_CLI="$T/bin/orca" PATH="$T/bin:$PATH" bash "$HUB/scripts/orca-setup.sh" >"$1" 2>&1 ||
    ko "orca-setup salió con error: $(tail -3 "$1")"
}

# 1. Nada creado: crea retro-semanal con el horario, el margen y el workspace del repo
: >"$T/lista"
correr "$T/out1"
cp "$T/log" "$T/log1"
has "crea retro-semanal" "orca automations create --name retro-semanal --provider claude --trigger 0 17 * * 5" "$T/log1"
has "con margen de 10 h y en el checkout existente" "--workspace-mode existing --prompt Cargá la skill retro-semanal y seguila de punta a punta (ADR 0082 de agents-config). --missed-run-grace-minutes 600" "$T/log1"
has "avisa que falta la lista de repos" "sin ~/.config/retro-semanal/repos" "$T/out1"

# 2. Ya existe: la edita, no crea otra; con la lista de repos no avisa
printf 'id-1  stack-sync  claude  enabled\nid-2  retro-semanal  claude  enabled\n' >"$T/lista"
mkdir -p "$T/home/.config/retro-semanal" && : >"$T/home/.config/retro-semanal/repos"
correr "$T/out2"
has "edita la existente" "orca automations edit id-2 --trigger 0 17 * * 5 --prompt" "$T/log"
hasnt "no crea otra" "create --name retro-semanal" "$T/log"
hasnt "con la lista no avisa" "sin ~/.config/retro-semanal/repos" "$T/out2"

# 3. Paso 4: en Windows, py en modo UTF-8, diff y solo los hooks; en Linux, python3 y apply
case "${OSTYPE:-}" in
msys* | cygwin*)
  has "Windows: diff con py -3 en UTF-8" "py -3 -X utf8 -I $HUB/scripts/orca-settings.py diff" "$T/log1"
  has "Windows: solo los hooks" "py -3 -X utf8 -I $HUB/scripts/orca-settings.py hooks" "$T/log1"
  hasnt "Windows: nunca apply" "orca-settings.py apply" "$T/log1"
  hasnt "Windows: nunca python3" "python3 " "$T/log1"
  touch "$T/falla"
  correr "$T/out3"
  rm "$T/falla"
  has "Windows: el error de hooks sale sangrado" "  Orca está abierto" "$T/out3"
  has "Windows: el aviso da el comando que anda" "con Orca cerrado: py -3 -X utf8 -I scripts/orca-settings.py hooks" "$T/out3" ;;
*)
  has "Linux: apply con python3" "python3 -I $HUB/scripts/orca-settings.py apply" "$T/log1"
  hasnt "Linux: sin el modo hooks" "orca-settings.py hooks" "$T/log1" ;;
esac

if [ "$fails" -gt 0 ]; then echo "$fails fallas"; exit 1; fi
echo "orca-setup: todo ok"
