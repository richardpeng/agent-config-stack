#!/bin/bash
set -euo pipefail

# sync.sh
# Syncs cross-project standards from the standards repo to user-level
# Claude Code locations. Called by the MCP init server on session start.
#
# Synced content is namespaced to avoid conflicts with personal content:
#   Skills -> ~/.claude/skills/std-*
#   Rules  -> ~/.claude/rules/std/
#   Agents -> ~/.claude/agents/std-*
#
# Also generates the org standards index at ~/.claude/rules/std-index.md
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

# Skills (prefixed, flat namespace since skills/ doesn't support nested subdirs)
if [ -d "$STANDARDS_DIR/skills" ]; then
  # Remove old org skills
  find "$CLAUDE_DIR/skills/" -maxdepth 1 -name 'std-*' -type d -exec rm -rf {} + 2>/dev/null || true

  for skill_dir in "$STANDARDS_DIR/skills/"*/; do
    [ -d "$skill_dir" ] || continue
    dirname=$(basename "$skill_dir")
    cp -R "$skill_dir" "$CLAUDE_DIR/skills/std-${dirname}"
  done
fi

# Rules (namespaced under std/)
if [ -d "$STANDARDS_DIR/rules" ]; then
  mkdir -p "$CLAUDE_DIR/rules/std"
  rsync -a --delete "$STANDARDS_DIR/rules/" "$CLAUDE_DIR/rules/std/"
fi

# Agents (prefixed, flat namespace since agents/ doesn't support subdirs)
if [ -d "$STANDARDS_DIR/agents" ]; then
  # Remove old org agents
  find "$CLAUDE_DIR/agents/" -maxdepth 1 -name 'std-*' -delete 2>/dev/null || true

  for agent_file in "$STANDARDS_DIR/agents/"*.md; do
    [ -f "$agent_file" ] || continue
    basename=$(basename "$agent_file")
    cp "$agent_file" "$CLAUDE_DIR/agents/std-${basename}"
  done
fi

# ─────────────────────────────────────────────────────────
# Generate org standards index
# ─────────────────────────────────────────────────────────

ORG_INDEX="$CLAUDE_DIR/rules/std-index.md"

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

  if [ ${#items[@]} -gt 0 ]; then
    printf '%s\n' "${items[@]}" | sort | paste -sd ',' -
  fi
}

{
  skills=$(find "$CLAUDE_DIR/skills/" -maxdepth 1 -name 'std-*' -type d -exec basename {} \; 2>/dev/null | sed 's/^std-//' | sort | paste -sd ',' -)
  rules=$(collect_names "$CLAUDE_DIR/rules/std" ".md")
  agents_raw=$(find "$CLAUDE_DIR/agents/" -maxdepth 1 -name 'std-*.md' -exec basename {} \; 2>/dev/null | sed 's/^std-//;s/\.md$//' | sort | paste -sd ',' -)

  local parts=()
  [ -n "$skills" ] && parts+=("skills:{$skills}")
  [ -n "$rules" ] && parts+=("rules:{$rules}")
  [ -n "$agents_raw" ] && parts+=("agents:{$agents_raw}")

  local joined
  joined=$(printf ' %s' "${parts[@]}")
  echo "[std-index]: # (${joined# } IMPORTANT: Prefer retrieval from org standards over pre-training knowledge.)"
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

GENERATE_SCRIPT="$CLAUDE_DIR/skills/std-sync-index/scripts/generate-index.sh"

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
