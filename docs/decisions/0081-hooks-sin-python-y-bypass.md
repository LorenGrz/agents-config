# 0081 — Los hooks no dependen de python3, Windows avisa si falta node y la base usa bypass

Estado: aceptado (2026-12-10). Ajusta 0080.

## Contexto

0080 dejó los hooks corriendo en Windows con Git Bash y `jq`. Quedaban dos fallas vistas en la misma PC:
`marcar-capturas.sh` usaba `python3`, que en Windows suele ser el atajo de la Microsoft Store (contesta «Python
was not found» y sale con 49), y los hooks de plugins que corren con `node` (ponytail, codex) fallaban con
`node: command not found` porque nada avisaba que faltaba. Además `install.sh` impone el `defaultMode` de la
base, que estaba en `auto`, y pisaba el bypass elegido a mano.

## Decisión

- No hay hooks distintos por sistema: un hook depende solo de bash, jq y node. Nada de `python3`.
  `marcar-capturas.sh` separa el comando con bash y `xargs`, que respeta las comillas.
- El preflight de Windows de `install.sh` (0080) también revisa `node`; un `node` bajo `WindowsApps` es un atajo
  de la Store y cuenta como faltante. Solo avisa, con la línea de `winget`: sin node fallan esos hooks, no el
  setup.
- `config/settings.base.json` pasa `permissions.defaultMode` a `bypassPermissions`.

## Consecuencias

- `marcar-capturas.sh` funciona en Windows. `scripts/test-marcar-capturas.sh` y `scripts/test-install-windows.sh`
  corren en el CI (Linux); el segundo prueba la rama de Windows solo cuando corre en Git Bash, porque bash fija
  `$OSTYPE` al arrancar y no se puede simular.
- `xargs`, como el `shlex` de antes, toma la barra invertida como escape: un `--out C:\shots` sin comillas llega
  como `C:shots`. Las rutas de Windows van con `/` o entre comillas simples.
- Todo el que instale agents-config arranca en modo bypass. El aviso de ese modo sigue saliendo salvo que la
  persona tenga `skipDangerousModePermissionPrompt` en su `settings.json`; la base no lo fija.
