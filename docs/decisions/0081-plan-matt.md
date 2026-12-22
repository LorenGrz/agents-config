# 0081 — Plan Matt reemplaza a Plan S y Plan L

Estado: reemplazado por [0084](0084-flujo-continuar.md) (2026-12-20). Aceptado el 2026-12-11. Reemplaza las lanes de 0022, la entrevista solo en Plan L de 0031 y el Plan L de
0052; ajusta 0025, 0040 y 0076.

## Contexto

Loren pidió (2026-12-11) sacar el Plan L entero y que el Plan S pase a llamarse **Plan Matt**: que empiece con un
grill y se resuelva con ponytail. El Plan L (spec y tickets en `.scratch/`, un `worker` por ticket, un líder por
repo, skill `plan-l`) no se estaba usando como carril propio, y el Plan S sin entrevista dejaba supuestos sin
preguntar.

## Decisión

- **Dos lanes:** la pregunta de carril ofrece exactamente **Continuar** (directo) y **Plan Matt** (grill y plan
  corto con ponytail), la recomendada primero (0069). Después sigue la pregunta Orquestar / Continuar (0040).
- **Plan Matt:** `EnterPlanMode`, entrevista con `mattpocock-skills:grilling` (una pregunta por vez, hasta que no
  quede nada por suponer), plan corto (archivos, cambio, check) y ejecución con `ponytail:ponytail`; subagentes
  solo cuando el trabajo los pide.
- **Sin Plan L:** se borra la skill `plan-l`. `to-spec`, `to-tickets`, `implement-spec` y `wayfinder` quedan
  disponibles solo cuando el usuario los invoca; el bloque «Issue tracker» de `.scratch/` sigue para ellos.
- **Revisión:** sin cambios en los ejes; el reviewer único de 0076 aplica al Plan Matt en un repo personal.
- `lane-guard.sh` niega una pregunta de carril que no ofrezca Continuar y Plan Matt (una con las viejas Plan S o
  Plan L también), y un `ExitPlanMode` sin grilling cuando en la sesión se eligió Plan Matt. Ya no sigue la última
  lane elegida: la respuesta de Orquestar / Continuar también dice «Continuar».

## Consecuencias

- Todo plan pasa por la entrevista: cuesta más preguntas que el viejo Plan S, a cambio de no suponer.
- Un trabajo grande que cruza repos ya no tiene spec y tickets automáticos: se usa Orquestar (un líder por rama)
  o el usuario invoca `to-spec` y `to-tickets` a mano.
- Los ADR anteriores no se reescriben; donde nombran Plan S o Plan L, manda este.
