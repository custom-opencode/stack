<p align="center">
  <img src="assets/painting.png" alt="Stack" width="100%">
</p>

<p align="left">
  🤖 <code>AGENTS.md</code> — instructions for the agent · 🙋‍♂️ <code>STACK.md</code> — manual for the user
</p>

---

## Constructor

**1. Install OpenCode**

Download it to your terminal however you like — see <a href="https://opencode.ai/terminal" target="_blank" rel="noopener">opencode.ai/terminal</a>

**2. Clone the stack anywhere**

```bash
git clone https://github.com/custom-opencode/stack.git <path>
```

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

Say it in chat, e.g. **"Tear down the stack"** — the agent runs:

```bash
bash scripts/teardown.sh [--deep] [--dry]
```

The agent performs every step and confirms each removal with you (`y/N`, or `--yes` to confirm everything). It removes only what the stack installed or changed:

- detaches the stack from all projects (project-scoped MCP configs and skills go with them — none of it is global)
- cleans files it wrote: `.zshrc` proxy block, `~/.stack-secrets.sh`, `~/.stack-wolfram.conf`, Firecrawl state
- removes generated artifacts: venvs, cloned MCP repos, `craft-cli`, skills-store
- Craft Apps, VS Code extensions, npm CLIs, browser caches, brew packages, Julia depot, Firecrawl state, the Wolfram AgentTools paclet
- with `--deep`: brew packages the stack added (identified against `.brew-pre-manifest.txt` — a snapshot of what existed before installation)

**Never touched:** OpenCode itself, the stack git repo, Wolfram license data, and anything you had before installation.

The agent can audit first: `--dry` prints every action without executing anything.

## Maintenance (the agent does it)

The agent runs these itself — on request ("update the stack", "is everything healthy?") or on its own schedule:

- `bash scripts/ecosystem-watch.sh` — one read-only report: every component vs its official upstream (OpenCode tap, brew, Craft releases, npm, pypi, julialang) plus expiry dates (Wolfram license, proxy)
- `bash scripts/update-all.sh` — applies everything stale
- `bash scripts/check-all.sh` — health check; every row must be ✅

Components (MCP servers, brew/npm lists, craft apps) live in `stack.json`; a derived stack (design, data science, …) is built by editing that manifest — see CONTRIBUTING.md.
