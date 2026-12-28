# agents-config

Un solo repo que configura igual a todos los agentes de código (Claude Code, Codex CLI, Cursor y Google Antigravity),
más una biblioteca de skills compartida que cada agente carga solo cuando la tarea la pide. Lo personal (nombre, idioma,
rutas, etapa de aprendizaje, owner de GitHub) va únicamente en `config/profiles/<name>.md`; el resto se comparte tal cual.

## Instalación

Elegí **un** método por máquina: se pisan entre sí y no se combinan.

```bash
# 1. install.sh: instrucciones, reglas, hooks, subagentes, skills y settings.json
git clone https://github.com/LorenGrz/agents-config ~/projects/agents-config
~/projects/agents-config/install.sh --dry-run          # muestra el plan, no cambia nada
~/projects/agents-config/install.sh --profile <tu-nombre>
```

`install.sh` genera `~/.claude/CLAUDE.md` y `~/.codex/AGENTS.md`, enlaza reglas, hooks, subagentes y `~/.agents/skills`, corre
`sync.sh` y mergea `config/settings.base.json` en `~/.claude/settings.json`. Nunca borra un archivo real: lo mueve a
`.bak.<timestamp>`. Opcionales: `--with-integrations`, `--with-cli-baselines`, `--with-rulesync`, `--with-rtk`,
`--org <name> <git-url>`; detalle en [config/README.md](config/README.md). También podés pedir «instalá este repo»
en una sesión abierta en el clon (skill `agents-config-setup`).

Requisitos: bash 4+, `jq`, `node` y GNU sed/awk/xargs/tar (macOS: `brew install bash gnu-sed gawk findutils gnu-tar`).

Windows ([ADR 0080](docs/decisions/0080-windows-git-bash.md)): se instala y corre desde Git Bash (Git for Windows
trae bash y las herramientas GNU). Además:

```powershell
winget install --exact --id jqlang.jq     # después, abrir una terminal nueva
winget install --exact --id OpenJS.NodeJS.LTS  # hooks de plugins (ADR 0085); install.sh avisa si falta
start ms-settings:developers             # activar el Modo desarrollador: symlinks sin admin
```

`install.sh` corta si no puede crear symlinks nativos y escribe `~/.local/bin/jq`, que corre `jq.exe -b`: sin eso
cada línea de `jq` trae un CR que rompe los hooks. `~/.local/bin` tiene que ir antes que la carpeta de `jq.exe` en
el PATH (winget la agrega al final).

```bash
# 2. Marketplace de Claude Code: skills globales, subagentes y hooks genéricos; sin reglas, archivos generados ni merge
claude plugin marketplace add LorenGrz/agents-config
claude plugin install agents-config@agents-config
```

## Cómo se trabaja

Un cambio trivial (una línea o un typo) se hace directo. Cualquier otra tarea arranca con una o dos preguntas, la
recomendada primero (`lane-guard.sh` lo impone; ADR 0084):

| Pregunta | Opciones |
|---|---|
| 1 | **Continuar** (la orden alcanza) · **Encuesta** (preguntas de lo que no se deduce y plan corto) |
| 2 | Solo si la tarea toca más de un repo (ADR 0086): **Continuar** (la sesión principal hace el trabajo) · **Orquestar** (un líder por rama y repo) |

- **Sesión principal**: hace el trabajo con todo el contexto. Consulta al advisor, si está activado, cuando una decisión es cara de errar.
- **Tests**: pocos tests unitarios del comportamiento que cambió; después el CI del repo una vez en local.
- **Cierre**: en un repo personal, push, PR y merge enseguida, sin preguntar; en un repo de una org, su política.
- **Líder** (con Orquestar): una sesión en cada repo, con sus skills; puede lanzar `worker` y `scout` y commitea en la rama.
- **`worker`**, **`scout`**, **`reasoner`**: solo con Orquestar o cuando se piden.
- **Reviewer**: en repos personales, solo a pedido; en repos de una org, uno solo con los dos ejes (Standards y Spec), antes del PR (`review-handoff`).

```mermaid
flowchart LR
  Q{"¿Trivial?"} -- sí --> D[Directo]
  Q -- no --> P{"Continuar / Encuesta"} --> R{"¿Más de un repo?"}
  R -- no --> S
  R -- sí --> OQ{"Continuar / Orquestar"}
  OQ -- Continuar --> S[la sesión principal trabaja]
  OQ -- Orquestar --> LO[un líder por rama, en su sesión y worktree]
  D & S & LO --> T[tests unitarios y CI local] --> M["repo personal: push, PR y merge · org: reviewer y su política"]
```

