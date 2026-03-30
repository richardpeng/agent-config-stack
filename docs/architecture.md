# Claude Code Context Architecture: A Layered Setup Guide

This guide describes a layered architecture for delivering context to Claude Code. Each layer builds on the previous one. Adopt as many layers as your governance needs require.

## Architecture overview

```
┌─────────────────────────────────────────────────────┐
│  Layer 4: Org Governance (MDM)                      │
│  Enforced policies, MCP allowlists, security rules  │
├─────────────────────────────────────────────────────┤
│  Layer 3: Cross-Project Standards (MCP init + sync) │
│  Shared skills, rules, agents, org standards index  │
├─────────────────────────────────────────────────────┤
│  Layer 2: Project (version control)                 │
│  Project knowledge, workflows, validation, tooling  │
├─────────────────────────────────────────────────────┤
│  Layer 1: Personal (user-level files)               │
│  Preferences, personal workflows, personal agents   │
└─────────────────────────────────────────────────────┘
```

Layers are additive. A solo developer working on personal projects needs only Layer 1. A team working on a shared codebase adds Layer 2. An engineering group maintaining conventions across multiple repos adds Layer 3. An organization enforcing security and compliance adds Layer 4.

Higher layers add shared knowledge and constraints. They do not override personal preferences. A developer's formatting style (Layer 1) coexists with project conventions (Layer 2), cross-project standards (Layer 3), and org security policies (Layer 4).

## Content types

The type determines how Claude accesses the content. Each layer section below specifies which content types it supports and their filesystem locations. Layers 1-3 support all content types. Layer 4 supports only CLAUDE.md, managed settings, and managed MCP — no rules, skills, or agents directories.

| Content type | How Claude accesses it | Context cost |
|---|---|---|
| CLAUDE.md | Always loaded, every turn | Persistent (compress aggressively) |
| Settings | Configuration for Claude Code behavior, permissions, hooks | None (not loaded as context) |
| Rules (unconditional) | Always loaded, every turn | Persistent (keep minimal) |
| Rules (path-scoped) | Loaded when Claude reads files matching `paths` glob in frontmatter | On demand |
| Skills | Description always loaded (~100 tokens), full content on invocation | On demand |
| Agents | Description always loaded, runs in isolated context | On demand, isolated |
| Hooks | Deterministic, fires on lifecycle events | None (runs externally) |
| MCP servers | Tool definitions deferred via Tool Search, called on demand | Minimal until used |

## Indexes

Each layer that contains skills, rules, and agents can have a compressed index that helps Claude discover available content. An index is a lightweight, deterministic listing of content names grouped by type:

```
skills:{deploy,pr-review,generate-client}
rules:{project-conventions}
agents:{test-runner,migration-planner}
```

No descriptions or headers from file contents are included. Skill, rule, and agent names must be descriptive enough on their own. This keeps indexes to a few hundred bytes.

Indexes use markdown reference-style link definitions. This format is invisible in rendered markdown (GitHub, VS Code preview, documentation sites) but survives into Claude's context. HTML comments are stripped from CLAUDE.md before context injection, so they cannot be used for content Claude needs to see.

```markdown
<!-- BEGIN_PROJECT_INDEX (auto-generated, do not edit manually) -->
[project-index]: # (skills:{deploy,pr-review,generate-client} rules:{project-conventions} agents:{test-runner,migration-planner})
<!-- END_PROJECT_INDEX -->
```

The HTML comment markers are for the sync script (to locate and regenerate the index). They are stripped before context injection, which is fine — Claude only needs the reference link line. The `[project-index]` label tells Claude what the line is, and the parenthesized content lists available items.

**Project indexes** live in the project's CLAUDE.md and list project-level content. They are managed by the `/sync-index` skill.

**Org standards indexes** live in `~/.claude/rules/` and list cross-project content. They are managed by the Layer 3 sync script.

These are separate indexes at separate layers, each indexing their own scope of content.

## Cross-agent compatibility

This architecture is designed to work with other coding agents that support the Agent Skills open standard (Cursor, Copilot CLI, Gemini CLI, and others).

