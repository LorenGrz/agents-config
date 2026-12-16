# 0073 — Ramas anidadas sobre el PR propio abierto

Estado: aceptado (2026-12-04). Reemplaza 0054.

## Contexto

0054 prohibió apilar porque un PR contra una rama que no es la base no corre el CI. En la práctica frenaba:
un ticket que necesitaba el código de otro PR propio sin mergear tenía que esperar ese merge o viajar en el
mismo PR. En los repos de trabajo los PR a `dev` pasaron a mergearse con merge commit, y con merge commit una
rama sacada de otra no conflictúa después del merge de la de abajo.

## Decisión

- La rama sale de la base, salvo que la tarea necesite código de un PR propio abierto: entonces sale de la rama
  de ese PR (la punta de la cadena) y su PR apunta a esa rama. Nunca sobre el PR de otro.
- Solo en repos que mergean a la base con merge commit. Los repos de `project-init` (squash, `gh-flow.sh`)
  siguen su propio flujo, que pisa la sección Git.
- Un anidado no tiene CI hasta que su base es la rama fija: se mantiene al día con la rama de abajo, se mergea
  de abajo hacia arriba, y al mergearse el de abajo se retargetea a la base, trae `origin/<base>` y pushea.
- Si el PR de abajo se cierra sin mergear, el de arriba pasa a la base de ese PR (2 cerrado: 3 pasa a 1); sus
  commits siguen en la rama de arriba, porque salió de ella, y el aviso pide decidir si van. `stack-sync` lo hace.
- Una rama con un PR abierto encima (de cualquiera) no se borra: GitHub cierra ese PR y no se reabre. Primero
  se retargetea el de arriba. `stack-sync` lo verifica con `gh pr list --base` y, si gh no contesta, no borra.
- `stack-sync.sh` retargetea antes de pushear: cambiar la base solo no dispara el CI, y con el push primero el PR
  quedaba en la base sin CI.
- `stack-sync.sh` no abre el agente de CI en rojo (ADR 0048) en un PR anidado (2026-12-11): ahí no hay CI que
  valga, y hay checks que fallan a propósito mientras la base no es una rama fija (el «Camino dev → qa → main» de
  un producto de la organización). Lo arregla cuando el PR pasa a la base.
- Va en `config/AGENTS.md` (Git), el hook `orquestar.sh` y `github-usage`; cada org lo repite en sus políticas.

## Consecuencias

- Un ticket dependiente arranca sin esperar, y la review ve solo su cambio.
- Hasta llegar a la base, el anidado depende de los checks locales (el riesgo de 0054, acotado: el de abajo tiene CI).
- Un squash a la base rompe la cadena de arriba.
