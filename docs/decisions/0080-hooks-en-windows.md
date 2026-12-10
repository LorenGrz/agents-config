# 0080 — Los hooks corren igual en Linux y en Windows

Estado: aceptado (2026-12-10).

## Contexto

En una PC con Windows (Git Bash) los hooks fallaban por dependencias que en Linux siempre estaban:
`node: command not found` en los de ponytail y codex, `guard-omarchy.sh` saliendo con 127 sin `jq`, y
`marcar-capturas.sh`, que usaba `python3`: en Windows ese comando suele ser el atajo de la Microsoft Store,
que contesta «Python was not found» y sale con 49. Además, `install.sh` impone el `defaultMode` de la base, que
estaba en `auto`, y pisaba el bypass elegido a mano.

## Decisión

- No hay hooks distintos por sistema: cada hook depende solo de bash, jq y node, que existen en los dos.
  Nada de `python3`. `marcar-capturas.sh` separa el comando con bash y `xargs`, que respeta las comillas.
- En Windows, `install.sh` revisa `jq` y `node` y, por cada uno que falte, imprime su línea de
  `winget install`. No instala nada ni revisa `git`, porque `install.sh` corre desde un clon. Un ejecutable bajo
  `WindowsApps` es un atajo de la Store y cuenta como faltante.
- `config/settings.base.json` pasa `permissions.defaultMode` a `bypassPermissions`.

## Consecuencias

- `marcar-capturas.sh` funciona en Windows. `scripts/test-marcar-capturas.sh` y `scripts/test-install-windows.sh`
  pasan a correr en el CI (Linux) y pasan en Git Bash.
- Un `bash` lanzado desde PowerShell o cmd en Windows es el de WSL, no el de Git. Claude Code corre los hooks con
  Git Bash y no lo nota; otro harness que los llame desde cmd sí, y queda fuera de esta decisión hasta que falle.
- Todo el que instale agents-config arranca en modo bypass. El aviso de ese modo sigue saliendo salvo que la persona
  tenga `skipDangerousModePermissionPrompt` en su `settings.json`; la base no lo fija.
