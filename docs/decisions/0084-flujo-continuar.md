# 0084 — Flujo Continuar: la sesión principal trabaja, tests chicos y cierre automático en repos personales

Estado: aceptado (2026-12-20). Reemplaza 0081 (Plan Matt) y 0076 (reviewer único en Plan S); ajusta 0023
(PonyTail), 0048 y 0052 (dos reviewers), 0061 y 0071 (quién corre los checks) y la regla 6 del baseline para
repos personales. Ajustado por 0086 (la pregunta de Orquestar solo con más de un repo).

## Contexto

Loren pidió (2026-12-20) que el flujo sea más un «continuar»: los modelos actuales trabajan bien con la orden
dada, y la sesión principal, que tiene todo el contexto, lo hace bien y rápido. Ponytail sumaba contexto sin
mucho beneficio. Los tests venían siendo masivos y grandes. Cada PR pasaba por dos reviewers y por un worker en
segundo plano aunque el cambio fuera chico. Quería tests unitarios, el CI del remoto corrido en local y, en
repos personales, push, PR y merge sin preguntar.

## Decisión

- **Dos preguntas que decide Loren:** Continuar / **Encuesta** y después Continuar / Orquestar, la recomendada
  primero (0069). Encuesta reemplaza a Plan Matt: preguntas con `AskUserQuestion` solo de lo que no se deduce y
  un plan corto en el mensaje; sin plan mode obligatorio, sin skills cargadas (ni grilling ni ponytail). Se
  recomienda Continuar si la orden fija alcance y comportamiento; Encuesta si queda abierto un criterio que los
  cambia. Orquestar se recomienda solo con más de una rama o repo.
- **La sesión principal hace el trabajo.** Se va «todo cambio no trivial a un worker». Hay subagentes solo con
  Orquestar o cuando Loren los pide.
- **PonyTail apagado:** `ponytail@ponytail: false` en `settings.base.json`, sin su marketplace, env ni
  `pluginConfigs`; `install.sh` ya no crea `~/.claude/.ponytail-band`.
- **Advisor:** `settings.base.json` define `advisorModel: "fable"` e `install.sh` lo aplica (la base gana). La
  sesión principal lo consulta cuando una decisión es cara de errar o el trabajo se trabó.
- **Tests:** pocos tests unitarios del comportamiento que cambió; sin e2e, integración ni snapshots salvo
  pedido (`config/rules/testing.md`, `worker.md`). Después, los comandos del CI del repo (`.github/workflows`)
  una vez en local.
- **Cierre en repos personales:** con el CI local en verde, push, `gh pr create` y `gh pr merge --merge` enseguida,
  sin preguntar (exime la regla 6 del baseline para esto). En repos de una org decide su política.
- **Revisión:** en repos personales, solo a pedido. En repos de una org, un solo reviewer con los dos ejes
  (Standards y Spec, dos reportes) que corre el CI; se va el par en paralelo.
- `lane-guard.sh` revisa solo `AskUserQuestion` (Continuar y Encuesta, o Continuar y Orquestar, con la
  recomendada primero) y niega las lanes viejas; ya no revisa `ExitPlanMode`.
- **Ajuste del 2026-12-22**, pedido por Loren: en local no se corre la suite completa. Se corren una vez el lint y el
  typecheck del CI y solo los tests de los módulos tocados; la suite entera la corre el CI remoto, y en un repo personal
  se mergea cuando ese CI está en verde. En Windows cada proceso cuesta unos 160 ms y las suites en bash abren miles: cuatro
  suites de este repo no terminaron en 280 s corriendo a la vez.
- **Ajuste del 2026-12-28**, pedido por Loren: `advisorModel` sale de `settings.base.json` y del merge de `install.sh`. El
  advisor se activa por máquina, y la instalación deja el valor que ya haya.

## Consecuencias

- Menos contexto y menos agentes por tarea; el control de calidad en repos personales es el CI (local y remoto),
  no un reviewer.
- Un PR espera al CI remoto antes del merge, sin ocupar la máquina de Loren.
- Las instalaciones existentes apagan ponytail al re-correr `install.sh` (la base gana en la clave).
