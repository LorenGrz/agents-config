# 0077 — Congelar el setup hasta 2027-01-31

Estado: aceptado (2026-12-07).

## Contexto

En la retro del 2026-12-07 el hub tenía 76 ADR en 376 commits, 54 skills y 17 hooks. Mientras tanto, NestJS y
Next.js, el foco activo del roadmap, seguían pendientes. El sistema para trabajar crecía más rápido que el
trabajo.

## Decisión

- Hasta el 2027-01-31, en agents-config entra un ADR, una skill o un hook nuevo solo si la misma falla pasó dos
  veces en trabajo real.
- La primera vez se anota en `.scratch/` y se sigue trabajando.
- Arreglar lo que ya existe (un bug, un dato que filtra) sigue permitido.
- La regla vive en el perfil (`config/profiles/loren.md`, «Setup freeze»), porque es personal.

## Consecuencias

- Más tiempo para el roadmap y menos reglas nuevas que cargar en cada sesión.
- Algunas fricciones van a durar más, hasta repetirse. El 2027-01-31 se revisa si se extiende, se cambia o se
  levanta.