**AGENTS.md and CLAUDE.md:** Create one as the primary file and symlink the other. Both contain the same content (including the compressed project index inside HTML comments). Claude Code reads CLAUDE.md. Other agents read AGENTS.md. The symlink keeps them in sync without duplication.

```bash
# In a project root (CLAUDE.md as primary, AGENTS.md as symlink)
ln -s CLAUDE.md AGENTS.md
git add AGENTS.md  # Git stores the symlink
```

**Skills:** The SKILL.md format is the Agent Skills open standard. Skills authored for this architecture work in any agent that supports the standard. File locations differ per agent, but the sync script (Layer 3) can copy to multiple agent-specific directories if needed.

**Rules, hooks, agents, MCP config:** These are Claude Code-specific. Other agents have their own equivalents. If multi-agent support becomes necessary, the sync script can be extended to write equivalent configuration for other agents.

---

## Layer 1: Personal

**Who needs this:** Anyone using Claude Code.

**What it provides:** Personal preferences, custom workflows, and context that follows you across all projects.

**Governance:** None. Self-managed.

### Setup

Store personal configuration in a version-controlled dotfiles repo (or a dedicated preferences repo) and symlink entire directories into `~/.claude/`. This ensures all new content added to managed directories is automatically version-controlled without rerunning setup.

```bash
# Example: preferences repo structure
~/dotfiles/claude/
├── CLAUDE.md
├── settings.json
├── rules/
│   └── personal-preferences.md
├── skills/
│   ├── weekly-review/
│   │   └── SKILL.md
│   └── commit-message/
│       └── SKILL.md
└── agents/
    └── researcher.md
```

```bash
# Symlink files and entire directories into ~/.claude/
ln -s ~/dotfiles/claude/CLAUDE.md ~/.claude/CLAUDE.md
ln -s ~/dotfiles/claude/settings.json ~/.claude/settings.json
ln -s ~/dotfiles/claude/rules ~/.claude/rules
ln -s ~/dotfiles/claude/skills ~/.claude/skills
ln -s ~/dotfiles/claude/agents ~/.claude/agents
```

When Layer 3 is also in use, the sync script writes standards content into these symlinked directories using the `std-` prefix (e.g., `~/.claude/skills/std-*/`). Add these to the dotfiles repo's `.gitignore` since they are version-controlled in the standards repo separately:

```gitignore
skills/std-*
rules/std/
rules/std-index.md
agents/std-*
```

The `setup/personal-init.sh` script automates this setup, including interactive migration of existing content.

### Content by type

**CLAUDE.md** (`~/.claude/CLAUDE.md`): Short personal preferences applied to every session. Formatting rules, communication style, default behaviors. Keep this small because it consumes context on every turn.

**Settings** (`~/.claude/settings.json`): Personal Claude Code configuration. Default model, permission rules, environment variables, user-level hooks. Not loaded as context, but controls Claude Code behavior.

**Rules** (`~/.claude/rules/`): Personal directives too specific for CLAUDE.md. Unconditional rules (no frontmatter) load every turn. Path-scoped rules (with `paths` frontmatter) load only when Claude reads matching files. At the personal layer, most rules are unconditional since they reflect preferences that apply everywhere.

**Skills** (`~/.claude/skills/`): Personal workflows invoked via `/skill-name`. Commit message formatting, weekly review procedures, code generation templates. Use skills for anything too large for CLAUDE.md that you want available across projects.

**Agents** (`~/.claude/agents/`): Personal subagents for tasks benefiting from context isolation or persistent memory. A research agent with `memory: user` that accumulates knowledge across sessions. A review agent restricted to read-only tools.

### Content not managed by symlinks

The `~/.claude/` directory also contains content managed by Claude Code itself that should not be symlinked or version-controlled:

**Plugins** (`~/.claude/plugins/`): Installed via `claude plugin install`, managed by Claude Code. Plugins bundle skills, agents, and MCP servers into distributable packages. They are an alternative distribution mechanism to the Layer 3 sync approach, but require an explicit install step per developer.

