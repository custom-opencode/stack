---
name: ai-team
description: Orchestrate the AI department — decompose goals, delegate to role subagents (implementer/reviewer/tester/researcher), verify with reviewer CLEAN + tester evidence before reporting. Use for any multi-step development task in an attached project.
---
# Skill: ai-team

# AI Department Orchestration

How to run a coordinated multi-agent department in this project (OpenCode V2
official agents). The human is the Director; the primary agent is the Lead;
role agents do the work.

## The department

Generated into `.opencode/agents/` by the stack (source: stack `agents/`,
manifest `stack.json → agents`):

| Agent | Mode | Role | Permission profile |
|---|---|---|---|
| `lead` | primary | Decomposes goals, delegates, verifies, reports | `subagent` allow-list: implementer, reviewer, tester, researcher, explore, general — nothing else |
| `implementer` | subagent | Writes code/edits for a given task | edits + shell; cannot spawn subagents |
| `reviewer` | subagent | Adversarial read-only review, verdict CLEAN/FIX-REQUIRED | no edit, no shell, no subagents |
| `tester` | subagent | Runs tests/linters/builds, reports evidence | shell only, no edit |
| `researcher` | subagent | Docs/web research with citations | no edit, no subagents |
| `explore`, `general` | built-in | Fast search / multi-step work | built-in defaults |

Select `lead` as the session's primary agent (Tab / `/agents`); the session
keeps its own model. Role models are pinned per role in the stack manifest
(`stack.json → agents.model`) and injected at render; a role without an entry
inherits the session's model.

## Orchestration loop (the Lead's default cycle)

1. **Decompose** — break the Director's goal into tasks with acceptance
   criteria; write them down (plan file), do not keep in memory.
2. **Delegate** — launch the fitting subagent per task, several in one reply
   when independent (they run in background and report when idle).
3. **Isolate** — parallel edits that touch the same files → each implementer
   gets its own worktree; overlay the stack layer with the wrapper
   (`bash <stack>/scripts/worktree-overlay.sh <path>` — creates the worktree
   AND renders `.opencode/` into it, one command); the Lead merges.
4. **Verify** — implementer → reviewer → tester loop until reviewer says
   CLEAN and tester evidence is green. No "done" without evidence.
5. **Report** — to the Director: verified facts / inferences / unknowns.

## Stack layer in worktrees (important)

A worktree is a DIFFERENT directory: the committed AGENTS.md is there, but
`.opencode/` (MCP + skills + agents) is generated and gitignored — it does NOT
appear in a fresh worktree. Before delegating work into a worktree, overlay
the stack layer into it (idempotent, one command):

    bash <stack>/scripts/gen-opencode-config.sh <worktree-dir>

Without this the worktree session silently runs WITHOUT the department tools.

## Patterns

- **Research-before-build**: researcher first when knowledge < ~90% (APIs,
  versions, prior art); reviewer re-checks citations.
- **Worktree wave**: N independent tickets → N worktrees + N implementers →
  tester on each → merge one by one, reviewer on the aggregate diff.
- **Review loop cap**: max 3 implement↔review iterations before escalating to
  the Director with the blocking finding — avoid burning context silently.
- **Second opinion (high stakes)**: for architectural or irreversible verdicts,
  run a SECOND reviewer round with a different emphasis (security-first, or
  data/claims-first) before presenting; two independent non-CLEAN verdicts on
  the same finding are decisive.
- **Stop-gate**: verdicts are recorded verbatim in `.department-state.md`
  (protocol-level gate — OpenCode has no code hook for verdict enforcement;
  this is an honest limitation, not a solved problem).
- **Scheduled self-audit** (automation recipes, opt-in):
  - daily `ecosystem-watch.sh` report (freshness/expiry),
  - weekly self-improvement prompt: fetch `https://opencode.ai/docs/llms.txt`,
    diff against the stack's used features, propose stack improvements,
  - after each `update-all.sh`: `check-docs.sh` + `check-all.sh` must be ✅.

## Thinking policy (categorical, mandatory)

Every role must, on non-trivial tasks, apply (1) a thinking skill — deep-mind /
epistemic-rigor / grill-me, (2) dag-hallucination-detector when citing external
facts, (3) the relevant domain skill. This is a category rule baked into the
agents' prompts — not a numeric quota.

## Rules

- The Lead never edits files directly while orchestrating — delegate (keeps
  the loop honest and the report verifiable).
- Subagents are background by design: launch and continue; do not poll —
  reports arrive automatically when a child goes idle.
- Every handoff states the task, the acceptance criteria, and the working
  directory (worktree if any). Vague task = vague result.
- Role prompts live in the stack (`agents/*.md`) — improve them there via the
  stack's own PR workflow; changes propagate to all projects on next
  `sync-agents.sh`/regeneration. Config is watched live.
