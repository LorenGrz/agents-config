# 0078 — Términos re: en la blocklist de leak-guard

Estado: aceptado (2026-12-09). Ajusta 0015.

## Contexto

En la retro del 2026-12-07 el repo público nombraba el producto de una organización en unos 20 ADR, hooks y
scripts, y leak-guard no lo frenaba. Su blocklist compara cada término como texto fijo, sin importar mayúsculas,
línea por línea. Un nombre de dos letras no entra así: como texto fijo choca con variables en minúsculas, y las
frases que lo rodean («de X», «in X», una palabra sola en otra línea) no se terminan nunca de listar.

## Decisión

- Un término `re:<ERE>` es una regex extendida que distingue mayúsculas, por ejemplo `re:\bABC\b` para una
  palabra corta. Los demás términos siguen como texto fijo sin importar mayúsculas.
- Un término `re:` que no es una regex válida hace fallar el guard (exit 2), sin imprimirlo: si no, apagaría en
  silencio todos los `re:`.
- El contenido que llega por stdin (blobs staged, mensajes, patches) se copia a un archivo antes de buscar, así
  un binario conserva sus bytes NUL.
- Una línea que coincide con un término fijo y con uno `re:` cuenta una vez.

## Consecuencias

- Una palabra corta se frena en cualquier idioma y en una línea sola, sin falsos positivos por el mismo texto en
  minúsculas.
- Las formas en minúsculas del nombre pasan, a propósito.
- El secret `LEAK_BLOCKLIST` del CI necesita los términos `re:` para frenar lo mismo que los hooks locales.
