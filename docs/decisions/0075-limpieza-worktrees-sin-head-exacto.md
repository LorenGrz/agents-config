# 0075 — La limpieza de worktrees no exige el head exacto del PR

Estado: aceptado (2026-12-07). Ajusta 0030, 0053 y 0065.
Ajustado por [0079](0079-limpieza-ramas-huerfanas.md): también borra las ramas huérfanas sin commits propios.

## Contexto

El 2026-12-07 Loren borró a mano siete worktrees de un repo de trabajo ya terminados. Ni `worktree-cleanup.sh` ni el
`clean_merged` de stack-sync los habían tomado:

- **Base traída tras el merge.** stack-sync trajo `dev` a la rama 7 s después del merge del PR, con la lista de PR abiertos de antes
  del merge, y lo pusheó. Desde ahí el HEAD no era el head del PR y el log repitió «tiene commits que no están en
  el PR» cada 2 minutos durante tres días.
- **Rama en el merge commit.** La rama quedó en el merge commit del PR, que ya está en `dev`: tampoco era el head del PR.
- **Sin PR.** Dos worktrees de QA y dos detached de verificación, sin nada propio: nadie los mira.
- **Restos.** El hook borra con git y deja la entrada en Orca, y una carpeta con solo `.next` queda en disco.
- **Colores de gh.** `CLICOLOR_FORCE=1` está en el entorno de Claude Code (lo heredan sus hooks): `gh` sale con
  códigos ANSI y `jq` no puede leer la respuesta de `gh pr list`, así que el paso del PR mergeado del hook nunca
  daba (verificado el 2026-12-07 con un PR mergeado). stack-sync ya los apagaba; el hook no.

## Decisión

- **Predicado compartido** `config/hooks/worktree-sin-nada-propio.sh <ruta> <base> [<head-del-pr>]`: el
  worktree no tiene nada propio si (a) no hay commits que no sean merges fuera de la base y del head del PR, y
  (b) mergear su HEAD en la base no cambia el árbol de la base. Un commit sin pushear, un revert local o un merge
  resuelto a mano lo conservan.
- **PR mergeado:** el hook y stack-sync borran el worktree si su HEAD es el head del PR **o** si pasa el
  predicado contra `origin/<baseRefName>` del PR.
- **La carrera:** `merge_and_push` vuelve a preguntar el estado del PR antes de mergear; si ya no está abierto,
  no trae la base.
- **Sin PR mergeado o detached:** si pasa el predicado contra `origin/<default>` y lleva 24 h sin uso (mtime de
  `HEAD`, `index` y `logs/HEAD` de su git dir), el hook lo **avisa** en el contexto de la sesión con el comando
  para borrarlo, sin borrarlo (decisión de Loren).
- **Restos, se borran solos:** una carpeta hermana `<repo>-*` que ya no es worktree ni tiene `.git` y solo tiene
  `.next/`, `node_modules/` o `.turbo/` (o está vacía) y no tiene procesos corriendo adentro; y una entrada de
  Orca `<repo>-*` cuya carpeta ya no existe. Vale para todo repo donde corre el hook, no solo en uno.
- **Borrado:** el hook pide primero `orca worktree rm` (sin `--delete-branch`, que falla al reintentar) y, si
  Orca no está o no lo maneja, `git worktree remove`; la rama local se borra con git. `WORKTREE_CLEANUP_ORCA`
  apunta los tests a un Orca falso.
- El hook consulta `gh` sin colores, como stack-sync, y su test los fuerza con `CLICOLOR_FORCE=1`.
- Las ramas remotas sin PR no se tocan: borrarlas sigue pidiendo OK.

## Consecuencias

- Un worktree con PR mergeado y un commit propio posterior se conserva igual que antes.
- Con squash más cambios posteriores de la base sobre las mismas líneas, (b) da distinto y el worktree se queda:
  el lado seguro.
- El aviso de un worktree sin PR se repite en cada sesión hasta que se borre.
- Con los colores apagados, el hook empieza a borrar de verdad los worktrees con PR mergeado en todos los repos. Si
  le gana a stack-sync, borra la rama local y deja la remota.
- Un worktree nuevo, sin commits, en una rama con el mismo nombre que un PR viejo ya mergeado, ahora se borra (y
  stack-sync borra también su rama remota): antes lo protegía la igualdad estricta con el head del PR.
- Verificado sin red por `scripts/test-worktree-cleanup.sh` y `scripts/test-stack-sync.sh`.
