---
description: Verify the working tree — tests, linters, builds (background tester)
agent: tester
subagent: true
---

Verify the working tree state. Detect the project type and run the relevant
checks (test suites, linters, compilers, builds). Report per command: exit
code and key output; classify failures as flaky / real / environment.

Repository snapshot:

!`git status --short && ls`
