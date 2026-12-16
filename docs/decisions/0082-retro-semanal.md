# 0082 — Retro semanal automática por sistema

Estado: aceptado (2026-12-16). Ajusta el «solo propone» de la `retro` de Matt Pocock y exime de la regla 6 del
baseline el push y el PR de esta automatización.

## Contexto

Loren pidió (2026-12-16) una retro por semana, con la skill `retro` de Matt, que mire las sesiones anteriores, encuentre
dónde se trabaron los agentes y optimice los hooks y scripts, sin romper nada cuando cambie a la PC con Linux e
instale sus repos de configuración. La `retro` original revisa una sola sesión y solo propone. Las sesiones de
una semana pesan cientos de MB (en la PC con Windows, 236 archivos la semana del 2026-12-16), y hay trabas que
solo pasan en un sistema (ADR 0080).

## Decisión

- **Automatización de Orca `retro-semanal`**, los viernes a las 17:00 (hora de la PC), con el provider claude en
  el checkout de agents-config y un margen de 10 h para una corrida perdida; `scripts/orca-setup.sh` la crea o
  la actualiza en cada sistema. El prompt carga la skill `retro-semanal`, que tiene el procedimiento.
- **Digest primero**: `scripts/retro-digest.mjs` (Node, sin dependencias) resume las sesiones de Claude Code y de
  Codex de los últimos 7 días: costo y errores por hook, errores de herramientas repetidos y las sesiones con más
  fricción. El agente abre solo esas sesiones, en el punto del error.
- **Repos de configuración**: agents-config y los que lista `~/.config/retro-semanal/repos`, que no se commitea
  (como `~/.config/stack-sync/config`): este repo es público y no nombra los de una organización.
- **Cada sistema arregla lo suyo**: un arreglo aplicado solo agrega o cambia líneas que corre su sistema (`$OSTYPE`
  `msys*` o `cygwin*` para Windows, el resto para Linux), tests incluidos. Una línea que corren los dos sistemas,
  los settings y el texto de las skills o los `AGENTS.md` quedan como propuesta en el reporte. Lo nuevo en
  agents-config sigue el congelamiento de 0077.
- **Push y PR sin preguntar** (Loren lo eligió): la automatización pushea una rama `fix/retro-<fecha>-<sistema>`
  y abre un PR por repo, después de un reviewer con los dos ejes (0076). En un repo público pushea solo si
  `leak-guard.sh` pasa con una blocklist cargada. Nunca mergea. El reporte y el aviso salen antes de los PR,
  por si una guarda pide el OK.

## Consecuencias

- El CI de agents-config corre en Linux: un PR hecho en Windows prueba ahí que no se rompió el lado de Linux en lo
  que la suite cubre. Un repo de configuración sin CI no tiene esa red: queda en la revisión y en la regla de
  aislamiento.
- Un arreglo que necesita tocar código compartido no sale solo: espera la decisión de Loren en el reporte.
- Solo corre con la PC prendida y Orca abierto; pasadas las 10 h de margen, esa semana se pierde.
- En una PC sin blocklist (`scripts/orgs.sh` la arma), agents-config no recibe PR: sus arreglos
  quedan como propuesta.
- La lectura de Codex sigue su formato de rollout y no se probó con sesiones reales (en Windows no hay).
