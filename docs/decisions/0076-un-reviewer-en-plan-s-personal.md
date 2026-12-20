# 0076 — Un solo reviewer en Plan S de un repo personal

Estado: reemplazado por [0084](0084-flujo-continuar.md) (2026-12-20). Aceptado el 2026-12-07. Ajusta 0048 y 0052.

## Contexto

Cada PR pasaba por dos reviewers Opus en high (Standards y Spec), también en un Plan S de un repo personal de
pocos archivos. En la retro del 2026-12-07 el costo del proceso chocaba con la regla de proyectos personales
frugales.

## Decisión

- En Plan S, en un repo que no coincide con ninguna organización, un solo reviewer recibe los dos briefs en un
  mensaje, corre los checks una vez y devuelve dos reportes, bajo `## Standards` y `## Spec`.
- Plan L y los repos de una organización siguen con el par en paralelo.

## Consecuencias

- Un reviewer en vez de dos en el caso más común de los repos personales. Los ejes siguen separados en el
  reporte, pero los mira el mismo agente: puede pasar por alto lo que un segundo agente sin el contexto del
  primero habría visto.
- Se cambió solo esto. Workers en Sonnet y preguntar quién ejecuta solo con más de una rama quedaron afuera.
