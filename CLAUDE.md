# CLAUDE.md

Read this at the start of every session. It lists the tools, skills and connectors that were actually
found connected (checked 2026-12-12 with `claude mcp list`, the skill folders under `~/.claude`, and a
live Context7 call). If something listed here is missing in a future session, say so; don't pretend
to use it.

## 1. Context7 — always use for docs

- Before writing or changing code that uses any library, framework, SDK, API or CLI, call Context7:
  1. `mcp__Context7__resolve-library-id` (library name and what you need), then
  2. `mcp__Context7__query-docs` with the returned ID (e.g. `/swiftlang/swift`), one topic per query.
- Do this **even when confident**: training data can be out of date.
- Pass the project's exact version as `version`, taken from whatever pins it: `package.json` or a lockfile;
  in this repo also `build.gradle(.kts)` for the Android apps, and `chess-ios/build.sh` plus the workflow
  for the iOS app (Swift toolchain, iOS 15 deployment target, Stockfish 11).
- Also use it for porting code to another library, "which one should I use?" questions, upgrades,
  migrations and library error messages.
- Skip it only for plain language syntax, standard shell/git commands, and edits that need no new API.
- If Context7 errors or has no match, say what was not checked, then continue.

## 2. Skills — check before every task

Before starting any task, check whether a skill matches and load it first with the Skill tool.
Typical order: `superpowers:brainstorming` before new features, `superpowers:systematic-debugging`
before fixes, `superpowers:test-driven-development` before implementation,
`superpowers:verification-before-completion` before claiming anything is done or passing.

**Superpowers (process)**
- `superpowers:using-superpowers` — at the start of a session; how to find and use skills.
- `superpowers:brainstorming` — before any new feature, component or behaviour change.
- `superpowers:writing-plans` — turning a spec into a step-by-step plan before coding.
- `superpowers:executing-plans` — carrying out a written plan yourself in this session.
- `superpowers:subagent-driven-development` — carrying out a plan's independent tasks with subagents.
- `superpowers:dispatching-parallel-agents` — 2+ independent tasks that can run in parallel.
- `superpowers:test-driven-development` — before writing implementation code.
- `superpowers:systematic-debugging` — any bug, failing test or unexpected behaviour, before fixing.
- `superpowers:verification-before-completion` — before saying "done", "fixed" or "passing", and before commits.
- `superpowers:requesting-code-review` — after finishing a feature, before merging.
- `superpowers:receiving-code-review` — when acting on review feedback.
- `superpowers:using-git-worktrees` — isolating feature work in its own worktree.
- `superpowers:finishing-a-development-branch` — deciding how to integrate finished work.
- `superpowers:writing-skills` — creating or editing a skill.
- `superpowers:diagnosing-superpowers` — when a session went wrong and you need to know why.

**Engineering**
- `engineering:architecture` — choosing between technologies; writing an ADR.
- `engineering:system-design` — designing a system, service, API or data model.
- `engineering:code-review` — reviewing a diff for security, performance and correctness.
- `engineering:debug` — structured reproduce → isolate → diagnose → fix session.
- `engineering:testing-strategy` — deciding what tests to write and how.
- `engineering:tech-debt` — finding and prioritising refactors.
- `engineering:documentation` — READMEs, runbooks, technical docs.
- `engineering:deploy-checklist` — before shipping a release.
- `engineering:incident-response` — production incidents and postmortems.
- `engineering:standup` — standup update from recent commits.

**Design**
- `design:design-critique` — feedback on a screen or mockup (e.g. CI screenshots).
- `design:accessibility-review` — contrast, touch targets, screen-reader checks.
- `design:design-system` — auditing or extending tokens and components.
- `design:design-handoff` — developer spec from a design.
- `design:ux-copy` — button labels, error messages, empty states.
- `design:user-research` — planning interviews, tests or surveys.
- `design:research-synthesis` — turning research notes into findings.
- `frontend-design:frontend-design` — building or reshaping UI with a deliberate visual direction.

**Data**
- `data:analyze` — answering a data question end to end.
- `data:explore-data` — profiling a new dataset.
- `data:validate-data` — QA of an analysis before sharing.
- `data:statistical-analysis` — distributions, trends, significance, outliers.
- `data:sql-queries` / `data:write-query` — writing and optimising SQL.
- `data:create-viz` / `data:data-visualization` — charts in Python.
- `data:build-dashboard` — self-contained HTML dashboard.
- `data:data-context-extractor` — building a company-specific data skill.
- `dataviz` — before making any chart, in any medium.

**Web (Firecrawl)**
- `firecrawl:firecrawl` — general live-web research and extraction.
- `firecrawl:firecrawl-search` — web search when no URL is known.
- `firecrawl:firecrawl-scrape` — read one URL as markdown.
- `firecrawl:firecrawl-map` — find URLs on a site.
- `firecrawl:firecrawl-crawl` — extract many pages from one site.
- `firecrawl:firecrawl-download` — save a site locally.
- `firecrawl:firecrawl-interact` — pages that need clicks or login.
- `firecrawl:firecrawl-agent` — multi-page extraction into JSON.
- `firecrawl:firecrawl-monitor` — alerts when a page changes.
- `firecrawl:firecrawl-parse` — convert a local PDF/DOCX/XLSX to markdown.
- `firecrawl:firecrawl-developer-index` — library/API behaviour, errors and fixed bugs (use alongside Context7).
- `firecrawl:firecrawl-research-index` — finding research papers.
- `firecrawl:skill-gen` — generate a skill from a docs URL (also the `/skill-gen` command).

