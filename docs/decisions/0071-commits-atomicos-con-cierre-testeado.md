# 0071 — Commits atómicos y un cierre testeado por funcionalidad

Estado: aceptado (2026-11-30). Ajusta 0068 (un commit por funcionalidad) y 0061 (los subagentes no corren tests).

## Contexto

Con 0068 cada funcionalidad era un commit, y con 0061 ni workers ni líderes corrían tests: los corría el
revisor Standards con el CI. Loren pidió más seguimiento del recorrido (commits más chicos) sin que los
subagentes compilen o testeen todo el tiempo, y que cada funcionalidad termine probada por quien la hizo.

## Decisión

- Mientras trabajan, workers y líderes commitean atómico: un cambio lógico por commit, sin compilar ni correr
  nada por cada uno.
- Al terminar una funcionalidad la cierran: corren solo sus tests (los que escribieron o tocaron), se
  autorrevisan con las skills de review del repo, arreglan lo que falle y lo commitean como commit de cierre
  (`test(<scope>): <funcionalidad> lista`, con los tests corridos y su resultado en el cuerpo). Sin nada que
  arreglar, el cierre es un commit vacío: el recorrido queda en la historia.
- Nunca lint, typecheck, build ni la suite entera: eso lo corre una vez el revisor Standards con el CI (0061).
- La sesión principal también puede commitear (por ejemplo, un arreglo trivial). La revisión profunda final
  (Standards y Spec) la sigue lanzando el orquestador.

## Consecuencias

- Más commits por PR; con squash al mergear, `dev` sigue teniendo uno por PR.
- Algún commit intermedio puede no compilar: `git bisect` se hace sobre los commits de cierre.
- Cada funcionalidad llega a la revisión con sus tests ya corridos por quien la hizo.
