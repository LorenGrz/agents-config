# 0080 — Los hooks corren en Windows con Git Bash

Estado: aceptado (2026-12-10). Ajusta 0065 y 0075.

## Contexto

El setup se instaló en una PC con Windows 11 (Claude Code nativo, que corre los hooks con Git Bash). Todo estaba
pensado para Linux y macOS, y en Windows se rompía de formas que no avisan:

- Claude Code manda las rutas como `C:\x\y`. `format-file.sh` subía con `dirname` hasta `/`, que una ruta de
  Windows nunca alcanza (`C:` o `.` son puntos fijos): cada edición esperaba el timeout del hook.
- Git escribe las rutas como `C:/x/y` y bash como `/c/x/y`. `worktree-cleanup.sh` comparaba las dos, así que no
  reconocía el worktree de la sesión y no lo protegía.
- `/proc` de MSYS solo ve los procesos de MSYS. Un `node` nativo (un dev server) no aparece: `worktree-frenar.sh`
  y `runs_inside` contestaban "no corre nada". `ps -o` no existe en MSYS.
- `jq.exe` termina las líneas con CRLF. En un `while read` el CR queda pegado a cada valor: una ruta con CR "no
  existe", y la limpieza le pidió a Orca quitar un worktree vivo.
- `ln -s` de Git Bash copia en vez de enlazar, salvo con `MSYS=winsymlinks:nativestrict` y el Modo
  desarrollador: una copia no sigue `git pull`.

## Decisión

Windows se soporta con Git Bash; los hooks detectan Windows con `$OSTYPE` (`msys*` o `cygwin*`), que no depende
del PATH.

- `install.sh`, en Windows: exporta `MSYS=winsymlinks:nativestrict`, prueba un symlink y corta si no hay Modo
  desarrollador; exige `jq` y escribe `~/.local/bin/jq`, que corre `jq.exe -b` (LF) buscándolo en el PATH en cada
  llamada. Así ningún hook tiene que acordarse del CR.
- Rutas: los hooks pasan a la forma que usan sus pares. `format-file.sh` convierte con `cygpath -u` y su `find_up`
  corta cuando `dirname` deja de cambiar; `worktree-cleanup.sh` y `worktree-frenar.sh` usan `pwd -W` (`C:/x/y`)
  para compararse con git, y la limpieza normaliza con `cygpath -m` las rutas que lista Orca.
- Procesos: `worktree-frenar.sh` cuenta como adentro un proceso de MSYS con el cwd adentro (por `/proc`, pasado a
  PID de Windows con `/proc/<pid>/winpid`) o un proceso nativo cuya línea de comandos nombra la carpeta (por
  PowerShell, `Win32_Process`), salvo él mismo, sus padres y sus subshells; frena con `taskkill` (`/T`, después
  `/F`). Si no puede listar, contesta que hay algo corriendo. `runs_inside` contesta que sí, como en macOS.
- `worktree-cleanup.sh` tiene 30 s de presupuesto en Windows (10 en el resto): cada consulta de procesos cuesta
  unos 2 s.
- stack-sync (2026-12-11): el lock es un `mkdir` (Git Bash no trae `flock`; uno de más de 10 min es de una corrida
  matada y se toma como colgado); el aviso de escritorio va por `scripts/notify.sh` (`notify-send`, o un toast con
  `powershell.exe`); `orca-setup.sh` registra el repo con `pwd -W` y corre el precheck con el `bash.exe` de Git por
  ruta completa, porque el del PATH de Windows es el de WSL. Su test pasa la carpeta temporal a `cygpath -m`, la
  forma de las rutas de git, y corre en Git Bash.
- orca-settings (2026-12-16): `orca-setup.sh` corre Python como `py -3 -X utf8` (`python3` es el alias de la
  Microsoft Store, y sin modo UTF-8 `open()` lee en cp1252); `orca-settings.py` busca la base de Orca en
  `%APPDATA%/orca`, ve un Orca abierto con `tasklist` y pone como hook `archive` el `bash.exe` de Git por ruta
  completa, como el precheck. En Windows el paso 4 muestra el diff de las preferencias y aplica solo los hooks
  (`orca-settings.py hooks`): las exportadas en Linux traen el tema de Omarchy y fuentes que Windows no tiene.
- Generados (2026-12-16): `gen-plugin.sh --check` y `gen-intents.sh --check` comparan sin los CR, porque el
  checkout de Windows tiene CRLF y fallaban sobre `master` limpio; con `core.hooksPath .githooks` (README) el
  pre-commit los corre y frenaba todo commit.
- Here-strings (2026-12-23): el bash de Git se cuelga con un `<<<` de entre 65536 y unos 65650 bytes, porque lo
  escribe entero en un pipe antes de lanzar al lector y en ese rango no entra. La lista de worktrees de Orca llegó a
  65565 bytes y `worktree-cleanup.sh` trabó el arranque de las sesiones. `install.sh`, en Windows, aplica
  `config/settings.windows.jq` sobre `settings.base.json`: `BASH_COMPAT=5.0` en `env`, con el que bash usa un archivo
  temporal (unos 5 ms más por here-string), y 60 s de `timeout` en los hooks de SessionStart. Un script que no corre
  Claude Code (stack-sync desde Orca) no recibe esa variable.

## Consecuencias

- Requisitos en Windows: Git for Windows, `jq` (winget), Modo desarrollador y `~/.local/bin` antes que la carpeta
  de `jq.exe` en el PATH.
- Un proceso nativo con el cwd adentro pero sin la carpeta en su línea de comandos no se ve (Windows no deja leer
  el cwd de otro proceso). Windows igual bloquea borrar una carpeta que es el cwd de un proceso, así que
  `git worktree remove` falla en vez de dejarla a medias.
- En Windows nunca se borra una carpeta sobrante con solo caché (`runs_inside` siempre dice que sí): se reporta.
- Los tests de `format-file`, `worktree-frenar`, `worktree-cleanup`, `stack-sync`, `orca-setup`, `orca-settings` y
  `gen-check-crlf` corren también en Git Bash, con casos propios
  de Windows. El resto de la suite todavía falla en Windows por el propio harness (symlinks, CRLF, `/proc`); el CI
  sigue en Linux.
