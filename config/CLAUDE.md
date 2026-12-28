# Claude Code specifics

Claude Code-only additions to `AGENTS.md` (imported separately; do not re-import it here).

## Skills

Invoke a matching skill before acting (`/<name>` or auto-activate); load only what the task needs.
Skills live in this repo's `skills/<category>/<skill>/`, mirrored flat into `~/.claude/skills` by `sync.sh`
(run it after adding or moving one). Rules in `~/.claude/rules/` load on a matching file (`paths:`).
Stack skills exist only in repos set up with `project-agents.sh`: the repo's `.claude/skills` and its
AGENTS.md index say which. Where skills overlap, one default per task:

- TDD and integrations (ADR 0016): the `AGENTS.md` Shortcuts skills (Confluence: `jira-usage`; cross-model
  review: `codex-review`). Anything that sends, schedules, creates, merges, shares or deletes is shown and
  approved first, except push, PR and merge in a personal repo after a green CI (ADR 0084).
- Unknown-cause bugs start with `mattpocock-skills:diagnosing-bugs` (`debug-assistant` only for a pasted
  stack trace). TypeScript review `code-review-safety`. New repo `project-init`; new company `org-creator`.
- Any git or GitHub action goes through `github-usage` first.
- `vercel` and `playwright` are off globally and enabled per project (`scopes.json` `plugins`).
- Rules are guidance; hard limits live in each repo's lint, CI and hooks (see `project-init`).

## Workflow lanes

- The lane questions go in one `AskUserQuestion`, recommended option first (ADR 0069, 0084); the
  Continuar/Orquestar one only when the task touches more than one repo (ADR 0086);
  `lane-guard.sh` checks that each offers both options (Continuar/Encuesta, Continuar/Orquestar) and puts the
  recommended one first. Encuesta needs no plan mode and loads no skill.
- Picking Orquestar makes the `orquestar.sh` hook inject the procedure: leads are separate sessions (Orca
  `worker-start`, T3 Code `t3_thread_launch`), never subagents of the main session, and their worktrees get
  their CLAUDE.md imports approved first with `scripts/approve-claude-imports.sh`.
- The advisor, when it is on (`advisorModel`, set per machine), is the main session's: consult it when a decision is
  costly to get wrong or the work is stuck, not by routine. Subagents never call it (ADR 0061).

## Agent Routing

Subagents run only with Orquestar or when the user asks (`AGENTS.md` "Workflow lanes"); each role's model is
in your profile ("Model routing").

- **Look up** (`scout`): read-only lookups (unknown paths, sweeping dirs, web, docs) with one concrete
  question. Reading a known file stays inline.
- **Decide** (`reasoner`): only when asked. A decision costly to get wrong never goes to `worker` or `scout`.
- **Implement** (`worker`): given the exact files and the decided change; small unit tests, atomic commits,
  no push (ADR 0071). Whoever started it reviews its diff.
- **Review** (`reviewer`): `review-handoff` writes the brief (one reviewer; when it runs: `AGENTS.md`).
- Transport. Lead: T3 Code `t3_thread_launch`, Orca a worker there, Claude Code a subagent given the path.
  `worker`: `run_in_background`, `delegate_task` or an Orca worker (`orchestration`). Every brief says to read
  the repo's `AGENTS.md`/`CLAUDE.md` and `.claude/skills` first.
- **Bulk (external)** (`gemini-delegate`, `agy`): only when the user asks; then review the diff and run the
  acceptance command (ADR 0010).
- Independent subtasks: one message, in parallel. A `worker` gets its own worktree (`isolation: "worktree"`);
  a lead's workers share its task worktree on disjoint files.

Prefer `/clear` between unrelated tasks over `/compact`.
