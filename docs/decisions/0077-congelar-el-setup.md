# 0077 — Congelar el setup hasta 2027-01-31

Estado: aceptado (2026-12-07).

## Contexto

En la retro del 2026-12-07 el hub tenía 75 ADR en 376 commits, 54 skills y 17 hooks. Mientras tanto, NestJS y
Next.js, el foco activo del roadmap, seguían pendientes. El sistema para trabajar crecía más rápido que el
trabajo.

## Decisión

- Hasta el 2027-01-31, y solo en agents-config, un agente propone un ADR, una skill o un hook nuevo solo si la
  misma falla pasó dos veces en trabajo real. El repo de la organización queda afuera: sus reglas vienen del equipo.
- La primera vez se anota en `~/projects/agents-config/.scratch/setup-freeze/fallas.md`, siempre en el checkout
  principal, porque los worktrees se borran (0075). Antes de proponer algo se busca ahí la falla anterior.
- Siguen entrando lo que Loren pide explícitamente, un ADR que exige el baseline (regla 5) y los arreglos de lo
  que ya existe (un bug, un dato que filtra).
- La regla vive en el perfil (`config/profiles/loren.md`, «Setup freeze»), porque es personal.

## Consecuencias

- Más tiempo para el roadmap y menos reglas nuevas que cargar en cada sesión.
- Algunas fricciones van a durar más, hasta repetirse.
- Pasado el 2027-01-31, el agente se lo recuerda a Loren una vez, para decidir si se extiende, se cambia o se
  levanta.
