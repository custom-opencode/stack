---
description: Stack health audit — check-all + check-docs + ecosystem-watch (background)
agent: general
subagent: true
---

Run the stack health suite and summarize failures with next steps (do not fix
anything):

!`bash {{STACK}}/scripts/check-all.sh 2>&1 | tail -30 && bash {{STACK}}/scripts/check-docs.sh 2>&1 | tail -8 && bash {{STACK}}/scripts/ecosystem-watch.sh 2>&1 | grep -E "⬆️|❌|⚠️" | head -20`

For each ❌/⚠️: cause (evidence) and the one command that fixes it.
Do not ask questions — report findings and next-step commands; the parent session decides.
