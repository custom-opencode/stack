---
name: bpmn-process
description: Work with BPMN 2.0 processes, DMN decisions and Camunda forms in this stack — generate from compact specs, lint, view, diff and (optionally) deploy via the bpmnkit CLI/MCP and the BPMN Kit VS Code extension. Use when the user mentions BPMN, process diagrams, DMN, .bpmn/.dmn/.form files, Camunda, or says "нарисуй процесс", "process model", "workflow diagram".
---

# BPMN in the stack

BPMN Kit (`@bpmnkit/cli`) is the single tool for process work: one npm package
provides the CLI (`bpmnkit`/`casen`), the MCP server (`bpmn-mcp`, Code Mode:
`tools.bpmnkit.*`), offline docs (`bpmnkit agent-card bpmn|dmn|form`) and the VS Code
extension for the human. Everything runs locally; a Camunda 8 cluster is only
needed for actual deployment.

## Workflow (agent)

1. **Spec, not XML.** Write a compact spec file and build it:

   ```
   bpmnkit build <spec.txt> [-o out.bpmn]
   ```

   Success is one line `✓ out.bpmn … · lint clean · …`. Never hand-edit the XML
   and never move DI coordinates by hand — edit the spec, rebuild. Element
   syntax lives on the agent card (next step).

2. **Load the cheat-sheet once per session, not per task:**

   ```
   bpmnkit agent-card bpmn    # (also: dmn, form)
   ```

   It is ~1k tokens and self-sufficient for authoring.

3. **Deeper questions:** `bpmnkit agent-card bpmn|dmn|form` — a ~1k-token
   self-sufficient cheat sheet (replaces the removed `bpmnkit-docs` command).

4. **Validate anything, any time:**

   ```
   bpmnkit check file.bpmn file.dmn file.form   # lint + cross-references, exit code for CI
   bpmnkit diff old.bpmn new.bpmn               # reviewer-style report
   ```

5. **MCP alternative (Code Mode).** `tools.bpmnkit.*` — schema quirks verified live:
   - `replace_diagram({ diagram })` — full replace; **flows use `from:`/`to:`**
     (NOT `sourceRef`); default gateway branch = `isDefault: true`; FEEL
     conditions start with `=` (`condition: "=approved"`). The server runs the
     Camunda deploy-gate on every change and refuses non-deployable diagrams.
   - `compose_diagram({ code })` runs **JavaScript** (sync, no await) against the
     `Bridge` API: `mcpGetDiagram()`, `mcpReplaceDiagram(jsonString)`,
     `mcpAddElements(processId, elementsJson, flowsJson)` — pass **JSON strings**,
     not objects; also `mcpExportXml(processId)`, `mcpUpdateElement`,
     `mcpSetCondition`, `mcpAddHttpCall`. Replies carry a `Deploy check:` trailer.
   - `add_elements({ processId, flows })` also uses `from:`/`to:`.
   - `sdk_search` / `sdk_execute` — JS against `@bpmnkit/core`; input XML via the `xml` arg.
   - For HTTP/API steps use `add_http_call`; for connectors `find_connectors` →
     `add_connector` (133 bundled templates: Slack, GitHub, OpenAI, ...).

6. **Render / show the human:**
   - `bpmnkit render x.bpmn -o x.png` (or SVG without `-o`) — static image;
   - `bpmnkit view x.bpmn` — local browser viewer;
   - VS Code extension `bpmnkit.bpmnkit` — preview beside the source, lint in
     the Problems panel, visual diff vs `HEAD`, step-through simulation;
   - `bpmnkit dev <folder>` — live edit every `.bpmn` in a folder in the browser.

## Conventions

- Diagrams live **per project, at the path the user names** — never invent a
  location; ask once and remember it for the session.
- The spec file (`.txt`) is the source of truth; commit it next to the `.bpmn`.
- Camunda 8 profile: specs target Camunda 8.10 by default (`camunda=8.8` attr
  for an older cluster). Deploy only on an explicit user request:

  ```
  bpmnkit profile create <name> --base-url … --auth-type oauth --client-id … --client-secret …
  bpmnkit build <spec> --deploy
  ```

- Nothing leaves the machine without a deploy flag. Local simulation
  (`@bpmnkit/engine`, the VS Code Run button) has no cluster and no network.
