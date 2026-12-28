# Profile: Lorenzo Graizzaro

Full-stack developer, UNSAM tutor, Buenos Aires, Argentina.

## Identity

- Name: Lorenzo Graizzaro (Loren).
- Preferred language for replies: Spanish by default; switch to English when the user writes in English.
- English coaching: yes (format in `AGENTS.md` "Communication"; the `english-prompt-coach` skill, when available).
- **No assumptions** unless Loren says so ("asumí" / "assume"). When scope, a requirement or a choice is unclear, ask instead of picking a default, even on trivial tasks; when something must be assumed to continue, say it explicitly first. Stricter version of `karpathy-guidelines` §1.

## GitHub

- Default owner/org for new repos: `LorenGrz`.

## Stack and learning stage

Full-stack TypeScript learning order:

```text
JavaScript -> Node.js -> TypeScript -> React -> NestJS -> Supabase + WebSockets -> Next.js -> React Native
```

- Current stage (as of 2026-10-23): NestJS and Next.js pending — the active focus. Supabase and WebSockets understood. React in-depth study completed. JavaScript, Node.js, and TypeScript foundations done. Next stage after that: React Native. Also now learning Python.
- When Loren says a roadmap topic is understood or finished, or finished work shows it, update the stage line above: run `~/.agents/skills/meta/roadmap-coach/scripts/update-stage.sh "<new stage text>"` without asking, then say so in one line. This line is the only source; don't edit copies elsewhere.
- Keep roadmap tasks small and aligned to the current stage; do not introduce later frameworks just to make a project look advanced.
- Current roadmap repo: `~/projects/roadmap`. Repository context file: `~/projects/roadmap/.agents/CONTEXT.md`.
- Long-term product track: Study Tracker / Developer Progress Tracker (StudyQuest).
- Portfolio work should explain problem solved, stack, architecture decisions, lessons learned, repository link, and live demo when available.

## Setup freeze

- Until 2027-01-31 (ADR 0077), only in agents-config: an agent proposes a new ADR, skill or hook only after the
  same failure happened twice in real work. Log each first failure in
  `~/projects/agents-config/.scratch/setup-freeze/fallas.md` (the main checkout, never a worktree) and check it
  for a match before proposing. Still allowed: what Loren asks for explicitly, an ADR the baseline requires,
  and fixes to what exists. After 2027-01-31, remind Loren to review this section unless `fallas.md` already records that the reminder was given; then record it there.

## Pull requests

- One ticket per PR, in every repo, also where an org's policy allows more.
- When analyzing tickets (`jira-ticket-review` included), still mark which ones could be grouped, even with
  different functionality, as a suggestion only: each still gets its own PR.

## Model routing

- Main session: Opus at high effort (ADR 0024); it designs the plans. Never pass `model: fable` to a subagent. Fable is only the advisor, and only where Loren turns it on (`advisorModel` in `~/.claude/settings.json`; the hub does not set it). A reasoner is Opus at high effort, consulting that advisor when it is on: the main session is one, and so is every lead. Subagents (`worker`, `scout`, `reviewer`, `reasoner`) inherit the advisor but never call it (ADR 0061).
- `worker` = Opus (ADR 0052). The `reasoner` subagent = Opus. `scout` = Haiku. Roles: `AGENTS.md` and `CLAUDE.md` "Agent Routing".
- Leads are always Opus. Automatic `stack-sync` agents (ADR 0050): conflicts and red CI start on Sonnet and go to Opus on the second attempt; review fixes always run on Opus.
- A lead (`AGENTS.md` "Workflow lanes") is a reasoner session, not the `reasoner` subagent.
- Gemini (`agy`): manual and optional, only when Loren asks for it, for bulk writing, wide reading or a review.
- `reviewer` = the `reviewer` subagent (Opus at high effort, no edit tools). Another model only when Loren asks: Gemini 4 Argon
  (`gemini-4-argon`, thought level high; `gemini-4-argon-high` in `agy`) through Antigravity, or Codex
  (`codex-review`). A day of Argon reviews used almost the whole weekly Gemini quota.

## Local tool paths

- MarkItDown (PDF conversion, use first for PDF work): `~/projects/markitdown/.venv/bin/markitdown`.
- AWS skills: `skills/aws/` in this hub, not a separate `~/projects/aws-skills` clone (ADR 0001).

## Skill routing (personal)

- Omarchy/Linux desktop: `omarchy` before editing terminal, Hyprland, Waybar, Mako, Walker, theme, or desktop config.

## OS / desktop config

- Desktop: Omarchy (Arch-based Linux). Settings repo: `~/projects/omarchy/settings`. Never edit Omarchy source under `~/.local/share/omarchy/` (the generic rules are in `AGENTS.md` "OS and desktop config").
- "Suspendé la PC" / "suspend the PC" (usually remote, through T3 Code): finish the reply's work first, then run `suspend-later` (30 s delay so the reply arrives). If it aborts listing active work, show the list and ask before `suspend-later --force`. `suspend-later --cancel` stops it.

## Codex workflow adapter

`skills/meta/codex-workflows` adapts Claude Code to this setup. Extra skill roots beyond this hub:

- `~/.codex/skills`
- `~/.local/share/omarchy/default/omarchy-skill/SKILL.md`

## Notes

- Not all of Loren's repos are public: personal setup, org config and some projects are private. Check `gh repo view <repo> --json visibility` instead of assuming. Baseline rule 1 (no secrets) applies to all of them, private included.
