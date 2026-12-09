# 0072 — stack-sync: qa es una rama fija

Estado: aceptado (2026-12-01). Ajusta 0032 y 0049.

## Contexto

stack-sync tomaba como rama fija solo el trunk, `main` y `master`; cualquier otra base era la rama de un PR
apilado. En un repo de trabajo, un hotfix va a `qa`, y `qa` tiene PR mergeados a `main` (los pases a producción). Para uno de esos hotfixes,
stack-sync leyó «el PR de abajo (qa) se mergeó a main»: mergeó `origin/main` en la rama y cambió la base a `main`,
y lo repitió en cada pasada aunque se la volviera a poner en `qa`.

## Decisión

- `qa` es una rama fija, como el trunk, `main` y `master` (`fixed_branch` en `scripts/stack-sync.sh`): un PR que
  apunta a ella nunca se retargetea ni recibe otra rama que no sea `qa`.
- Con base `qa` vale lo mismo que con el trunk: se trae `origin/qa` solo si choca o si es el próximo a mergearse.

## Consecuencias

- Un hotfix a `qa` queda en `qa` hasta que alguien lo cambie a mano.
- Otra rama de ambiente con otro nombre (`staging`, `release`) se sigue leyendo como apilada: se suma a
  `fixed_branch` cuando aparezca.
