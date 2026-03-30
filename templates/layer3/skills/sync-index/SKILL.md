---
name: sync-index
description: Create or regenerate the project content index in this project's CLAUDE.md
disable-model-invocation: true
allowed-tools: Read, Write, Bash
---

Create or regenerate the compressed project index in this project's
CLAUDE.md file.

Scan .claude/skills/, .claude/rules/, and .claude/agents/ for
available content. Generate an index in directory-mirroring format
using only names (no descriptions or file contents).

If CLAUDE.md contains a BEGIN_PROJECT_INDEX marker, regenerate the
index between the markers.

If no marker exists, add the index block to the end of CLAUDE.md.

The index is wrapped in HTML comments for invisible rendering in
markdown viewers while remaining visible to agents reading the raw file.

Run the generation script:
!`${CLAUDE_SKILL_DIR}/scripts/generate-index.sh`
