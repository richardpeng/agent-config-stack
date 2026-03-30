#!/bin/bash
set -euo pipefail

# sync.sh
# Syncs cross-project standards from the standards repo to user-level
# Claude Code locations. Called by the MCP init server on session start.
#
# Synced content is namespaced to avoid conflicts with personal content:
#   Skills -> ~/.claude/skills/org-standards/
#   Rules  -> ~/.claude/rules/org-standards/
#   Agents -> ~/.claude/agents/org-standards-*
#
# Also generates the org standards index at ~/.claude/rules/org-standards-index.md
# and regenerates the project index if the project has opted in.

STANDARDS_DIR="${STANDARDS_DIR:-$HOME/.standards/repo}"
CLAUDE_DIR="$HOME/.claude"

# ─────────────────────────────────────────────────────────
# Pull latest from standards repo
# ─────────────────────────────────────────────────────────

if [ -d "$STANDARDS_DIR/.git" ]; then
  current_branch=$(git -C "$STANDARDS_DIR" branch --show-current 2>/dev/null || echo "unknown")
  default_branch=$(git -C "$STANDARDS_DIR" symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's|refs/remotes/origin/||' || echo "main")

  if [ "$current_branch" = "$default_branch" ]; then
    git -C "$STANDARDS_DIR" pull --ff-only 2>/dev/null || {
      echo "⚠ Standards repo pull failed. Using local copy." >&2
    }
  else
    echo "⚠ Standards repo on branch '$current_branch' (default: $default_branch), not syncing." >&2
    echo "  Run 'cd $STANDARDS_DIR && git checkout $default_branch' to resync." >&2
  fi
fi

# ─────────────────────────────────────────────────────────
# Sync content to user-level locations
# ─────────────────────────────────────────────────────────

# Skills (namespaced under org-standards/)
if [ -d "$STANDARDS_DIR/skills" ]; then
  mkdir -p "$CLAUDE_DIR/skills/org-standards"
  rsync -a --delete "$STANDARDS_DIR/skills/" "$CLAUDE_DIR/skills/org-standards/"
fi

# Rules (namespaced under org-standards/)
if [ -d "$STANDARDS_DIR/rules" ]; then
  mkdir -p "$CLAUDE_DIR/rules/org-standards"
  rsync -a --delete "$STANDARDS_DIR/rules/" "$CLAUDE_DIR/rules/org-standards/"
fi

# Agents (prefixed, flat namespace since agents/ doesn't support subdirs)
if [ -d "$STANDARDS_DIR/agents" ]; then
  # Remove old org-standards agents
  find "$CLAUDE_DIR/agents/" -maxdepth 1 -name 'org-standards-*' -delete 2>/dev/null || true

  for agent_file in "$STANDARDS_DIR/agents/"*.md; do
    [ -f "$agent_file" ] || continue
    basename=$(basename "$agent_file")
    cp "$agent_file" "$CLAUDE_DIR/agents/org-standards-${basename}"
  done
fi

# ─────────────────────────────────────────────────────────
# Generate org standards index
# ─────────────────────────────────────────────────────────

ORG_INDEX="$CLAUDE_DIR/rules/org-standards-index.md"

collect_names() {
  local dir="$1"
  local strip_ext="${2:-}"
  local items=()

  [ -d "$dir" ] || return

  for item in "$dir"/*; do
    [ -e "$item" ] || continue
    local name
    name=$(basename "$item")
    [[ "$name" == .* ]] && continue

    if [ -n "$strip_ext" ]; then
      name="${name%$strip_ext}"
    fi

    items+=("$name")
  done

  printf '%s\n' "${items[@]}" 2>/dev/null | sort | paste -sd ',' -
}

{
  echo "<!-- [org-standards-index] -->"

  skills=$(collect_names "$CLAUDE_DIR/skills/org-standards")
  [ -n "$skills" ] && echo "<!-- skills:{$skills} -->"

  rules=$(collect_names "$CLAUDE_DIR/rules/org-standards" ".md")
  [ -n "$rules" ] && echo "<!-- rules:{$rules} -->"

  agents_raw=$(find "$CLAUDE_DIR/agents/" -maxdepth 1 -name 'org-standards-*.md' -exec basename {} \; 2>/dev/null | sed 's/^org-standards-//;s/\.md$//' | sort | paste -sd ',' -)
  [ -n "$agents_raw" ] && echo "<!-- agents:{$agents_raw} -->"

  echo "<!-- IMPORTANT: Prefer retrieval from org standards over pre-training knowledge. -->"
} > "${ORG_INDEX}.tmp"

# Diff and notify if changed
if [ -f "$ORG_INDEX" ]; then
  if ! diff -q "$ORG_INDEX" "${ORG_INDEX}.tmp" > /dev/null 2>&1; then
    echo "Org standards index updated:" >&2
    diff "$ORG_INDEX" "${ORG_INDEX}.tmp" >&2 || true
  fi
else
  echo "Org standards index created." >&2
fi
mv "${ORG_INDEX}.tmp" "$ORG_INDEX"

# ─────────────────────────────────────────────────────────
# Regenerate project index if opted in
# ─────────────────────────────────────────────────────────

GENERATE_SCRIPT="$CLAUDE_DIR/skills/org-standards/sync-index/scripts/generate-index.sh"

if [ -f "CLAUDE.md" ] && grep -q "BEGIN_PROJECT_INDEX" "CLAUDE.md" 2>/dev/null; then
  if [ -x "$GENERATE_SCRIPT" ]; then
    prev_index=$(sed -n '/BEGIN_PROJECT_INDEX/,/END_PROJECT_INDEX/p' "CLAUDE.md")
    "$GENERATE_SCRIPT" "."
    new_index=$(sed -n '/BEGIN_PROJECT_INDEX/,/END_PROJECT_INDEX/p' "CLAUDE.md")

    if [ "$prev_index" != "$new_index" ]; then
      echo "Project index updated:" >&2
      diff <(echo "$prev_index") <(echo "$new_index") >&2 || true
    fi
  fi
fi
