# 0070 — Las decisiones de criterio van al usuario; las de proceso, no

Estado: aceptado (2026-11-30). Complementa 0031 (Plan S sin entrevista) y 0039 (Orquestar).

## Contexto

En un ticket el agente tomó tres decisiones de criterio sin preguntar (sacar del alcance el 413, que el
bloqueado solo se marque, el texto del 403), y en otro un líder decidió cosas fuera de su brief (liberar
la reserva ante un fallo ambiguo, bloquear la prueba de roles sin tope con la base caída). Loren pidió que
esas decisiones siempre se le pregunten. Antes (2026-11-25) había pedido no confirmar pasos del proceso de
orquestar, y eso sigue.

## Decisión

- Lo que cambia comportamiento del producto o alcance no se decide en silencio: un criterio que el ticket
  deja abierto (antes del plan) y cada decisión de un líder o worker fuera de su brief (al entregar, antes
  de la revisión) se preguntan al usuario en una sola tanda de `AskUserQuestion`, con la recomendada primero
  (0069).
- Las preguntas de proceso (cómo correrlo, con qué herramienta, una duda de un líder que el plan aprobado ya
  contesta) las responde la sesión padre con su recomendación, sin preguntar.

## Consecuencias

- Una pregunta más por ticket cuando hay criterio abierto; a cambio, nada del producto cambia sin el OK
  del usuario.
- Los briefs siguen pidiendo «decisiones fuera del brief» en la entrega: son la entrada de esa tanda.
