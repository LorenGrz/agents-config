#!/usr/bin/env bash
# worktree-frenar.sh: frena lo que corre dentro de un worktree antes de borrarlo (ADR 0065).
# Un dev server vivo (next dev) vuelve a escribir archivos mientras se borra la carpeta, y el worktree queda a
# medias: fuera de git pero con la carpeta en disco (pasó el 2026-11-25).
#
#   worktree-frenar.sh [<ruta>]            frena con TERM y después KILL; sale 1 si algo no se deja frenar
#   worktree-frenar.sh --listar [<ruta>]   solo lista los procesos; sale 1 si hay alguno
#
# La ruta sale de $ORCA_WORKTREE_PATH (hook `archive` de Orca, que no borra si el hook falla), del argumento o
# del directorio actual. Frena los procesos cuyo directorio de trabajo está adentro, salvo este script y sus
# padres. Nunca corre sobre el worktree principal; fuera de git no hace nada.
#
# Windows (Git Bash, ADR 0080): /proc solo ve los procesos de MSYS (bash, sleep), no los nativos (node, un dev
# server), y Windows no deja leer el directorio de trabajo de otro proceso. Ahí cuenta como "adentro" un proceso de
# MSYS con el cwd adentro (por /proc) o un proceso nativo cuya línea de comandos nombra la carpeta (un dev server
# corre node_modules/... de adentro). Todo se maneja por PID de Windows y se frena con taskkill. Si no se puede
# listar, se responde que hay algo corriendo: ante la duda no se borra. Un `node dist/index.js` con el cwd adentro no
# nombra la carpeta: --listar además la renombra y la vuelve a su nombre, que en Windows falla si algo la usa (ADR 0087).
set -uo pipefail

listar=0
[ "${1:-}" = --listar ] && { listar=1; shift; }
win=0
case "${OSTYPE:-}" in msys* | cygwin*) win=1 ;; esac  # Git Bash; $OSTYPE needs no PATH
dir=$(cd "${ORCA_WORKTREE_PATH:-${1:-$PWD}}" 2>/dev/null && pwd -P) || { echo "worktree-frenar: no existe la ruta" >&2; exit 1; }
# En Windows, además, la ruta como la escriben git y los procesos nativos (C:/x/y), no como la ve bash (/c/x/y)
windir=""; [ $win -eq 1 ] && windir=$(cd "$dir" && pwd -W)
gitdir=$(git -C "$dir" rev-parse --absolute-git-dir 2>/dev/null) || { [ $listar -eq 1 ] || exit 0; gitdir=""; }
if [ -n "$gitdir" ] && [ "$gitdir" = "$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir)" ]; then
  echo "worktree-frenar: $dir es el worktree principal, no lo toco" >&2
  exit 1
fi
cd /  # desde afuera: así los subprocesos de este script no cuentan como algo que corre adentro

protegidos=" $$ "
p=$$
while [ "${p:-0}" -gt 1 ]; do
  if [ $win -eq 1 ]; then p=$(cat "/proc/$p/ppid" 2>/dev/null); else p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' '); fi
  protegidos+="$p "
done

