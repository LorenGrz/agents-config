# 0086 — Orquestar se pregunta solo con más de un repo

Estado: aceptado (2026-12-22). Ajusta 0084 (la segunda pregunta de carril).

## Contexto

Con 0084 toda tarea no trivial hacía dos preguntas: Continuar / Encuesta y Continuar / Orquestar. En repos
personales de un solo proyecto la segunda aparecía aunque no tuviera sentido: la sesión principal ya tiene el
contexto del único repo. Loren pidió (2026-12-22) que con un solo repo no aparezca, y que con más de uno sí se
consulte si trabajar en paralelo.

## Decisión

- Una tarea que toca un solo repo, tenga una rama o varias, lleva solo la pregunta Continuar / Encuesta.
- La pregunta Continuar / Orquestar aparece solo cuando la tarea toca más de un repo (por ejemplo, front y back).
- Se impone con la regla escrita (`config/AGENTS.md`, `config/CLAUDE.md`). `lane-guard.sh` no cambia: ya
  acepta una pregunta de carril sola y no puede saber con certeza cuántos repos toca la tarea.

## Consecuencias

- Una pregunta menos en el caso más común.
- Varios tickets del mismo repo ya no se reparten en líderes en paralelo salvo que Loren lo pida.
