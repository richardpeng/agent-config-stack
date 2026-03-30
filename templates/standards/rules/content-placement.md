# Content placement

- Personal (follows you everywhere) -> Layer 1: ~/.claude/
- Project-specific (travels with code) -> Layer 2: .claude/
- Org standard (shared across repos) -> Layer 3: standards repo, synced as std-*
- Enforced policy -> Layer 4: MDM

Valid content types under .claude/: skills/, rules/, agents/, settings.json, settings.local.json.
Do not create other directories. Use these types for all content.

Layer 4 only supports CLAUDE.md, managed-settings.json, and managed-mcp.json.
No rules/, skills/, or agents/ directories at the managed path. All enforced instructions go in one CLAUDE.md.

Skills that only make sense at one layer should only exist at that layer.
Rules are always-loaded — prefer skills for reference content.
