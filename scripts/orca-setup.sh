#!/usr/bin/env bash
# orca-setup.sh: deja Orca como en la otra PC, desde config/orca/ de este repo. Se puede correr más de una vez.
#
#   scripts/orca-setup.sh            tema de Omarchy, skills de Orca, stack-sync, preferencias y retro-semanal
#   scripts/orca-setup.sh --export   guarda en config/orca/settings.json las preferencias de esta máquina
#
# 1. Tema: enlaza los hooks de Omarchy (theme-set y font-set), orca-omarchy-settings y las plantillas, genera el
#    plugin local.omarchy-theme con el tema actual y lo instala en Orca.
# 2. Skills de Orca: viven en skills/meta del repo (ADR 0057); este paso solo lo recuerda.
# 3. stack-sync (ADR 0045): crea la automatización si no está, con este repo como workspace; si ya está, le pone el
#    horario (lunes a viernes de 9 a 18) y el precheck de este sistema. Sus repos y su owner
#    salen de ~/.config/stack-sync/config, que no se commitea: sin ese archivo, stack-sync no hace nada.
# 4. Preferencias y hook archive de cada repo (ADR 0065): scripts/orca-settings.py apply. Con Orca abierto se
#    saltea y lo dice. En Windows muestra el diff de las preferencias y aplica solo los hooks (ADR 0080).
# 5. retro-semanal (ADR 0082): crea la automatización si no está (viernes 17:00, hora de la PC); si ya está, le pone
#    el horario y el prompt. Corre la skill retro-semanal en este repo.
# Las cuentas de agentes, el login de GitHub y los repos de cada proyecto se cargan a mano en Orca.
set -euo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
O=$REPO/config/orca
ORCA=${ORCA_CLI:-$(command -v orca || echo "$HOME/.config/orca/linux-orca-cli-shim/orca")}
# Windows (ADR 0080): python3 es el alias de la Microsoft Store; va py (o python), en modo UTF-8 por las tildes
PY=python3
case "${OSTYPE:-}" in msys* | cygwin*) if command -v py >/dev/null; then PY="py -3 -X utf8"; else PY="python -X utf8"; fi ;; esac

if [ "${1:-}" = --export ]; then exec $PY -I "$REPO/scripts/orca-settings.py" export; fi
[ $# -eq 0 ] || { sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; exit 0; }
"$ORCA" status >/dev/null 2>&1 || { echo "Orca no responde: abrilo (orca open) y volvé a correr"; exit 1; }

# enlazar <origen> <destino>: symlink al repo; un archivo distinto que ya estaba queda como .bak
enlazar() {
  mkdir -p "$(dirname "$2")"
  if [ -e "$2" ] && [ ! -L "$2" ] && ! cmp -s "$1" "$2"; then mv "$2" "$2.bak"; echo "  respaldo: $2.bak"; fi
  ln -sfn "$1" "$2"
}

echo "1. Tema de Omarchy"
if [ -d "$HOME/.config/omarchy" ]; then
  enlazar "$O/omarchy/60-orca-theme" "$HOME/.config/omarchy/hooks/theme-set.d/60-orca-theme"
  enlazar "$O/omarchy/60-orca-font" "$HOME/.config/omarchy/hooks/font-set.d/60-orca-font"
  enlazar "$O/omarchy/orca-omarchy-settings" "$HOME/.local/bin/orca-omarchy-settings"
  enlazar "$O/omarchy/orca-theme.json.tpl" "$HOME/.config/omarchy/themed/orca-theme.json.tpl"
  enlazar "$O/omarchy/orca-terminal.json.tpl" "$HOME/.config/omarchy/themed/orca-terminal.json.tpl"
  # Las plantillas se completan con colors.toml en cada theme set: sin un theme set todavía, el plugin no existe.
  [ -f "$HOME/.local/state/omarchy/current/theme/orca-theme.json" ] || { command -v omarchy-theme-set >/dev/null &&
    omarchy-theme-set "$(cat "$HOME/.local/state/omarchy/current/theme.name" 2>/dev/null || echo default)" >/dev/null 2>&1 || true; }
  "$O/omarchy/60-orca-theme" || true
  if [ -f "$HOME/.local/share/orca-omarchy-theme/orca-plugin.json" ]; then
    "$ORCA" plugin install "$HOME/.local/share/orca-omarchy-theme" >/dev/null && echo "  plugin local.omarchy-theme instalado"
  else
    echo "  todavía no hay tema generado: corré omarchy-theme-set <tema> y volvé a correr"
  fi
else
  echo "  sin Omarchy: se saltea"
fi

echo "2. Skills de Orca"
# No se corre `orca skills install|update`: escribe en ~/.agents/skills, que es skills/ de este repo, y no
# puede pisar las de ~/.claude/skills. Las de Orca son stubs en skills/meta (ADR 0057); sync.sh las enlaza.
echo "  en skills/meta del repo (ADR 0057): se actualizan a mano cuando Orca cambia sus stubs"

echo "3. Automatización stack-sync"
# Lo mismo en las dos PC salvo el precheck: en Windows Orca es nativo, así que la ruta va como la escribe git (C:/x)
# y el precheck por el bash de Git, porque el bash.exe del PATH de Windows es el de WSL (ADR 0080).
repo=$REPO precheck="$REPO/scripts/stack-sync.sh --precheck"
case "${OSTYPE:-}" in msys* | cygwin*)
  repo=$(cd "$REPO" && pwd -W)
  git_root=$(cygpath -m /); precheck="\"${git_root%/}/bin/bash.exe\" -l \"$repo/scripts/stack-sync.sh\" --precheck" ;;
