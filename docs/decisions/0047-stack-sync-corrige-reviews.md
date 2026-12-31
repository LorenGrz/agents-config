# 0047 — stack-sync abre un Claude para corregir lo que pide una review

Estado: aceptado (2026-11-20). Ajusta 0045. Ajustado por 0058.

## Contexto

El 2026-11-20 llegó una review con cambios pedidos en un PR de un repo de trabajo (un badge armado a mano, un test que pasó de
CRLF a LF y una línea vieja en la descripción). Loren pidió que, con Orca abierto, una review en sus PR abra sola
una sesión que la corrija, como ya pasa con los conflictos. Una review nueva cambia el `updated_at` del PR, así
que el precheck con ETag de 0045 ya la detecta sin consultas de más.

## Decisión

- La lista de PR abiertos trae también `author` y `reviews`. Por cada PR propio, la review más nueva de otra
  persona en estado `CHANGES_REQUESTED` o `COMMENTED` abre un Claude en el worktree del PR con
  `orca agent launch --worktree path:<worktree>`, una vez por review (marca `review-<repo>-<pr>-<id>`).
- Va después de la sincronización con la base, para que el agente arranque sobre la rama al día. Si en esa
  corrida el PR tiene un agente de conflicto abierto, no se abre el de review: la próxima corrida lo abre.
- El brief: leer la review y los comentarios en líneas, cada punto como commits nuevos, conservar los fines de
  línea de cada archivo (`git diff --numstat` contra `--ignore-cr-at-eol`), solo lint de lo tocado y los tests
  relacionados, push sin force. No contesta ni resuelve la review, no vuelve a pedirla, no edita el PR (un cambio
  de título o descripción lo deja escrito) y no toca Jira ni Slack. Deja punto por punto qué cambió y qué no.
- Valen las mismas condiciones que para mergear: un worktree con cambios sin commitear o fuera de la punta del
  PR se saltea, y la review se toma cuando quede limpio. Un PR con review y sin worktree local se avisa una vez (cambió el 2026-12-31, ver abajo).
- Ajuste del 2026-12-22, pedido por Loren: en dos PR el agente contestó que las capturas y un texto de la descripción
  los hacía Loren, y no se enteró.
  - Si la review pide cambiar la descripción o sumar capturas, el agente lo hace. El título sigue sin tocarse.
  - Lo que depende de Loren se le pregunta con `AskUserQuestion`, después de un aviso «Te toca: PR #N»; Orca marca la
    pestaña como en espera. Vale para los tres agentes (review, conflictos y CI).
  - En el PR no se escribe que algo «lo hace Loren»: ese punto se contesta con la respuesta ya aplicada.
- Ajuste del 2026-12-31, pedido por Loren: un PR sin worktree quedó dos días con una review sin corregir y un conflicto
  sin resolver. El conflicto no se anotaba y la segunda review de la misma persona repetía el aviso de la primera, así
  que no se mostró.
  - Sin worktree local, stack-sync lo crea (`<checkout principal>-pr-<n>`, con los `.env` que git ignora) y sigue el flujo
    de siempre. Solo si hay algo para hacer: review nueva, conflicto, CI en rojo o el PR de abajo ya no está abierto.
  - Las dependencias las instala el agente si las necesita: el precheck tiene 5 minutos.
  - Si no lo puede crear, avisa una vez por review o por motivo. La limpieza lo borra al mergear, como a los demás.

## Consecuencias

- Una review se empieza a corregir en hasta 2 minutos, dentro del horario de la automatización y con Orca abierto.
- Una review que solo comenta (por ejemplo, un «está bien») también abre un agente; si no hay nada que cambiar,
  lo dice y no commitea.
- Los comentarios sueltos del PR: ver 0058.
