#!/bin/bash
set -euo pipefail

# Layer 2: Project configuration setup
# Scaffolds .claude/ directory structure and CLAUDE.md in the current project.
# Designed for version-controlled projects. Changes are visible via git diff.

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'
BOLD='\033[1m'

info()  { echo -e "${CYAN}[info]${NC}  $*"; }
warn()  { echo -e "${YELLOW}[warn]${NC}  $*"; }
ok()    { echo -e "${GREEN}[ok]${NC}    $*"; }
err()   { echo -e "${RED}[error]${NC} $*"; }

confirm() {
  local prompt="$1"
  local default="${2:-n}"
  local yn
  if [ "$default" = "y" ]; then
    read -rp "$(echo -e "${BOLD}$prompt [Y/n]:${NC} ")" yn
    yn="${yn:-y}"
  else
    read -rp "$(echo -e "${BOLD}$prompt [y/N]:${NC} ")" yn
    yn="${yn:-n}"
  fi
  case "$yn" in [Yy]*) return 0 ;; *) return 1 ;; esac
}

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TEMPLATES_DIR="$SCRIPT_DIR/../templates/project"
PROJECT_DIR="${1:-$(pwd)}"

echo ""
echo -e "${BOLD}Layer 2: Project Configuration Setup${NC}"
echo "Scaffolds .claude/ directory and CLAUDE.md for this project."
echo ""
info "Project directory: $PROJECT_DIR"
echo ""

# Check we're in a git repo
if ! git rev-parse --is-inside-work-tree > /dev/null 2>&1; then
  warn "Not inside a git repository."
  if ! confirm "Continue anyway?"; then
    echo "Aborted."
    exit 0
  fi
fi

# Check we're at the repo root
GIT_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || echo "$PROJECT_DIR")
if [ "$PROJECT_DIR" != "$GIT_ROOT" ]; then
  warn "Not at repository root ($GIT_ROOT)."
  if ! confirm "Set up Layer 2 here instead of at the repo root?"; then
    echo "Run this script from $GIT_ROOT"
    exit 0
  fi
fi

echo ""

# ─────────────────────────────────────────────────────────
# Phase 1: Create .claude/ directory structure
# ─────────────────────────────────────────────────────────

info "Creating .claude/ directory structure..."

for dir in skills agents rules; do
  if [ ! -d ".claude/$dir" ]; then
    mkdir -p ".claude/$dir"
    ok "Created .claude/$dir/"
  else
    ok "Already exists: .claude/$dir/"
  fi
done

echo ""

# ─────────────────────────────────────────────────────────
# Phase 2: Settings files
# ─────────────────────────────────────────────────────────

# settings.json
if [ ! -f ".claude/settings.json" ]; then
  if [ -f "$TEMPLATES_DIR/settings.json" ]; then
    cp "$TEMPLATES_DIR/settings.json" ".claude/settings.json"
    ok "Created .claude/settings.json from template"
  fi
else
  ok "Already exists: .claude/settings.json"
fi

# .gitignore entry for settings.local.json
if [ -f ".gitignore" ]; then
  if ! grep -q "settings.local.json" ".gitignore" 2>/dev/null; then
    echo ".claude/settings.local.json" >> ".gitignore"
    ok "Added .claude/settings.local.json to .gitignore"
  fi
elif [ -f "$GIT_ROOT/.gitignore" ]; then
  if ! grep -q "settings.local.json" "$GIT_ROOT/.gitignore" 2>/dev/null; then
    echo ".claude/settings.local.json" >> "$GIT_ROOT/.gitignore"
    ok "Added .claude/settings.local.json to .gitignore"
  fi
else
  echo ".claude/settings.local.json" > ".gitignore"
  ok "Created .gitignore with settings.local.json entry"
fi

echo ""

# ─────────────────────────────────────────────────────────
# Phase 3: CLAUDE.md
# ─────────────────────────────────────────────────────────

if [ -f "CLAUDE.md" ]; then
  ok "CLAUDE.md already exists"

  # Check if it already has a project index
  if grep -q "BEGIN_PROJECT_INDEX" "CLAUDE.md" 2>/dev/null; then
    ok "Project index marker already present in CLAUDE.md"
  else
    echo ""
    if confirm "Add project index marker to existing CLAUDE.md?" "y"; then
      echo "" >> "CLAUDE.md"
      cat >> "CLAUDE.md" << 'MARKER'

<!-- BEGIN_PROJECT_INDEX (auto-generated, do not edit manually) -->
<!-- [project-index]
-->
<!-- END_PROJECT_INDEX -->
MARKER
      ok "Added project index marker to CLAUDE.md"
      info "Run /sync-index to populate the index"
    fi
  fi
else
  if [ -f "$TEMPLATES_DIR/CLAUDE.md" ]; then
    # Get the directory name as a default project name
    # Escape sed special characters in replacement string (& and \)
    project_name=$(basename "$PROJECT_DIR" | sed 's/[&\\/]/\\&/g')

    sed "s/{{PROJECT_NAME}}/$project_name/g" "$TEMPLATES_DIR/CLAUDE.md" > "CLAUDE.md"
    ok "Created CLAUDE.md from template"
    info "Edit CLAUDE.md to add project-specific information"
  fi
fi

echo ""

# ─────────────────────────────────────────────────────────
# Phase 4: AGENTS.md symlink
# ─────────────────────────────────────────────────────────

if [ -L "AGENTS.md" ]; then
  ok "AGENTS.md symlink already exists"
elif [ -f "AGENTS.md" ]; then
  warn "AGENTS.md exists as a regular file (not a symlink)"
  if confirm "Replace with symlink to CLAUDE.md?"; then
    rm "AGENTS.md"
    ln -s CLAUDE.md AGENTS.md
    ok "Replaced AGENTS.md with symlink to CLAUDE.md"
  fi
else
  if [ -f "CLAUDE.md" ]; then
    ln -s CLAUDE.md AGENTS.md
    ok "Created AGENTS.md -> CLAUDE.md symlink"
  fi
fi

echo ""

# ─────────────────────────────────────────────────────────
# Phase 5: .mcp.json
# ─────────────────────────────────────────────────────────

if [ ! -f ".mcp.json" ]; then
  if confirm "Create starter .mcp.json for project MCP servers?"; then
    cat > ".mcp.json" << 'EOF'
{
  "mcpServers": {
  }
}
EOF
    ok "Created .mcp.json"
  fi
else
  ok "Already exists: .mcp.json"
fi

echo ""

# ─────────────────────────────────────────────────────────
# Summary
# ─────────────────────────────────────────────────────────

echo -e "${BOLD}Setup complete.${NC}"
echo ""
info "Project structure:"
echo "  CLAUDE.md            - Project knowledge (always loaded)"
if [ -L "AGENTS.md" ]; then
  echo "  AGENTS.md            - Symlink to CLAUDE.md"
fi
echo "  .claude/settings.json - Project settings and hooks"
echo "  .claude/skills/       - Project skills (/slash-commands)"
echo "  .claude/agents/       - Project subagents"
echo "  .claude/rules/        - Always-loaded project rules"
if [ -f ".mcp.json" ]; then
  echo "  .mcp.json             - Project MCP servers"
fi
echo ""
info "Next steps:"
echo "  1. Edit CLAUDE.md with project-specific information"
echo "  2. Review git diff to see all changes"
echo "  3. Commit: git add -A && git commit -m 'Add Claude Code project config'"
echo "  4. (Optional) Run /sync-index to populate the project index"
echo ""