**Runtime data**: The `~/.claude/` directory contains additional folders for internal state (backups, cache, debug, downloads, file-history, ide, image-cache, paste-cache, plans, projects, session-env, sessions, shell-snapshots, tasks, telemetry, history.jsonl). These are managed by Claude Code and should not be modified, symlinked, or version-controlled.

### Update mechanism

Edit files in your dotfiles repo, commit, and push. Symlinks mean changes are immediately visible to Claude Code. Skills hot-reload within the current session. Agent changes require a session restart or `/agents`. Settings changes require a session restart.

---

## Layer 2: Project

**Who needs this:** Anyone working on a shared codebase, including solo projects that benefit from repo-specific context.

**What it provides:** Project-specific knowledge, workflows, validation, and tooling. Travels with the code via version control. Survives team re-orgs because it's tied to the code, not to a team.

**Governance:** Code review on PRs that modify `.claude/` content.

### File layout

```
<project-root>/
├── CLAUDE.md                    # Project knowledge (always loaded)
├── AGENTS.md -> CLAUDE.md       # Symlink for cross-agent compatibility
├── .claude/
│   ├── settings.json            # Project-level settings and hooks
│   ├── settings.local.json      # Personal overrides (gitignored)
│   ├── skills/
│   │   ├── deploy/
│   │   │   └── SKILL.md
│   │   ├── pr-review/
│   │   │   ├── SKILL.md
│   │   │   └── checklist.md
│   │   └── generate-client/
│   │       ├── SKILL.md
│   │       └── templates/
│   │           └── client.tmpl
│   ├── agents/
│   │   ├── test-runner.md
│   │   └── migration-planner.md
│   └── rules/
│       └── project-conventions.md
└── .mcp.json                    # Project MCP servers (shared with team)
```

### Content by type

**CLAUDE.md** (project root): Compressed, always-in-context project knowledge. Includes a project index (if the project has opted in via `/sync-index`) that lists the project's own skills, agents, and rules. The index uses a reference-style link definition, which is invisible in rendered markdown but survives into Claude's context (unlike HTML comments, which are stripped).

```markdown
# Project: payments-api

Go 1.22, PostgreSQL, gRPC + REST gateway.

<!-- BEGIN_PROJECT_INDEX (auto-generated, do not edit manually) -->
[project-index]: # (skills:{deploy,pr-review,generate-client} rules:{project-conventions} agents:{test-runner,migration-planner})
<!-- END_PROJECT_INDEX -->

## Project structure
src/           - Application code
proto/         - Protobuf definitions
migrations/    - Database migrations
```

**Settings** (`.claude/settings.json`): Project-level Claude Code configuration including hooks, permission rules, and environment variables. Shared via version control. `.claude/settings.local.json` allows personal overrides that are gitignored.

**Rules** (`.claude/rules/`): Project-specific directives. Rules without frontmatter are unconditional — always loaded, every turn. Rules with a `paths` frontmatter field are path-scoped — loaded on demand when Claude reads files matching the glob pattern.

```markdown
---
paths:
  - "src/api/**/*.ts"
  - "src/handlers/**/*.ts"
---
# API conventions
- All handlers return { data, error } shape
- Use zod for request body validation
```

This distinction matters for context management. Unconditional rules consume context every turn, so they should be reserved for directives that apply globally (naming conventions, error handling patterns). Path-scoped rules only load when relevant, making them better for area-specific conventions (API patterns, test structure, migration rules) that would waste context when working in unrelated parts of the codebase. In a large project, prefer path-scoped rules over unconditional ones. Reserve unconditional rules for things that truly apply everywhere.

**Skills** (`.claude/skills/`): Project-specific workflows. Deployment procedures, PR review checklists, code generation templates, testing workflows. Invoked via `/skill-name`.

**Agents** (`.claude/agents/`): Project-specific subagents. A test runner with `permissionMode: bypassPermissions`. A migration planner that researches schema changes in an isolated context.

**Hooks** (in `.claude/settings.json`): Deterministic validation at the project level. Linting after file edits, blocking dangerous commands, running formatters.