# win_procesos: "pid<TAB>comando" por cada proceso nativo que nombra la carpeta (con / o \, sin importar mayúsculas),
# salvo este script y sus padres por PID de Windows (el bash que lo corre recibió la ruta como argumento) y toda
# copia de este script: en MSYS cada subshell $(...) es otro proceso de Windows con la misma línea de comandos, que
# nombra la carpeta y no es padre. La ruta y el PID propio van por el entorno, así la consulta no se nombra a sí misma.
# Sale 2 si no puede listar.
win_procesos() {
  local out
  out=$(WF_DIR="$windir" WF_SELF="$(cat "/proc/$$/winpid" 2>/dev/null)" powershell.exe -NoProfile -NonInteractive -Command '
    try { $all = @(Get-CimInstance Win32_Process -ErrorAction Stop) } catch { exit 2 }
    $byId = @{}; foreach ($p in $all) { $byId[[int]$p.ProcessId] = $p }
    $skip = @{}; $skip[[int]$PID] = 1
    $id = 0; [void][int]::TryParse("$env:WF_SELF", [ref]$id)
    while ($id -gt 0 -and -not $skip.ContainsKey($id)) {
      $skip[$id] = 1; $id = if ($byId.ContainsKey($id)) { [int]$byId[$id].ParentProcessId } else { 0 }
    }
    $d = $env:WF_DIR.TrimEnd("/").ToLowerInvariant(); $b = $d.Replace("/", "\")
    foreach ($p in $all) {
      $c = "$($p.CommandLine)"; $l = $c.ToLowerInvariant()
      if ($l -and -not $skip.ContainsKey([int]$p.ProcessId) -and -not $l.Contains("worktree-frenar.sh") -and
          ($l.Contains($d) -or $l.Contains($b))) { "{0}`t{1}" -f $p.ProcessId, $c }
    }
    exit 0') || return 2
  printf '%s' "$out" | tr -d '\r'
}

# adentro: los PID de lo que corre adentro (en Windows, PID de Windows), uno por línea; sale 2 si no puede saberlo
adentro() {
  local pid cwd lista
  if [ -d /proc/self ]; then
    for pid in /proc/[0-9]*; do
      cwd=$(readlink "$pid/cwd" 2>/dev/null) || continue
      case "$cwd" in
        "$dir" | "$dir"/*)
          [[ $protegidos == *" ${pid#/proc/} "* ]] && continue
          if [ $win -eq 1 ]; then cat "$pid/winpid" 2>/dev/null; else echo "${pid#/proc/}"; fi ;;
      esac
    done
    if [ $win -eq 1 ]; then
      lista=$(win_procesos) || return 2
      [ -z "$lista" ] || cut -f1 <<<"$lista"
    fi
  else  # macOS: sin /proc
    lsof -a -d cwd -Fpn 2>/dev/null | awk -v d="$dir" '
      /^p/ { pid = substr($0, 2) }
      /^n/ { n = substr($0, 2); if (n == d || index(n, d "/") == 1) print pid }' |
      while read -r pid; do [[ $protegidos == *" $pid "* ]] || echo "$pid"; done
  fi
  return 0
}
# en_uso: Windows no deja renombrar una carpeta que es el cwd de un proceso. Si no se puede volver al nombre original en
# el primer intento (algo la abrió en el medio), se insiste.
en_uso() {
  local prueba="$dir.en-uso-$$"
  mv -T "$dir" "$prueba" 2>/dev/null || return 0
  for _ in 1 2 3 4 5 6 7 8 9 10; do mv -T "$prueba" "$dir" 2>/dev/null && return 1; sleep 0.5; done
  echo "worktree-frenar: $dir quedó como $prueba, no pude devolverle el nombre" >&2
  return 0
}
mostrar() {
  if [ $win -eq 1 ]; then
    for pid in $1; do echo "  $pid $(tasklist //FI "PID eq $pid" //FO CSV //NH 2>/dev/null | cut -d, -f1 | tr -d '"\r')"; done
  else
    for pid in $1; do echo "  $pid $(ps -o args= -p "$pid" 2>/dev/null | cut -c1-100)"; done
  fi
}
# frenar <TERM|KILL> <pids>: en Windows, taskkill sin /F pide cerrar y con /F fuerza; /T incluye los hijos
frenar() {
  local senal=$1 pid; shift
  if [ $win -eq 1 ]; then
    for pid in $*; do
      if [ "$senal" = KILL ]; then taskkill //F //T //PID "$pid" >/dev/null 2>&1; else taskkill //T //PID "$pid" >/dev/null 2>&1; fi
    done
  else
    # shellcheck disable=SC2048,SC2086  # un PID por palabra
    kill "-$senal" $* 2>/dev/null
  fi
}

pids=$(adentro | sort -u); [ $? -eq 2 ] && { echo "worktree-frenar: no pude listar los procesos de $dir; no se borra" >&2; exit 1; }
if [ -z "$pids" ]; then
  if [ $listar -eq 1 ] && [ $win -eq 1 ] && en_uso; then echo "worktree-frenar: algo usa $dir (Windows no la deja renombrar)"; exit 1; fi
  exit 0
fi
if [ $listar -eq 1 ]; then
  echo "worktree-frenar: corre algo en $dir:"; mostrar "$pids"; exit 1
fi
echo "worktree-frenar: frenando lo que corre en $dir:"; mostrar "$pids"
frenar TERM $pids
for _ in 1 2 3 4 5 6 7 8 9 10; do
  sleep 0.5
  pids=$(adentro | sort -u); [ $? -eq 2 ] && break
  [ -z "$pids" ] && exit 0
done
# Lo que ignoró TERM. Se repite por los hijos que quedan huérfanos un instante.
for _ in 1 2 3 4 5; do
  frenar KILL $pids
  sleep 0.5
  pids=$(adentro | sort -u); [ $? -eq 2 ] && continue
  [ -z "$pids" ] && exit 0
done
echo "worktree-frenar: no se pudieron frenar: $pids" >&2
exit 1
