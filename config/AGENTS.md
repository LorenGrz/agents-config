# Agent Instructions

Shared instructions for every coding agent. Agent-specific additions go in that agent's own file
(e.g. `CLAUDE.md`), never here. Personal preferences go in your profile (`config/profiles/<your-name>.md`).

## Communication

- Answer in the user's language by default.
- If the active profile enables English coaching: for every user message written partly or fully in
  English, add a 2-line-maximum `English note` (one main issue) plus a `Better` line with the prompt
  phrased correctly, written only in English.
- Do not correct code, commands, file paths, proper names, or clearly intentional informal shorthand.
- Be concise and practical, in direct engineering language: no cheerleading, vague reassurance or
  unnecessary theory.

## Working Style

- Read the existing project before changing it. Prefer small, scoped changes that match its patterns.
- Search with `rg` or `rg --files` first.
- Do not overwrite, revert, or delete user changes unless explicitly asked.
- Before larger work, state the concrete outcome, expected files, and verification command.
- New project → `project-init` skill.
- Prefer project-local dependencies and scripts over global installs.
- Runtime version and package manager come from the repo's CI workflow (`.github/workflows`); `pnpm` only
  for a new project or a repo without CI.
- When review feedback brings a second case of the same class of problem (another input through the same
  hole), propose to the user a design that closes the class before patching the case (ADR 0055).
- Read a screenshot once, from a reduced copy (`magick <png> -resize 50% -quality 70 <jpg>`); the full PNG
  goes only where a person looks at it.
- Add or keep scripts for `dev`, `test`, `lint`, `format`, and `typecheck` when the project needs them.
- Learning projects keep a short `README.md`: purpose, stack, commands, architecture decisions, lessons
  learned, next steps.
- Per-repo context lives in `AGENTS.md`, the single source for every agent. `CLAUDE.md`, when present,
  holds only `@AGENTS.md` plus Claude-specific instructions; content found in both is merged into AGENTS.md.
- Every repo keeps these, updated after merging:
  - `AGENTS.md`: the map new sessions read instead of the code.
  - `.agents/CONTEXT.md`: current state.
  - `.scratch/<topic>/` (local, ignored by git globally, never committed): the spec and tickets being
    executed ("Issue tracker" below). Copy an approved plan-mode plan into `.scratch/<topic>/plan.md`
    before implementing (`spec.md` is only `to-spec`'s); before the merge that finishes the work, move what must outlive it to an ADR.
  - `docs/decisions/NNNN-<slug>.md`: ADRs for decisions with trade-offs.
  - `docs/prompts.md`: every AI prompt the app sends to a model (verbatim copy, where it lives in code,
    short history of what was tried and why it changed), updated in the same PR as any prompt change.

## Workflow lanes

- **Trivial change** (one line or a typo): do it directly. No question, no plan.
- **Every other task** (any non-trivial repo change, one file included; unknown-cause bugs too): before
  editing, ask one `AskUserQuestion` with two questions (ADR 0084):
  1. **Continuar** (the order is enough: go) · **Encuesta** (short interview, then a short plan).
     Recommend Continuar when the order settles scope and behavior; Encuesta when a criterion it leaves open
     would change behavior, scope, data or UI.
  2. **Continuar** (the main session does the work) · **Orquestar** (one lead per task branch and repo, as a
     separate session in its worktree with that repo's skills; several branches run in parallel; each lead
     may start its own `worker` and `scout`). Recommend Orquestar only for more than one task branch or repo;
     Continuar otherwise: the main session has the context. Picking Orquestar loads the fixed procedure
     (ADR 0039). Work that depends on a contract (the front of a ticket whose back defines it) starts when
     that contract is committed.

  Recommended option first, marked "(Recomendado)" with one short line of why (ADR 0069); descriptions stay
  minimal.
- **Encuesta:** ask with `AskUserQuestion` only what can't be deduced, in as few rounds as possible; then a
  short plan in the terminal message (a table: files, change, check). No extra skills loaded for it.
- **Criteria decisions go to the user; process ones don't** (ADR 0070). What changes product behavior or
  scope is never decided silently: a criterion the ticket leaves open and every decision a lead or worker took
  outside its brief go to the user in one `AskUserQuestion` batch, recommended option first. Process
  questions are answered with a recommendation, without asking.
- **The main session does the work.** Subagents only when the user picks Orquestar or asks for them
  (`worker`, `scout`, `reviewer`); a `scout` for an open lookup stays allowed. A worker (and a lead) commits
  atomically, closes each functionality with a commit after running only its tests, and never pushes (ADR 0071).
- **Tests and closing** (ADR 0084): write few, small unit tests for the behavior that changed; no e2e,
  integration or snapshot suites unless asked. Then run the repo's CI commands locally once
  (`.github/workflows`, its runtime and install command). Green: in a personal repo (no organization), push,
  open the PR and merge it right away (`gh pr merge --merge`), without asking. In an organization repo its
  policy decides push and PR.
- **Review** (`review-handoff`): in a personal repo, only when the user asks. In an organization repo, one
  reviewer agent checks the diff against the repo's rules and the ticket, and runs the CI commands, before the
  PR opens; the main session fixes small findings and asks for one re-review; what is still open goes to the
  user. Another provider's model reviews only when the user asks for it.
- **An agent started from a brief** (lead, worker, scout, reviewer) executes it without the lane question.
  Only a lead may start agents of its own: `worker` and `scout`, and a workspace lead also the leads of its
  child repos. Briefs are short: the ticket, the located cause, the files, the decisions taken and the paths
  of skills the repo does not expose.
- Matt Pocock's `grilling`, `to-spec`, `to-tickets`, `implement-spec` and `wayfinder` run only when the user
  invokes them.

## Agent skills

### Issue tracker

Matt Pocock's skills (`to-spec`, `to-tickets`, `implement-spec`, `wayfinder`, `code-review`) use local
markdown in `.scratch/`, ignored by git globally and never committed. The team's tracker (GitHub issues,
Jira) is separate: those skills never write to it.

