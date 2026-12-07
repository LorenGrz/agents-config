# 0074 — El Standards también recibe las vistas previas de capturas

Estado: aceptado (2026-12-07). Ajusta 0048 (el reviewer recibe solo el diff y el ticket).

## Contexto

En la retro del 2026-12-07, unas 7 correcciones visuales de Loren no las vio ningún revisor: la revisión de UI
nunca miró una captura ni el navegador. El hilo común era «como las otras tablas o páginas»: una pantalla
cambiada que no se parece a su hermana. Con solo el diff, el Standards no puede verlo.

## Decisión

- Cuando el PR cambia algo visible y su flujo saca capturas antes y después, se sacan antes de la revisión, sin
  subirlas, y el Standards recibe las rutas absolutas de sus vistas previas.
- El Standards lee cada una una vez y compara cada pantalla cambiada con otra parecida de la app (otra tabla,
  otra barra de filtros): alineación, color de texto, área de hover y filtros agrupados. Una diferencia sin
  explicación es un hallazgo.
- Si un arreglo de la revisión cambia algo visible, las capturas se sacan de nuevo, y al PR se suben las ya
  revisadas.
- Va en `config/AGENTS.md`, `review-handoff`, el agente `reviewer` y el hook `orquestar.sh`. La forma de
  sacarlas y subirlas es de cada repo u org.

## Consecuencias

- La revisión de un PR de UI gasta los tokens de unas imágenes reducidas (JPEG, una lectura cada una).
- Las capturas se sacan antes de la revisión: si la revisión cambia algo visible, se sacan dos veces.
- El Spec sigue recibiendo solo el diff y el ticket.
