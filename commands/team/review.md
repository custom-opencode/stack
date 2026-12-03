---
description: Adversarial read-only review of the current diff (background reviewer)
agent: reviewer
subagent: true
---

Review the current uncommitted changes for correctness, regressions and
security. Report findings in severity order with file:line evidence and a
final verdict: CLEAN / FIX-REQUIRED.

The diff under review:

!`git diff --stat && git diff --cached --stat && git diff && git diff --cached`