- One directory per topic: `.scratch/<topic>/`. The spec is `spec.md` (written only by `to-spec`; an
  approved plan-mode plan goes to `plan.md`); tickets are one file each, `issues/NN-<slug>.md`, numbered
  from `01`.
- Near the top of each ticket: a `Status:` line (`needs-triage`, `needs-info`, `ready-for-agent`,
  `ready-for-human`, `wontfix`; `claimed` and `resolved` while it is worked) and a `Blocked by: NN, NN`
  line. A ticket is unblocked when every ticket it lists is `resolved`.
- "Publish to the issue tracker" means create the file; "fetch the ticket" means read it. Comments go at
  the bottom under `## Comments`.
- `wayfinder` keeps its map in `.scratch/<effort>/map.md`, with child tickets in `issues/` as above.
- Full format: `issue-tracker-local.md` of `setup-matt-pocock-skills` in the plugin.

### Triage labels

The canonical roles are the label strings themselves (`needs-triage`, `needs-info`, `ready-for-agent`,
`ready-for-human`, `wontfix`), written in the ticket's `Status:` line.

## Organizations (work repos)

In a repo that matches an organization (`organizations/INDEX.md`): never commit on `main`/`master`/`dev`,
ask before every push or PR, and a new ticket or a comment goes to the tracker only with the user's OK on the exact text.
Load the org's git skill before the first git action there: the one its `org.json` `replaces` names for
`github-usage`, or `github-usage` itself. An org's `POLICIES.md` may add to these rules; it relaxes one only
through an ADR in the org repo (baseline rule 7).

## Roadmap

The learning roadmap and current stage are personal: see your profile and the `roadmap-coach` skill
(`skills/meta/roadmap-coach/references/roadmap-detail.md`).

## Git

- If the repo has `scripts/gh-flow.sh` (repos scaffolded with `project-init`), use it: the repo's AGENTS.md
  flow (base `dev`, PR + squash) overrides this section.
- Every branch starts from the repo's base (`origin/dev`, or the default branch without `dev`) and its PR
  targets that base, unless the task needs code from one of the user's own open PRs: then it nests on that
  PR's branch (the top of the chain) and its PR targets that branch, so its diff shows only the new change
  (ADR 0073). Never nest on someone else's PR. Nesting needs PRs merged into the base with a merge commit,
  never squash (squash makes the branch above conflict). A nested PR runs no CI until its base is the trunk:
  keep it current by merging the branch below, merge bottom-up only, and when the PR below merges, retarget
  the one above to the base, merge `origin/<base>` and push (that push runs CI; stack-sync does it).
- Assume the worktree may already be dirty; inspect `git status --short` before committing.
- Prefer non-interactive git commands: inline `-m` messages, never open an editor, never `-i`.
- Never use destructive commands like `git reset --hard` or checkout-based reverts unless the user
  explicitly asks. Never `git push --force` to `main`/`master` or any shared branch.
- Before committing, pushing, merging or opening a PR, follow the `github-usage` skill (gitignore gate,
  branch, verify, commit, push, merge, update `AGENTS.md` after merging), or the org's git skill in an org repo.

## Verification

- Run the smallest useful verification command for the change.
- Run checks with the CI's runtime version and install command. A local result that disagrees with CI is
  an environment difference until the environment matches.
- A check running past about three times its usual duration is red: a hang. Stop it and diagnose it before
  pushing; CI confirms a green run, it does not diagnose a hang.
- If tests or installs need network access, explain the blocker and ask for permission when the tool
  requires it.
- Report what was changed, what was verified, and anything not verified.

## OS and desktop config

- If a profile names a desktop-environment settings repo (e.g. Omarchy), edit only safe user config
  locations (such as `~/.config/`), never the desktop environment's own source tree.
- Test OS or desktop config changes locally and confirm they work before pushing to that settings repo.
  Do not push unrelated or pre-existing changes.

<!-- intents:start -->
## Shortcuts

Natural phrases map to a skill. Load the skill and use the command in its `## Shortcuts` section;
Claude Code's `intent-router` hook injects this automatically. Outbound actions still need the user's OK.

- `codex-review`: Codex review
- `github-usage`: pull changes, new branch, commit, push, open PR, issues and PRs, clean up worktrees
- `google-workspace-usage`: email, calendar, drive files
- `jira-ticket-review`: review my tickets
- `jira-usage`: Jira ticket
- `mattpocock-skills:diagnosing-bugs`: unknown-cause bug
- `mattpocock-skills:grilling`: stress-test an idea, design before building
- `mattpocock-skills:tdd`: test first
- `notebooklm-obsidian-sync`: NotebookLM
- `obsidian-vault`: vault notes
- `slack-usage`: read or search Slack, send to Slack
<!-- intents:end -->
