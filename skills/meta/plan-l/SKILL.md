---
name: plan-l
description: Use when the user picks Plan L in the lane question - runs the grilling interview, writes the spec and tickets in .scratch/ with Matt Pocock's to-spec and to-tickets, and executes them with one worker per ticket and one lead per repo.
---

# plan-l

## Objective

The Plan L lane of `AGENTS.md` "Workflow lanes", loaded only when it is picked.

## Workflow

1. **Grilling interview.** Before designing anything, interview the user one question at a time (the
   `mattpocock-skills:grilling` skill where available) until nothing is left to assume. Later steps do not
   re-ask what was answered.
2. **Spec and tickets** (ADR 0052). `to-spec` writes `.scratch/<topic>/spec.md`; `to-tickets` splits it into
   `.scratch/<topic>/issues/NN-<slug>.md`. `to-spec`, `to-tickets`, `implement-spec` and `wayfinder` are
   user-invoked only: read their `SKILL.md` from the plugin and follow it, with the exceptions here.
3. **One lead per repo.** Work that spans repos (backend, frontend) gets one lead per repo: a session opened
   in that repo, in the one worktree of its task branch, so that repo's `AGENTS.md`, skills and restrictions
   apply. When the repos sit in a workspace folder that holds their skills, the lead opens in that folder and
   may send a lead to each child repo. In a single repo the main session is the lead.
4. **One worker per ticket** (`implement-spec`): one `worker` per unblocked ticket, in parallel, each in its
   own worktree from the task branch. `.scratch/` does not travel to worktrees: each brief carries the
   absolute path of the main checkout's `.scratch/<topic>/`. Workers commit as `AGENTS.md` says (ADR 0071);
   the lead reviews each diff, merges it into the task branch and starts the tickets it unblocks.
5. **What a lead does.** It implements with the repo's skills, may start `worker` and `scout`, commits on the
   task branch and runs only the tests of each functionality it closes (ADR 0071). It never runs lint,
   typecheck, build or the whole suite, verifies in a browser, starts a reviewer, pushes, or opens the PR
   (ADR 0048). The lead's brief carries these limits: a lead does not load this skill.
6. **Review and PR.** The parent runs the two-axis review (`review-handoff`); the PR follows the repo's or
   org's policy.

## Claude Code

- The plugin skills live at
  `~/.claude/plugins/cache/mattpocock/mattpocock-skills/*/skills/engineering/<name>/SKILL.md`.
