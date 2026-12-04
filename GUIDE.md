# Stack Guide — how the whole thing works (user-facing)

> This is the plain-language manual for the human (the Director). For the
> agent-facing reference see AGENTS.md (in every attached project) and STACK.md
> (technical situational reference). Nothing here is required reading to get
> value — the whole point is that you chat and the department works.

## The idea in one paragraph

The stack turns any folder on your Mac into a fully equipped AI workspace.
OpenCode in an attached folder starts a **lead agent** with a full toolbox
(16 MCP servers, 64 skills, 5 role agents, 5 slash-commands) and a small
permission-governed department that decomposes your task, implements it in
parallel where safe, reviews itself adversarially, verifies with evidence, and
reports what is proven, inferred, or unknown. You are the Director: you set
goals in chat and work in GUI tools (tldraw, Craft Apps, browser, VS Code) in
parallel. The stack is **project-scoped**: nothing leaks into unattached
folders; connecting a folder is one command.

## Daily use — the three moves

1. **In an attached folder:** just talk. Sessions start with the `lead`
   agent (default). Give it any task, however rough — the department
   decomposes it (`/team/delegate` does the same explicitly).
2. **In an unattached folder:** type `/stack-connect`, then start a NEW
   session in that folder. The full layer loads on session start.
3. **Rituals:** `/team/review` (adversarial review of your current diff),
   `/team/verify` (evidence-based test run), `/team/audit` (whole-stack
   health), `/team/ship` (make the project demo-ready for publishing).

## The department (who works for you)

| Agent | Model | Reads/writes | Job |
|---|---|---|---|
| `lead` (default) | glm-5.3-flash#low | full | decompose → delegate → verify → report |
| `implementer` | glm-5.3-flash#low | edits + shell | does the assigned task, in a worktree if parallel |
| `reviewer` | muse-spark-1.3-contributor#xhigh (≠ implementer's family) | read-only | adversarial review, verdict CLEAN / FIX-REQUIRED |
| `tester` | glm-5.3-flash#low | shell only | runs tests/builds, reports evidence, never edits |
| `researcher` | longcat-2.5 | read-only + web | docs/literature with citations or [ESTIMATION] |

Hard rules baked into permissions: the lead may launch only these roles;
reviewer/tester/researcher cannot edit files; implementer cannot spawn agents.
Every role must apply the thinking policy on non-trivial tasks: a thinking
skill (deep-mind / epistemic-rigor / grill-me), a fact-check
(dag-hallucination-detector) whenever external claims are involved, and the
domain skill for the touched tool (each role carries its own skill kit).

## How the stack keeps itself honest

- **Single source of truth** is `stack.json`: MCP servers, brew/npm lists,
  agent roles and their models. Scripts generate everything from it; nothing
  important is configured twice.
- **check-docs.sh** proves docs ↔ scripts ↔ manifest consistency (counters,
  paths, parser-safe manifest format, agent frontmatter).
- **check-all.sh** proves every component actually works on this machine.
- Both must be ✅ before any change is committed; commits go through a branch
  → PR → merge-commit workflow (never straight to main).
- Audit waves (three independent read-only reviewers) are run periodically;
  their fixes landed via the same PR workflow.

## Maintenance

- **Update everything:** `bash scripts/update-all.sh` (16 steps; may ask for
  sudo). Running Craft apps are quit for their update — you are asked first;
  unsaved documents are the one thing to close yourself.
- **Check health:** `bash scripts/check-all.sh`; freshness/expiry report:
  `bash scripts/ecosystem-watch.sh`.
- **New project:** `/stack-connect` (or `bash scripts/new-project.sh <folder>`).
- **Detach:** `bash scripts/detach-project.sh <folder>`.
- **New machine:** on the old one `export-personal.sh`; on the new one —
  clone, `import-personal.sh <backup>`, `setup.sh`, `sync-agents.sh --prune`,
  `check-all.sh` (full walkthrough: STACK.md → "Migrate to a new machine").
- **Move the stack folder:** just `sync-agents.sh` afterwards — paths
  regenerate everywhere, including `/stack-connect` and `~/.aris/repo`.

## What the stack deliberately does NOT do

- Nothing global except one slash-command file (`/stack-connect`); every
  MCP/skill/agent lives per-project and detach removes it fully.
- No autonomous "self-modification": the self-audit recipes exist as
  documented opt-in schedules, not as running daemons.
- GPU research skills (run-experiment, experiment-queue, training-check,
  ablation-planner) are **dormant**: registered, explicitly loadable, never
  auto-picked — they activate when GPUs/external tools exist.
- Personal data never enters the repo: it lives in `~/.stack-secrets.sh`
  (chmod 600) and the gitignored form file.

## Known limits (honest)

- Model quality shows up only in real work: the first live week is the true
  benchmark; any role's model is a one-line change in `stack.json → agents.model`.
- The lead on `#low` effort is a cost decision; if orchestration feels thin,
  raise it back (`#high`).
- Worktree sessions need the overlay wrapper (`worktree-overlay.sh`) — the
  lead is instructed to use it, but it is the one manual-feeling step left.
- The migration checklist has not survived a real machine move yet.
- The reviewer's CLEAN/FIX-REQUIRED gate is protocol-level (recorded verbatim
  in `.department-state.md`), not tool-enforced — OpenCode has no code hook
  for verdict enforcement. The permission layer (who may edit/launch what) IS
  tool-enforced.
- Stack config rollback: if a rendering change misbehaves everywhere at once,
  roll the stack back and re-render: `git checkout <last-known-good-commit> &&
  bash scripts/sync-agents.sh` — this restores all projects from that commit.
