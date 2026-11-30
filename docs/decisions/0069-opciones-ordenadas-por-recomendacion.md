# 0069 — Las opciones de carril van ordenadas por recomendación

Estado: aceptado (2026-11-30). Reemplaza el orden fijo de 0025 y 0067 (Continuar · Plan S · Plan L, y
Orquestar · Continuar).

## Contexto

Las dos preguntas de carril tenían un orden fijo y la recomendada se marcaba sin moverla. Loren pidió que
las opciones se ordenen por lo que recomienda el agente: primero la recomendada y después el resto por
prioridad (por ejemplo, Plan S · Continuar · Plan L).

## Decisión

- Las dos preguntas (Continuar · Plan S · Plan L, y Orquestar · Continuar) siguen ofreciendo todas sus
  opciones, pero ordenadas por recomendación: primero la recomendada, con «(Recomendado)» y una línea de
  por qué, y después el resto de la más a la menos adecuada.
- `lane-guard.sh` lo impone: niega una pregunta de carril a la que le falte una opción o cuya primera
  opción no lleve «(Recomendado)».
- Cómo se elige la recomendada no cambia (0040, 0067).

## Consecuencias

- La primera opción es siempre la que el agente aconseja; el orden de las demás lo decide el agente.
- Las copias de la regla en el repo de una org (el `AGENTS.md` del workspace de CX) pueden seguir
  nombrando el orden viejo; mandan la regla del hub y el hook.