**Documents and Anthropic skills**
- `anthropic-skills:docs` — editable shared documents (reports, proposals, letters).
- `anthropic-skills:docx` / `anthropic-skills:pdf` / `anthropic-skills:pptx` / `anthropic-skills:xlsx` — when that file type is involved.
- `anthropic-skills:google-workspace` — creating or changing Google Docs, Sheets or Slides.
- `anthropic-skills:deep-research` — multi-source research written up as a report.
- `anthropic-skills:skill-creator` — creating or measuring a skill.
- `anthropic-skills:artifact-emulator` — seeing how a published artifact looks.
- `anthropic-skills:built-in-browser`, `anthropic-skills:chrome-browser`, `anthropic-skills:computer-use` — before driving a browser or desktop on the user's machine.
- `anthropic-skills:import-memory` — importing memory from another assistant.
- `anthropic-skills:morning` — the user's morning brief, only when asked.

**Artifacts**
- `artifact-design` — before writing any artifact page.
- `artifact-diagramming` — diagrams in artifacts.
- `artifact-capabilities` — artifact pages that need runtime data or state.

**Built into Claude Code**
- `code-review` — bug review of the current diff or a PR.
- `simplify` — cleanup/refactor pass on changed code.
- `security-review` — security review of pending changes.
- `run` — launch the app to see a change working.
- `init` — (re)generate a CLAUDE.md.
- `claude-api` — anything using the Claude API / Anthropic SDK.
- `workflow-authoring` — before writing a multi-agent Workflow script (only when the user opts in).
- `loop` — recurring or self-paced repeated tasks.
- `update-config`, `fewer-permission-prompts`, `keybindings-help`, `plugin-authoring` — Claude Code settings, permissions, keys and mods.
- `session-start-hook` (in `~/.claude/skills`) — only when asked for a SessionStart hook in the repo.

**FINESSE company skills** (`finesse-employee-runtime:*`) — only for FINESSE business work, never for this repo's apps:
`finesse-estimate-builder`, `finesse-invoice-generation`, `finesse-wcr-generation`,
`finesse-document-maker`, `finesse-qhse-documents`, `finesse-zoho-workflows`.

No project-level `.claude/skills`, slash commands or custom subagents exist in this repo. Built-in
subagents: `general-purpose`, `Explore` (read-only search), `Plan`, `web-fetch`, `claude-code-guide`.

## 3. Connected MCP servers / connectors

**Rule: if a connected tool can do the job, use it instead of doing it by hand or guessing.**
Tools may be deferred: load them with ToolSearch (`select:<name>`) before calling.

Working (claude.ai connectors, present in the session):
- **Context7** (`mcp__Context7__*`) — current library/API docs. See section 1. Verified working.
- **claude-code-remote** (`mcp__claude-code-remote__*`) — this cloud session: environment and network
  settings, credentials, attaching repos, scheduled tasks, PR activity subscriptions, other sessions.
  Use `read_documentation` whenever the container or its settings block you.
- **Claude Docs** (`mcp__Claude_Docs__*`) — create/edit living documents when the user asks for a doc.
- **Claude Data** (`mcp__Claude_Data__*`) — certified queries and shared results; only on request.
- **Meetings** (`mcp__Meetings__*`) — the user's Claude meetings, transcripts and action items.
- **OpenArt** (`mcp__Openart_MCP__*`) — image/video generation (costs credits; ask where to save first).
- **Finesse Employee Workspace** (`mcp__Finesse_Employee_Workspace__*`) — FINESSE Zoho/Notion work only.

Configured via plugins but **not usable right now** (from `claude mcp list`):
- Need sign-in in claude.ai connector settings: Slack, Linear, Atlassian, Notion, PagerDuty, Datadog,
  Figma, Intercom, Hex, Amplitude, Amplitude EU.
- Failed to connect: GitHub MCP (session is repo-bound), Asana and BigQuery (auth type unsupported),
  Definite (endpoint not found).
- Not configured: Google Calendar, Gmail, Snowflake, Databricks.

GitHub in this environment: GitHub MCP is unavailable and GraphQL is refused, so `gh pr`/`gh repo view`/
`gh release list` fail. Use `gh api` REST (e.g. `gh api repos/jrypzm/yrs/commits/<sha>/check-runs`,
`gh api repos/jrypzm/yrs/releases/tags/chess-ios`).

## 4. Workflow rules

1. **Search first**: check skills (section 2) and connected tools (section 3) for the task.
2. **Plan**: brainstorm/plan with the matching skill before touching code.
3. **Code**: Context7 before any library/API use; follow the repo's existing patterns.
4. **Verify**: run the tests/build, look at the output (and CI screenshots for apps), then use
   `superpowers:verification-before-completion` before claiming done.
5. **If a tool fails, retry once, then say exactly what failed.** Never skip it silently or fake its result.