esac
trigger='*/2 9-18 * * 1-5' # horario laboral de Loren: lunes a viernes de 9 a 18
id=$("$ORCA" automations list 2>/dev/null | awk '$2 == "stack-sync" {print $1; exit}')
if [ -n "$id" ]; then
  # ya existe (por ejemplo, creada con otro horario): se lleva al horario y al precheck de este sistema
  "$ORCA" automations edit "$id" --trigger "$trigger" --precheck "$precheck" --precheck-timeout 300 >/dev/null &&
    echo "  ya existía: horario y precheck actualizados ($id)"
else
  "$ORCA" repo list 2>/dev/null | grep -q " $repo\$" || "$ORCA" repo add --path "$repo" >/dev/null
  "$ORCA" automations create --name stack-sync --provider claude --trigger "$trigger" \
    --workspace "path:$repo" --workspace-mode existing \
    --precheck "$precheck" --precheck-timeout 300 \
    --prompt 'No hagas nada y terminá: stack-sync corre entero en el precheck y abre sus propios agentes (ADR 0045 de agents-config). El precheck siempre sale con 1, así que esta sesión no debería arrancar nunca.' \
    >/dev/null && echo "  creada"
fi
[ -f "${XDG_CONFIG_HOME:-$HOME/.config}/stack-sync/config" ] ||
  echo "  falta ~/.config/stack-sync/config (STACK_SYNC_OWNER y STACK_SYNC_ROOTS): sin él no sincroniza nada"

echo "4. Preferencias"
case "${OSTYPE:-}" in
msys* | cygwin*) # Windows: las preferencias exportadas en Linux (tema de Omarchy, fuentes) se muestran, no se aplican
  $PY -I "$REPO/scripts/orca-settings.py" diff | sed "s/^/  /" || true
  $PY -I "$REPO/scripts/orca-settings.py" hooks 2>&1 | sed "s/^/  /" ||
    echo "  aplicá los hooks archive con Orca cerrado: $PY -I scripts/orca-settings.py hooks" ;;
*) $PY -I "$REPO/scripts/orca-settings.py" apply || echo "  aplicalas con Orca cerrado: scripts/orca-settings.py apply" ;;
esac

echo "5. Automatización retro-semanal"
# Igual en los dos sistemas salvo la ruta del repo, que sale del paso 3; cada PC arregla solo lo suyo (ADR 0082).
trigger='0 17 * * 5' # viernes 17:00
prompt='Cargá la skill retro-semanal y seguila de punta a punta (ADR 0082 de agents-config).'
id=$("$ORCA" automations list 2>/dev/null | awk '$2 == "retro-semanal" {print $1; exit}')
if [ -n "$id" ]; then
  "$ORCA" automations edit "$id" --trigger "$trigger" --prompt "$prompt" --missed-run-grace-minutes 600 >/dev/null &&
    echo "  ya existía: horario y prompt actualizados ($id)"
else
  "$ORCA" repo list 2>/dev/null | grep -q " $repo\$" || "$ORCA" repo add --path "$repo" >/dev/null
  "$ORCA" automations create --name retro-semanal --provider claude --trigger "$trigger" \
    --workspace "path:$repo" --workspace-mode existing --prompt "$prompt" --missed-run-grace-minutes 600 \
    >/dev/null && echo "  creada"
fi
[ -f "${XDG_CONFIG_HOME:-$HOME/.config}/retro-semanal/repos" ] ||
  echo "  sin ~/.config/retro-semanal/repos (<ruta> <rama base> por línea): la retro arregla solo este repo"
