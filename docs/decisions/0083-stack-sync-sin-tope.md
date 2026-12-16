# 0083 — stack-sync sin tope de intentos: corre solo en horario laboral

Estado: aceptado (2026-12-16). Ajusta 0050: se va el tope de 2 intentos por PR y por día.

## Contexto

El tope de 0050 contaba cada agente lanzado, también los que resolvían y pusheaban bien. El 2026-12-16, un PR del
trabajo tuvo dos conflictos con `dev` resueltos y pusheados a las 11:00 y 11:12; a las 14:40 `dev` volvió a
chocar y stack-sync no abrió un tercer agente («ya hubo 2 intentos automáticos hoy»). El PR quedó con conflictos sin
aviso visible hasta que Loren lo vio. Loren pidió que no haya tope y que el límite sea el horario.

## Decisión

- Sin tope de intentos por PR y por día. Lo que acota los agentes es el horario de la automatización de Orca:
  `*/2 9-17 * * 1-5` (lunes a viernes, de 9 a 18, zona `America/Buenos_Aires`).
- Siguen igual: un agente por worktree a la vez (marca de ocupado), un lanzamiento por (PR, commit base) en
  conflictos, por (PR, commit head) en CI rojo y por review o comentario.
- El conteo del día queda solo para elegir el modelo: el primer agente del día en un PR va en Sonnet (conflictos y CI)
  y los siguientes en Opus en high; las reviews, siempre Opus.

## Consecuencias

- Un PR al que `dev` le choca varias veces en el día se resuelve cada vez, sin esperar a Loren.
- Un agente que pushea y vuelve a romper el CI puede abrir otro por cada commit nuevo dentro del horario; fuera de
  horario no corre nada.
