#!/usr/bin/env bash
# worktree-sin-nada-propio.sh <ruta> <ref-base> [<head-del-pr>]: sale 0 si el HEAD del worktree no tiene nada que no esté ya en
# <ref-base> (ADR 0075). Lo usan worktree-cleanup.sh y stack-sync.sh para decidir si un worktree terminó aunque su
# HEAD no sea el head del PR: un merge de la base hecho después del merge del PR (cx-923, 2026-12-04) o la rama
# parada en el merge commit (cx-943) no dejan nada propio.
#   a. ningún commit que no sea un merge, fuera de la base y del head del PR (con squash, los commits del PR no
#      están en la base): un commit sin pushear, o un revert local, lo conserva;
#   b. mergear el HEAD en la base no cambia su árbol: un merge que resolvió algo a mano también lo conserva.
# No hace fetch: con una base vieja, (b) da distinto y el worktree se queda, que es el lado seguro.
set -uo pipefail
ruta="${1:-}" base="${2:-}" pr="${3:-}"
[ -n "$ruta" ] && [ -n "$base" ] || exit 2
git -C "$ruta" rev-parse -q --verify "$base^{commit}" >/dev/null 2>&1 || exit 1
propios="$(git -C "$ruta" rev-list --no-merges -n1 HEAD "^$base" ${pr:+"^$pr"} 2>/dev/null)" || exit 1
[ -z "$propios" ] || exit 1
arbol="$(git -C "$ruta" merge-tree --write-tree "$base" HEAD 2>/dev/null)" || exit 1
[ "$arbol" = "$(git -C "$ruta" rev-parse "$base^{tree}")" ]
