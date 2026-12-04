import { Plugin } from "@opencode/plugin"

// Stack department guard: re-injects the department essentials into the system
// part of EVERY model request. Because it fires per request (not per session),
// the rules survive compaction, context resets, and long sessions by design.
// Source of truth for the rules: agents/*.md (the AI department prompts).

export default Plugin.define({
  id: "stack.department-guard",
  async setup(ctx) {
    const essentials = [
      "═══ AI department essentials (auto-injected by the stack plugin) ═══",
      "1. The human is the Director; the Lead orchestrates: decompose → delegate (subagents) → verify (reviewer CLEAN + tester evidence) → report verified / inferred / unknown.",
      "2. Stop-gate: record reviewer verdicts verbatim in .department-state.md; hard cap 3 implement↔review iterations per task; NEVER claim done without verification evidence.",
      "3. Thinking policy: on non-trivial tasks apply a thinking skill (deep-mind / epistemic-rigor / grill-me), dag-hallucination-detector whenever citing external claims, and the domain skill for the touched tool.",
      "4. Reply in the Director's language (default: Russian).",
      "5. Stack maintenance scripts use ~/.stack-maintenance.lock — if locked, defer, never run in parallel.",
      "6. Worktrees lack .opencode/ — overlay first: bash <stack>/scripts/worktree-overlay.sh <worktree-dir>.",
      "7. Never fabricate: a missing source is not confirmation; label estimations.",
      "8. GitHub routing: MCP (tools.github.*) for structured single ops; gh CLI/git for scripted multi-step flows. Never duplicate one op through both paths.",
    ].join("\n")

    await ctx.session.hook("context", (event) => {
      event.system.push({ type: "text", text: essentials })
    })
  },
})
