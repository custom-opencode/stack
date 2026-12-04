<p align="center">
  <img src="assets/painting.png" alt="Stack" width="100%">
</p>

<p align="left">
  🤖 <code>AGENTS.md</code> — instructions for the agent · 🙋‍♂️ <code>STACK.md</code> — manual for the user
</p>

---

## User guide

Full plain-language manual (daily moves, the AI department, maintenance, migration, honest limits): [GUIDE.md](GUIDE.md). The agent-facing reference is AGENTS.md; the technical situational reference is STACK.md.

## Constructor

**1. Install OpenCode**

Download it to your terminal however you like — see <a href="https://opencode.ai/terminal" target="_blank" rel="noopener">opencode.ai/terminal</a>

**2. Clone the stack anywhere**

```bash
git clone https://github.com/custom-opencode/stack.git <path>
```

Platform: macOS (Apple Silicon; Intel x86_64 at your own risk), OpenCode v2.
You don't edit anything by hand: after the first message the agent adapts the department's role models to what's actually available on your machine and disables the GitHub MCP if you don't have a token.

**3. Start OpenCode from the stack folder**

```bash
cd <path>
opencode
```

**4. Write the first message in chat**

```
Set up the stack
```

**5. You only ever do what only a human can do: type answers, click links, confirm in the browser.**

The agent installs everything (proxy optional — without it the stack works on a direct connection), keeps components from official upstreams only, and declares them in `stack.json`; the OpenCode project config is generated from that manifest. Nothing installs globally.

## Destructor

Say it in chat, e.g. **"Tear down the stack"** — the agent runs `bash scripts/teardown.sh` (add `--dry` to audit first, `--deep` to also remove brew packages and casks the stack installed — including conditional ones and stack apps left in /Applications un-managed by brew). It removes only what the stack installed, confirms each step with you, and never touches OpenCode itself, the stack repo, or anything you had before.
