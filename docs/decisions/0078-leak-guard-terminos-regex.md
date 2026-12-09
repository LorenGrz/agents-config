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
- Un término `re:` que no es una regex válida, o que grep solo advierte (un `\d` que toma literal), hace fallar
  el guard (exit 2), sin imprimirlo: si no, apagaría en silencio todos los `re:` o frenaría otra cosa.
- Un término `re:` usa `\b`, nunca `^` ni `$`: con anclas se escapa del chequeo de nombres de archivo y de las
  líneas con CRLF.
- Cada búsqueda sobre stdin usa su propio archivo temporal, porque las llamadas corren a los dos lados de un
  pipe. Así un blob staged binario conserva sus bytes NUL. Los mensajes y patches ya llegan como texto: `git log
  -p` no muestra el contenido de un binario, y un binario que queda en el árbol lo frena `--all` en el pre-push.
- La lista de archivos de `--all` pasa por `xargs`, sin el límite de ARG_MAX.
- Una línea que coincide con un término fijo y con uno `re:` cuenta una vez.

## Consecuencias

- Una palabra corta se frena en cualquier idioma y en una línea sola, sin falsos positivos por el mismo texto en
  minúsculas.
- Las formas en minúsculas del nombre pasan, a propósito.
- El secret `LEAK_BLOCKLIST` del CI necesita los términos `re:` para frenar lo mismo que los hooks locales.
