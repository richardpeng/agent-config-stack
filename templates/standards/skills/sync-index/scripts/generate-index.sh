#!/bin/bash
set -euo pipefail

# generate-index.sh
# Deterministically generates a compressed content index from a project's
# .claude/ directory and writes it into CLAUDE.md between markers.
#
# Usage: generate-index.sh [project-root]
#   project-root: defaults to current directory
#
# If CLAUDE.md has BEGIN_PROJECT_INDEX / END_PROJECT_INDEX markers,
# the index between them is regenerated.
# If no markers exist, the index block is appended.

PROJECT_DIR="${1:-.}"
CLAUDE_MD="$PROJECT_DIR/CLAUDE.md"
CLAUDE_DIR="$PROJECT_DIR/.claude"

# Collect items from a directory, sorted, as comma-separated list
collect_items() {
  local dir="$1"
  local strip_ext="${2:-}"
  local items=()

  [ -d "$dir" ] || return

  for item in "$dir"/*; do
    [ -e "$item" ] || continue
    local name
    name=$(basename "$item")

    # Skip hidden files and org (managed by Layer 3)
    [[ "$name" == .* ]] && continue
    [[ "$name" == std-* ]] && continue

    if [ -n "$strip_ext" ]; then
      name="${name%$strip_ext}"
    fi

    items+=("$name")
  done

  # Sort and join with commas
  if [ ${#items[@]} -gt 0 ]; then
    printf '%s\n' "${items[@]}" | sort | paste -sd ',' -
  fi
}

# Build the index content
build_index() {
  local skills rules agents
  local has_content=false

  skills=$(collect_items "$CLAUDE_DIR/skills")
  rules=$(collect_items "$CLAUDE_DIR/rules" ".md")
  agents=$(collect_items "$CLAUDE_DIR/agents" ".md")

  local parts=()

  [ -n "$skills" ] && parts+=("skills:{$skills}")
  [ -n "$rules" ] && parts+=("rules:{$rules}")
  [ -n "$agents" ] && parts+=("agents:{$agents}")

  echo "<!-- BEGIN_PROJECT_INDEX (auto-generated, do not edit manually) -->"
  if [ ${#parts[@]} -gt 0 ]; then
    local joined
    joined=$(printf ' %s' "${parts[@]}")
    echo "[project-index]: # (${joined# })"
  else
    echo "[project-index]: # ()"
  fi
  echo "<!-- END_PROJECT_INDEX -->"
}

# ─────────────────────────────────────────────────────────
# Main
# ─────────────────────────────────────────────────────────

if [ ! -f "$CLAUDE_MD" ]; then
  echo "Error: $CLAUDE_MD not found" >&2
  exit 1
fi

if [ ! -d "$CLAUDE_DIR" ]; then
  echo "Error: $CLAUDE_DIR not found" >&2
  exit 1
fi

NEW_INDEX=$(build_index)

if grep -q "BEGIN_PROJECT_INDEX" "$CLAUDE_MD" 2>/dev/null; then
  # Replace existing index between markers
  # Use a temp file for atomic replacement
  TMPFILE=$(mktemp)
  trap 'rm -f "$TMPFILE"' EXIT

  awk '
    /BEGIN_PROJECT_INDEX/ { skip=1; next }
    /END_PROJECT_INDEX/   { skip=0; next }
    !skip { print }
  ' "$CLAUDE_MD" > "$TMPFILE"

  # Find the line number where the old index started and insert new one
  # Simpler approach: rebuild the file
  {
    awk '/BEGIN_PROJECT_INDEX/ { found=1; exit } { print }' "$CLAUDE_MD"
    echo "$NEW_INDEX"
    awk 'BEGIN{skip=0} /END_PROJECT_INDEX/ { skip=0; next } skip { next } /BEGIN_PROJECT_INDEX/ { skip=1; next } { print }' "$CLAUDE_MD" | tail -n +2
  } > "$TMPFILE"

  # Only update if content changed
  if ! diff -q <(sed -n '/BEGIN_PROJECT_INDEX/,/END_PROJECT_INDEX/p' "$CLAUDE_MD") <(echo "$NEW_INDEX") > /dev/null 2>&1; then
    mv "$TMPFILE" "$CLAUDE_MD"
  fi
else
  # Append index to end of file
  echo "" >> "$CLAUDE_MD"
  echo "$NEW_INDEX" >> "$CLAUDE_MD"
fi