```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Write|Edit",
        "hooks": [
          { "type": "command", "command": "./scripts/lint-changed.sh" }
        ]
      }
    ]
  }
}
```

**MCP servers** (`.mcp.json`): Project-specific tooling shared via version control. Database access, CI integration, monitoring dashboards. Every developer who clones the repo gets the same MCP configuration.

```json
{
  "mcpServers": {
    "project-db": {
      "command": "npx",
      "args": ["-y", "@bytebase/dbhub", "--dsn", "${DATABASE_URL}"],
      "env": {}
    }
  }
}
```

### The /sync-index skill

The `sync-index` skill manages the project index in a project's CLAUDE.md (and its AGENTS.md symlink). It scans the project's `.claude/` directory and generates a compressed index of available skills, rules, and agents. It is idempotent: if the index marker exists, it regenerates the index. If no marker exists, it creates one. The index is also regenerated on session start if the marker exists (see Layer 3 sync script).

Developers opt a project in by running `/sync-index` once. After that, the session-start sync keeps the index current automatically.

### Update mechanism

`git pull`. Developers contribute changes via PRs. Skills hot-reload within sessions after a pull. CLAUDE.md changes take effect on next access. Hook and settings changes require a session restart.

### Precedence

Project-level skills and agents take priority over user-level (Layer 1) when names conflict. Project settings merge with user settings. `.claude/settings.local.json` allows personal overrides that don't get committed.

---

## Layer 3: Cross-Project Standards

**Who needs this:** Engineering groups maintaining conventions across multiple repositories.

**What it provides:** Shared coding standards, reusable skills, common agents, and a feedback loop where usage analysis improves the standards over time.

**Governance:** Standards maintained in a dedicated git repo. Changes go through review. Usage data informs updates.

**Why not a "team" layer:** Teams reshuffle during re-orgs. Standards that seem team-specific are usually either project conventions (belong in Layer 2, travel with the code) or emerging org standards (belong here or in Layer 4). Tying distribution to team membership creates orphaned configurations when teams dissolve. This layer is scoped to a standards repo, not to a team roster.

### Distribution mechanism

A minimal MCP server configured at user scope triggers the sync on every session start. The MCP server's only job is to run a sync script during its `initialize` handler. It exposes no tools for Claude to call. MCP is used purely as a lifecycle hook because it fires on every session start regardless of how Claude Code was launched (terminal, IDE, SDK, automation).

The MCP init-only approach is used instead of a shell alias/wrapper because:

- It fires on every session start regardless of launch method (terminal, IDE extension, SDK, scripts)
- It doesn't shadow the `claude` binary, avoiding conflicts with vendor updates
- It uses a documented extension point (MCP server configuration)
- MCP connection status is visible via `/mcp` for debugging

### Standards repo layout

```
standards-repo/
├── skills/
│   ├── api-patterns/
│   │   ├── SKILL.md
│   │   └── examples.md
│   ├── error-handling/
│   │   └── SKILL.md
│   ├── test-conventions/
│   │   ├── SKILL.md
│   │   └── templates/
│   │       └── table-test.tmpl
│   ├── db-migrations/
│   │   └── SKILL.md
│   └── sync-index/               # The project index management skill
│       ├── SKILL.md
│       └── scripts/
│           └── generate-index.sh
├── rules/
│   ├── secrets-policy.md         # Short, critical, always-loaded
│   ├── query-safety.md
│   └── logging-requirements.md
├── agents/
│   ├── standards-reviewer.md     # Review code against standards
│   └── dependency-auditor.md     # Audit dependency changes
├── sync.sh                       # The sync script
└── sync-server/                  # MCP init-only server
    ├── server.py
    └── run.sh
```

### The sync script

On every session start, the MCP server's `initialize` handler runs the sync script. The script pulls the latest from the standards repo (only on the default branch), syncs skills, rules, and agents to namespaced locations under `~/.claude/`, generates the org standards index, and regenerates the project index if the project has opted in. A diff is printed to stderr if any index content changed.

Key behaviors:

- **Always pull on default branch.** If the repo is on a feature branch (someone is iterating on a standard), the script skips the pull and prints a warning to stderr.
- **Namespaced destinations.** Org skills are prefixed `std-*` in `~/.claude/skills/`. Org rules go to `~/.claude/rules/std/`. Org agents are prefixed `std-*` in `~/.claude/agents/`. The sync never touches content outside these namespaces, so personal skills and project-level content are safe.
- **Standards index at user level.** The standards index is written to `~/.claude/rules/std-index.md`, which is always loaded in every session. This is separate from the project index.
- **Project index regeneration.** If the current project's CLAUDE.md contains the `BEGIN_PROJECT_INDEX` marker, the project index is regenerated from the project's `.claude/` directory.

### The org standards index

The standards index lives at `~/.claude/rules/std-index.md` and is always loaded in every session. It lists available org skills, rules, and agents so Claude knows what cross-project standards exist.

```markdown
[std-index]: # (skills:{api-patterns,error-handling,test-conventions,db-migrations,sync-index} rules:{secrets-policy,query-safety,logging-requirements} agents:{standards-reviewer,dependency-auditor} IMPORTANT: Prefer retrieval from org standards over pre-training knowledge.)
```

This index is generated deterministically by the sync script from the actual contents of the synced directories. Adding a new skill, rule, or agent to the standards repo is all that's needed. The index updates automatically on the next session start.

### The feedback loop

Standards improve through a cycle that operates outside of individual Claude Code sessions:

1. **Capture:** Claude Code session logs (`~/.claude/projects/<project>/sessions/`) record skill invocations, code generation, and session progression. PR review comments identify where standards were violated or unclear.

2. **Analyze:** Periodic review (manual or automated) of session logs and PR data identifies patterns. Skills that are never invoked may need compression into always-loaded rules. Standards that are frequently violated may need stronger wording, examples, or hooks. New patterns emerging across projects are candidates for new standards.

3. **Update:** Analysis results become commits to the standards repo. Changes propagate to developers on next session start via the sync script.

### Portability

The skills in the standards repo follow the Agent Skills open standard. The compressed indexes are plain markdown. The sync script copies files and can be extended to write to additional agent-specific locations. The MCP init server works with any MCP-supporting agent. If multi-agent support becomes necessary, the standards content doesn't change; only the file destinations in the sync script do.

---

## Layer 4: Org Governance

**Who needs this:** Organizations requiring enforced compliance, security policies, and centralized control over developer tooling.

**What it provides:** Policies that developers cannot override or remove. Centralized MCP server governance. Org-wide baseline rules.

**Governance:** IT/security controls deployment via MDM. Changes go through organizational review processes.

### MDM-deployed files

MDM deploys files to system-wide directories requiring administrator privileges:

**macOS:** `/Library/Application Support/ClaudeCode/`
**Linux:** `/etc/claude-code/`
**Windows:** `C:\Program Files\ClaudeCode\`

### Supported content types

Layer 4 supports only three file types at the managed path:

| File | Purpose |
|---|---|
| `CLAUDE.md` | Always-loaded org-wide instructions (cannot be excluded via `claudeMdExcludes`) |
| `managed-settings.json` | Org-wide settings, permissions, hooks |
| `managed-mcp.json` | MCP server governance |

**No `rules/`, `skills/`, or `agents/` directories are supported at the managed path.** All always-loaded content must go in the single `CLAUDE.md` file. This makes Layer 4 a blunt instrument by design: a small number of non-negotiable directives, not a structured content library. Structured, multi-file standards belong in Layer 3.

### Content by type

**CLAUDE.md** (`CLAUDE.md` at the managed path): Always-loaded org-wide instructions applied to every session for every developer on the machine. Cannot be excluded by individual settings. Use for security-critical directives that must always be present. Keep small — it consumes context every turn.

**Managed settings** (`managed-settings.json`): Org-wide Claude Code configuration that cannot be overridden. Permission rules, denied tools, environment variables, hooks.

```json
{
  "permissions": {
    "deny": ["Bash(curl * | sh)", "Bash(wget * | sh)"]
  },
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Write|Edit",
        "hooks": [
          { "type": "command", "command": "/usr/local/bin/org-security-scan.sh" }
        ]
      }
    ]
  },
  "env": {
    "MAX_MCP_OUTPUT_TOKENS": "25000"
  }
}
```

**MCP governance** (`managed-mcp.json`): Controls which MCP servers are available. Two postures:

*Exclusive control:* Deploy a fixed set of approved MCP servers. Developers cannot add their own.

```json
{
  "mcpServers": {
    "approved-github": {
      "type": "http",
      "url": "https://api.githubcopilot.com/mcp/"
    },
    "approved-sentry": {
      "type": "http",
      "url": "https://mcp.sentry.dev/mcp"
    }
  }
}
```

*Policy-based control:* Allow developers to add their own servers within guardrails.

```json
{
  "allowedMcpServers": [
    { "serverUrl": "https://mcp.github.com/*" },
    { "serverUrl": "https://mcp.sentry.dev/*" },
    { "serverUrl": "https://*.internal.company.com/*" }
  ],
  "deniedMcpServers": [
    { "serverUrl": "https://*.untrusted-domain.com/*" }
  ]
}
```

**Org-wide rules** (via `CLAUDE.md`): Since Layer 4 has no `rules/` directory, all always-loaded directives go in the managed `CLAUDE.md`. This file cannot be excluded by individual settings. Use sparingly because it consumes context on every turn for every developer. Reserve for security-critical requirements.

### What does NOT go at this layer

General coding standards belong in Layer 3, not Layer 4. The MDM update cycle (daily at best, 15-minute minimum) is too slow for content that improves through usage analysis. Layer 3's git-based sync updates per session start.

Project-specific validation belongs at Layer 2 where it travels with the codebase.

The Layer 3 standards sync MCP server must be on the Layer 4 allowlist if MCP governance is in exclusive-control mode.

### Precedence

MDM-deployed settings have the highest precedence and cannot be overridden by any other layer. This is by design: org policies are constraints, not suggestions.

### Important limitation

Enterprise/managed skills exist as a feature for the Claude API and claude.ai web interface, but they do not sync to Claude Code. Skills uploaded via the Skills API or provisioned through claude.ai organization settings are not available in Claude Code sessions. For Claude Code, skill distribution requires the file-based mechanisms described in this guide (Layer 3 sync, Layer 2 version control, or Layer 1 manual setup).

---

## Layer interaction

### Precedence order

When content conflicts across layers, higher-numbered layers constrain lower ones for governance (Layer 4 permissions override everything), but lower-numbered layers take priority for content (a project skill overrides an org skill with the same name).

| Conflict type | Resolution |
|---|---|
| Skill name collision | Project (Layer 2) > User (Layer 1). Org (Layer 3) uses `std-` prefix to avoid collisions. |
| Agent name collision | Project (Layer 2) > User (Layer 1). Org (Layer 3) uses `std-` prefix. |
| Settings conflict | MDM (Layer 4) > Project (Layer 2) > User (Layer 1). |
| MCP server governance | MDM allowlist/denylist (Layer 4) constrains all other layers. |
| CLAUDE.md + rules content | All CLAUDE.md files and rules from all layers are loaded into the same context. They accumulate — nothing overrides. If any two files give contradictory instructions, there is no guaranteed winner. Avoid contradictions rather than relying on precedence. Layer 4 has no rules directory; use its CLAUDE.md instead. |

### Indexes by layer

| Layer | Index location | What it indexes | Managed by |
|---|---|---|---|
| 2 (Project) | CLAUDE.md (HTML comments) | Project skills, rules, agents | `/sync-index` skill |
| 3 (Cross-project) | `~/.claude/rules/std-index.md` | Org standards skills, rules, agents | Sync script |

Layer 1 (Personal) typically doesn't need an index because personal content is small and managed directly. Layer 4 (Org) content is enforced via settings, not indexed.

### Update speed by layer

| Layer | Update mechanism | Propagation speed |
|---|---|---|
| 1 (Personal) | Direct edit + symlink | Instant |
| 2 (Project) | `git pull` | Per pull |
| 3 (Cross-project) | MCP init sync | Per session start |
| 4 (Org) | MDM push | Daily (15-min minimum) |

### Feedback sources by layer

| Layer | Who provides feedback | How feedback is incorporated |
|---|---|---|
| 1 (Personal) | Developer's own experience | Direct edits |
| 2 (Project) | Team members via PRs | Code review |
| 3 (Cross-project) | Usage analysis, session logs, PR data | Standards repo commits |
| 4 (Org) | Security/compliance review | MDM deployment cycle |

---

## Choosing your layers

**Solo developer, personal projects:**
Layer 1 only. Symlink your preferences from a dotfiles repo. Create personal skills and agents. No infrastructure needed.

**Solo developer, multiple repos with shared conventions:**
Layers 1 + 3. Set up the standards repo and MCP init sync. Skip Layer 2 if your projects don't need project-specific context beyond what Layer 3 provides.

**Team with shared codebases:**
Layers 1 + 2. Project-level `.claude/` directory in version control. Each developer has their own Layer 1 preferences. No cross-project infrastructure needed if conventions are consistent within each repo.

**Engineering group, multiple repos, shared standards:**
Layers 1 + 2 + 3. Add the standards repo and MCP init sync for cross-project consistency. Use `/sync-index` to opt projects into the compressed project index.

**Organization with compliance requirements:**
All four layers. Add MDM-deployed governance on top of everything else. Layer 4 constrains what the other layers can do but doesn't replace their content.

---

## Which layer does this belong in?

When adding new content (a skill, rule, agent, or tool), ask: **who benefits from consistency?**

| If the content is... | It belongs in... | Because... |
|---|---|---|
| A personal preference or individual workflow | **Layer 1 (Personal)** | Variation across people is fine |
| Specific to a single codebase | **Layer 2 (Project)** | It only makes sense in that repo's context |
| Something that should be consistent across projects and people | **Layer 3 (Standards)** | Org-wide consistency is the goal |
| A security policy or hard constraint that cannot be overridden | **Layer 4 (Governance)** | Enforcement, not guidance |

**Examples:**

- Editor formatting preferences → Layer 1
- "This repo uses a monorepo layout with packages/" → Layer 2
- Project bootstrap script → Layer 3 (consistent project structure across the org)
- "Never send code to third-party paste services" → Layer 4

**When in doubt:** if you're tempted to put something in Layer 1 but would want every new team member to have it too, it's Layer 3. If you're tempted to put something in Layer 2 but it applies to all your repos, it's also Layer 3. Layer 3 is the default for anything that isn't clearly personal or clearly project-specific.

---

## Design decisions

**Passive context over auto-invocation.** Vercel's agent evals show that always-loaded content (CLAUDE.md, rules files) is more reliably applied than content that depends on the agent deciding to retrieve it. The architecture uses compressed indexes in always-loaded files pointing to skills for progressive disclosure. Path-scoped rules (with `paths` frontmatter) are a middle ground: they load automatically but only when Claude reads matching files, keeping context lean without depending on the agent to decide to retrieve them.

**MCP as a lifecycle hook, not a knowledge delivery mechanism.** The Layer 3 MCP server's only job is to run a sync script on session start. It exposes no tools. This avoids the auto-invocation reliability problem while ensuring universal session-start coverage.

**Project over team.** Teams reshuffle during re-orgs. Standards tied to team membership become orphaned. This architecture scopes content to projects (which outlive teams) and organizations (which outlive re-orgs).

**Reference-style links for indexes.** Claude Code strips HTML comments from CLAUDE.md before context injection. Indexes use markdown reference-style link definitions (`[label]: # (content)`) instead, which are invisible in rendered markdown but survive into Claude's context. The HTML comment markers around the index block are retained for the sync script to locate and regenerate the index — they are stripped, but only the reference link line needs to reach Claude.

**Whole-directory symlinks for Layer 1.** Instead of symlinking individual files, entire directories (`~/.claude/skills/`, `~/.claude/agents/`, `~/.claude/rules/`) are symlinked to the dotfiles repo. New content added to these directories is automatically version-controlled.