| Harness | Líder | `worker` | Reviewer |
|---|---|---|---|
| Claude Code | subagente con la ruta en el brief | subagente `worker` con `run_in_background` | subagente `reviewer` |
| T3 Code | `t3_thread_launch` en el proyecto de ese repo o workspace | `delegate_task` con `isolation: "worktree"` | subagente `reviewer` (hilo en Claude) |
| Orca | worker de Orca en ese repo o workspace | workers de Orca (skill `orchestration`) | worker de Orca |

El modelo de cada rol lo define tu perfil («Model routing»). Un agente lanzado con un brief lo ejecuta, sin preguntar la
lane. Reglas: `config/AGENTS.md` («Workflow lanes»), `config/CLAUDE.md` («Agent Routing»), ADR 0022, 0029, 0033, 0034, 0036 y 0037.

## Capas

- **Global** (este repo): `config/` y `skills/`, instalados en la máquina. Ver [config/README.md](config/README.md).
- **Organización**: el repo privado de cada empleador o cliente, clonado en `organizations/<name>/` y nunca versionado
  acá. Suma políticas, skills y comandos; nunca relaja `config/baseline.md`. Ver [organizations/README.md](organizations/README.md).
- **Proyecto**: `project-init` arma un repo (`AGENTS.md`, hooks, CI) o documenta uno existente; `project-agents.sh` le
  instala skills, reglas, MCP y packs de su stack y su org. Va en todo repo con un segundo commit o un PR: las
  instrucciones solo guían, el lint, los hooks y la CI se cumplen igual.

## Estructura del repo

```
AGENTS.md, CLAUDE.md   mapa para agentes (CLAUDE.md lo importa); install.sh, sync.sh: instalación y espejo de skills
config/                instrucciones, baseline, perfiles, reglas, hooks, subagentes, settings base
skills/<category>/     la biblioteca de skills
packs/, organizations/ packs por arquitectura (ADR 0014); contrato y plantilla de org (sus repos, fuera de git)
scripts/               project-agents.sh, orgs.sh, detect-stack.sh, gen-*.sh, lint-docs.sh, leak-guard.sh, eval-skills.sh, export-obsidian.sh, stack-sync.sh, stack-sync-git.sh, notify.sh, orca-setup.sh y orca-settings.py (Orca en una PC nueva), test-*.sh
hooks/, .claude-plugin/  el plugin; gen-plugin.sh genera hooks/hooks.json y las skills de plugin.json
docs/decisions/        ADRs de este repo; evals/: evals de activación de skills
.agents/CONTEXT.md     estado actual, para agentes; .githooks/: leak guard en commit y push
```

## Comandos frecuentes

```bash
./sync.sh                              # tras agregar o mover una skill
scripts/gen-plugin.sh && scripts/gen-intents.sh   # plugin.json, hooks.json, intents.json, Shortcuts (--check en CI)
bash scripts/lint-docs.sh --strict     # plantillas de skills, reglas y comandos de packs
scripts/leak-guard.sh --all            # nada de una organización privada en el repo público
git config core.hooksPath .githooks    # activa la guarda en cada commit y push
for t in leak-guard packs orgs intents cli-baselines install-blocks install-settings lane-guard orquestar worktree-cleanup worktree-frenar stack-sync; do bash scripts/test-$t.sh; done
```

## Problemas comunes

| Síntoma | Qué mirar |
|---|---|
| Una skill no se activa | `/context` para ver qué cargó; que su `description` coincida con la tarea; `./sync.sh` si es nueva |
| Reglas o hooks viejos | `./install.sh` los vuelve a enlazar; `ls -l ~/.claude/rules` y `readlink ~/.claude/hooks` |
| Un hook no corre | `/hooks` para ver los registrados; `~/.claude/logs/instructions-loaded.log` muestra qué cargó y cuándo |
| `settings.json` quedó mal | el `.bak.<timestamp>` al lado: `install.sh` siempre hace backup antes de escribir |

## Dónde seguir

[config/README.md](config/README.md) · [skills/README.md](skills/README.md) · [organizations/README.md](organizations/README.md) · [docs/decisions/README.md](docs/decisions/README.md)

## Créditos

[obra/superpowers](https://github.com/obra/superpowers) (flujo por specs y formato de skill) · [trailofbits/claude-code-config](https://github.com/trailofbits/claude-code-config)
(hooks y barandas) · [affaan-m/ECC](https://github.com/affaan-m) (convenciones de config) · [rtk-ai/rtk](https://github.com/rtk-ai/rtk)
(reducción de tokens) · [dyoshikawa/rulesync](https://github.com/dyoshikawa/rulesync) (reglas y skills para varias IA).
