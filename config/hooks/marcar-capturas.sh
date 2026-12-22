#!/usr/bin/env bash
# PostToolUse (Bash): después de un `node pr-screenshots.mjs` (capturas antes/después de un PR), marca
# cada par de la carpeta de salida con `marcar-cambios.sh`: recorte y recuadro rojo donde cambió, más
# la pantalla entera marcada; un par igual queda «sin cambios» y no va al PR. Le dice a la sesión qué
# archivos subir. Nunca bloquea ni hace fallar la herramienta.
#
# El marcador sale de $MARCAR_CAPTURAS o de la primera skill instalada que lo traiga
# (~/.claude/skills/*/scripts/marcar-cambios.sh); sin marcador, el hook no hace nada.
# La carpeta es el --out del comando (por defecto pr-screenshots/), relativa al último `cd` del
# comando o, sin `cd`, al cwd de la sesión. Callado con --login y en subagentes.
set -uo pipefail

payload="$(cat)"
# Corre después de cada Bash: sin mencionar el script se va antes de jq (en Git Bash, un shim de bash; ADR 0080).
[[ "$payload" == *pr-screenshots.mjs* ]] || { echo '{}'; exit 0; }
cmd="$(jq -r '.tool_input.command // empty' <<<"$payload" 2>/dev/null)"
[[ "$cmd" == *pr-screenshots.mjs* && "$cmd" != *--login* ]] || { echo '{}'; exit 0; }
[ -z "$(jq -r '.agent_type // empty' <<<"$payload")" ] || { echo '{}'; exit 0; }

marcador="${MARCAR_CAPTURAS:-}"
if [ -z "$marcador" ]; then
  for m in "$HOME"/.claude/skills/*/scripts/marcar-cambios.sh; do [ -x "$m" ] && { marcador=$m; break; }; done
fi
[ -n "$marcador" ] && [ -x "$marcador" ] || { echo '{}'; exit 0; }

cwd="$(jq -r '.cwd // empty' <<<"$payload")"
# Bash puro, sin python3 ni node: en Windows python3 suele ser el stub de la Store y node no entiende las
# rutas de Git Bash (/c/..., /tmp/...). xargs separa como el shell: respeta comillas y, como shlex, toma la barra
# invertida como escape (una ruta C:\x sin comillas pierde la barra) (ADR 0085).
toks=()
if words="$(printf '%s' "$cmd" | xargs printf '%s\n' 2>/dev/null)"; then
  mapfile -t toks <<<"$words"
else
  read -ra toks -d "" <<<"$cmd"  # comillas sin cerrar: separa por espacios y saltos de línea, como el fallback de shlex
fi
base="${cwd:-$PWD}" out=""
for ((i = 0; i < ${#toks[@]}; i++)); do
  if [ "${toks[i]}" = cd ] && [ $((i + 1)) -lt ${#toks[@]} ]; then
    d="${toks[i + 1]/#\~/$HOME}"
    case "$d" in /* | [A-Za-z]:*) base="$d" ;; *) base="$base/$d" ;; esac
  fi
  case "${toks[i]}" in pr-screenshots.mjs* | */pr-screenshots.mjs) break ;; esac
done
for ((i = 0; i < ${#toks[@]}; i++)); do
  case "${toks[i]}" in
    --out) [ $((i + 1)) -lt ${#toks[@]} ] && out="${toks[i + 1]}" ;;
    --out=*) out="${toks[i]#--out=}" ;;
  esac
done
# shortcut: de las variables solo expande $HOME; si un --out usa otra, sumarla acá.
out="${out:-pr-screenshots}"; out="${out/#\~/$HOME}"; out="${out//\$\{HOME\}/$HOME}"; out="${out//\$HOME/$HOME}"
case "$out" in /* | [A-Za-z]:*) dir="$out" ;; *) dir="$base/$out" ;; esac
[ -d "$dir" ] || { echo '{}'; exit 0; }

subir=() iguales=() fallas=()
shopt -s nullglob
for before in "$dir"/before-*.png; do
  case "$before" in *.marcado.png|*.completa.png) continue;; esac
  after="$dir/after-${before##*/before-}"
  [ -f "$after" ] || continue
  slug="${before##*/before-}"; slug="${slug%.png}"
  if ! res="$("$marcador" "$before" "$after" 2>&1)"; then fallas+=("$slug"); continue; fi
  if [ "$res" = sin-cambios ]; then iguales+=("$slug"); continue; fi
  for f in "${before%.png}".{marcado,completa}.png "${after%.png}".{marcado,completa}.png; do [ -f "$f" ] && subir+=("$f"); done
done
[ ${#subir[@]} -gt 0 ] || [ ${#iguales[@]} -gt 0 ] || [ ${#fallas[@]} -gt 0 ] || { echo '{}'; exit 0; }

msg="Hook marcar-capturas: marqué los pares de $dir (recorte con recuadro y pantalla entera)."
[ ${#subir[@]} -gt 0 ] && msg+=" Subí al PR solo estos archivos, no los PNG crudos: ${subir[*]}. El .marcado.png va en la tabla Antes/Después y el .completa.png en un desplegable <details><summary>Ver pantalla completa</summary> debajo."
[ ${#iguales[@]} -gt 0 ] && msg+=" Sin cambios, no van al PR: ${iguales[*]}. Si un paso del escenario falló, iguales no significa sin cambios: revisalo."
[ ${#fallas[@]} -gt 0 ] && msg+=" No se pudieron marcar: ${fallas[*]}."
jq -n --arg m "$msg" '{hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: $m}}'
exit 0
