# 0079 — La limpieza borra las ramas huérfanas sin commits propios

Estado: aceptado (2026-12-09). Ajusta 0075.

## Contexto

Orca crea una rama por worktree. Si en esa rama nunca se commitea y el worktree se borra a mano, la rama local
queda: la limpieza solo borraba la rama del worktree que ella misma borraba. Pasó dos veces, el 2026-11-26 y el
2026-12-07, con dos ramas que estaban enteras en `master` y no tenían remoto ni PR.

## Decisión

`worktree-cleanup.sh` también borra con `git branch -D` una rama local que cumple todo esto:

- no es `main`, `master`, `dev` ni `develop`;
- no está checkouteada en ningún worktree;
- ni su punta ni ninguna entrada de su reflog tienen commits fuera de la base (`origin/HEAD`, o `origin/main` u
  `origin/master`): un `reset --hard` puede dejar trabajo apuntado solo por el reflog, que `branch -D` borra;
- no existe `origin/<rama>`;
- su reflog no cambió en 24 h, el mismo umbral que los worktrees sin uso de 0075.

Con `--dry-run` solo la lista.

## Consecuencias

- No se pierde nada: la punta y el reflog de la rama ya están en la base.
- `scripts/test-worktree-cleanup.sh` pasa a correr en el CI (`guard.yml`), porque el hook borra ramas solo.
- Una rama recién creada para empezar algo queda hasta que pasen 24 h sin tocarla. Una que se crea y se deja
  más de un día sin commits ni remoto se borra, y hay que volver a crearla.
