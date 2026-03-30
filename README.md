# agent-config-stack

A layered architecture for managing AI coding agent configuration. Designed for Claude Code, compatible with any agent supporting the [Agent Skills](https://agentskills.io) open standard.

## The problem

AI coding agents need context to work effectively: coding conventions, project knowledge, validation rules, workflow instructions. As usage scales from a single developer to teams to organizations, that context needs to be delivered at the right scope, with the right update speed, and with the right governance.

## The architecture

Four layers, adopted incrementally:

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

## Quick start

### Layer 1: Personal setup

```bash
chmod +x setup/layer1-init.sh
./setup/layer1-init.sh
```

Creates a version-controlled dotfiles structure for your personal Claude Code configuration. Symlinks entire directories into `~/.claude/` so all new content is automatically tracked. Handles migration of existing content interactively.

### Layer 2: Project setup

```bash
chmod +x setup/layer2-init.sh
cd /path/to/your/project
/path/to/agent-config-stack/setup/layer2-init.sh
```

Scaffolds `.claude/` directory structure, creates CLAUDE.md with a project index marker, symlinks AGENTS.md, and configures `.gitignore`.

### Layer 3: Cross-project standards

```bash
chmod +x setup/layer3-init.sh
./setup/layer3-init.sh
```

Creates a standards repo from the template (or clones an existing one), installs a minimal MCP server that syncs standards on every session start, and runs the initial sync. Projects opt in to the standards index by running `/sync-index`.

### Layer 4: Org governance

See `templates/layer4/` for MDM template files. Layer 4 requires administrator deployment and is not scripted.

## Documentation

- [Architecture guide](docs/architecture.md): Full description of each layer, content types, indexes, precedence rules, and how to choose your layers.
- [Skills vs. subagents](docs/skills-vs-subagents.md): When to use each context delivery mechanism (CLAUDE.md, skills, subagents, MCP servers) and the auto-invocation reliability problem.

## Repository structure

```
agent-config-stack/
├── setup/
│   ├── layer1-init.sh          # Personal setup with migration
│   ├── layer2-init.sh          # Project scaffolding
│   └── layer3-init.sh          # Standards infra setup
├── templates/
│   ├── layer1/                 # Dotfiles starter (CLAUDE.md, settings.json)
│   ├── layer2/                 # Project scaffold (CLAUDE.md, settings.json)
│   ├── layer3/                 # Standards repo starter
│   │   ├── skills/sync-index/  # Index management skill
│   │   ├── rules/              # Starter rules directory
│   │   ├── agents/             # Starter agents directory
│   │   ├── sync.sh             # Standards sync script
│   │   └── sync-server/        # MCP init-only server
│   └── layer4/                 # MDM templates (reference only)
└── docs/
    ├── architecture.md
    └── skills-vs-subagents.md
```

## Key design decisions

**Passive context over auto-invocation.** Vercel's agent evals show that always-loaded content (CLAUDE.md, rules files) is more reliably applied than content that depends on the agent deciding to retrieve it. The architecture uses compressed indexes in always-loaded files pointing to skills for progressive disclosure.

**MCP as a lifecycle hook, not a knowledge delivery mechanism.** The Layer 3 MCP server's only job is to run a sync script on session start. It exposes no tools. This avoids the auto-invocation reliability problem while ensuring universal session-start coverage.

**Project over team.** Teams reshuffle during re-orgs. Standards tied to team membership become orphaned. This architecture scopes content to projects (which outlive teams) and organizations (which outlive re-orgs).

**Whole-directory symlinks for Layer 1.** Instead of symlinking individual files, entire directories (`~/.claude/skills/`, `~/.claude/agents/`, `~/.claude/rules/`) are symlinked to the dotfiles repo. New content added to these directories is automatically version-controlled.

## License

MIT
