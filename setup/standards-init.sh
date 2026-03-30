#!/bin/bash
set -euo pipefail

# Layer 3: Cross-project standards infrastructure setup
# Creates a standards repo from the template and installs the MCP init
# server that syncs standards on every Claude Code session start.
#
# Run once per machine. Projects opt in via /sync-index afterward.

DEFAULT_STANDARDS_DIR="$HOME/.standards/repo"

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

prompt_value() {
  local prompt="$1"
  local default="$2"
  local value
  read -rp "$(echo -e "${BOLD}$prompt${NC} [${default}]: ")" value
  echo "${value:-$default}"
}

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TEMPLATES_DIR="$SCRIPT_DIR/../templates/standards"

echo ""
echo -e "${BOLD}Layer 3: Cross-Project Standards Setup${NC}"
echo "Creates a standards repo and installs the sync server."
echo ""

# ─────────────────────────────────────────────────────────
# Phase 1: Standards repo location
# ─────────────────────────────────────────────────────────

echo "The standards repo holds shared skills, rules, and agents that"
echo "sync to every developer's machine on session start."
echo ""

STANDARDS_DIR=$(prompt_value "Standards repo location" "$DEFAULT_STANDARDS_DIR")
STANDARDS_DIR="${STANDARDS_DIR/#\~/$HOME}"

echo ""

# ─────────────────────────────────────────────────────────
# Phase 2: Initialize or clone the standards repo
# ─────────────────────────────────────────────────────────

if [ -d "$STANDARDS_DIR/.git" ]; then
  ok "Standards repo already exists at $STANDARDS_DIR"
  info "Checking for new template content..."

  # Sync new template content without overwriting existing files
  updated=0
  while IFS= read -r -d '' file; do
    rel="${file#$TEMPLATES_DIR/}"
    target="$STANDARDS_DIR/$rel"

    if [ ! -f "$target" ]; then
      mkdir -p "$(dirname "$target")"
      cp "$file" "$target"
      # Preserve executable bit
      if [ -x "$file" ]; then
        chmod +x "$target"
      fi
      ok "Added: $rel"
      updated=$((updated + 1))
    elif ! diff -q "$file" "$target" > /dev/null 2>&1; then
      warn "Differs: $rel (not overwriting)"
    fi
  done < <(find "$TEMPLATES_DIR" -type f -not -name '.gitkeep' -print0)

  if [ "$updated" -eq 0 ]; then
    ok "No new template content"
  else
    info "$updated file(s) added. Review and commit in your standards repo."
  fi
elif [ -d "$STANDARDS_DIR" ] && [ "$(ls -A "$STANDARDS_DIR" 2>/dev/null)" ]; then
  warn "Directory exists but is not a git repo: $STANDARDS_DIR"
  if ! confirm "Continue with this directory?"; then
    echo "Aborted."
    exit 0
  fi
else
  echo "  Options:"
  echo "    n) Create a new standards repo from template"
  echo "    c) Clone an existing standards repo"
  echo ""

  while true; do
    read -rp "$(echo -e "${BOLD}  Create new or clone existing? [n/c]:${NC} ")" action
    case "$action" in
      [Nn])
        mkdir -p "$STANDARDS_DIR"

        # Copy template structure
        cp -R "$TEMPLATES_DIR/skills" "$STANDARDS_DIR/"
        cp -R "$TEMPLATES_DIR/rules" "$STANDARDS_DIR/"
        cp -R "$TEMPLATES_DIR/agents" "$STANDARDS_DIR/"
        cp -R "$TEMPLATES_DIR/sync-server" "$STANDARDS_DIR/"
        cp "$TEMPLATES_DIR/sync.sh" "$STANDARDS_DIR/"
        chmod +x "$STANDARDS_DIR/sync.sh"
        chmod +x "$STANDARDS_DIR/sync-server/run.sh"
        chmod +x "$STANDARDS_DIR/skills/sync-index/scripts/generate-index.sh"
        chmod +x "$STANDARDS_DIR/skills/project-init/scripts/project-init.sh"

        # Initialize git
        git -C "$STANDARDS_DIR" init
        git -C "$STANDARDS_DIR" add -A
        git -C "$STANDARDS_DIR" commit -m "Initial standards repo from agent-config-stack template"

        ok "Created standards repo at $STANDARDS_DIR"
        break
        ;;
      [Cc])
        echo ""
        REMOTE_URL=$(prompt_value "Git remote URL" "")
        if [ -z "$REMOTE_URL" ]; then
          err "No URL provided."
          exit 1
        fi
        mkdir -p "$(dirname "$STANDARDS_DIR")"
        git clone "$REMOTE_URL" "$STANDARDS_DIR"
        ok "Cloned standards repo to $STANDARDS_DIR"

        # Ensure scripts are executable
        chmod +x "$STANDARDS_DIR/sync.sh" 2>/dev/null || true
        chmod +x "$STANDARDS_DIR/sync-server/run.sh" 2>/dev/null || true
        chmod +x "$STANDARDS_DIR/skills/sync-index/scripts/generate-index.sh" 2>/dev/null || true
        chmod +x "$STANDARDS_DIR/skills/project-init/scripts/project-init.sh" 2>/dev/null || true

        break
        ;;
      *)
        echo "  Please enter 'n' or 'c'"
        ;;
    esac
  done
fi

echo ""

# ─────────────────────────────────────────────────────────
# Phase 3: Install MCP init server
# ─────────────────────────────────────────────────────────

info "Installing standards-sync MCP server..."

# Check if already configured
if command -v claude > /dev/null 2>&1; then
  # Use claude mcp add to register the server
  SYNC_SERVER="$STANDARDS_DIR/sync-server/run.sh"

  if [ ! -x "$SYNC_SERVER" ]; then
    chmod +x "$SYNC_SERVER"
  fi

  # Check if already registered
  if claude mcp get standards-sync > /dev/null 2>&1; then
    ok "standards-sync MCP server already registered"
    if confirm "Re-register with current path?" ; then
      claude mcp remove standards-sync 2>/dev/null || true
      claude mcp add --transport stdio --scope user standards-sync -- "$SYNC_SERVER"
      ok "Re-registered standards-sync MCP server"
    fi
  else
    claude mcp add --transport stdio --scope user standards-sync -- "$SYNC_SERVER"
    ok "Registered standards-sync MCP server (user scope)"
  fi
else
  warn "Claude Code CLI not found in PATH."
  echo ""
  echo "  Add this MCP server manually by running:"
  echo ""
  echo "    claude mcp add --transport stdio --scope user standards-sync -- $STANDARDS_DIR/sync-server/run.sh"
  echo ""
fi

echo ""

# ─────────────────────────────────────────────────────────
# Phase 4: Run initial sync
# ─────────────────────────────────────────────────────────

info "Running initial sync..."

export STANDARDS_DIR
"$STANDARDS_DIR/sync.sh"

ok "Initial sync complete"
echo ""

# ─────────────────────────────────────────────────────────
# Summary
# ─────────────────────────────────────────────────────────

echo -e "${BOLD}Setup complete.${NC}"
echo ""
info "Standards repo: $STANDARDS_DIR"
info "Sync server: $STANDARDS_DIR/sync-server/run.sh"
echo ""
info "Synced content:"

for dir in skills rules agents; do
  target="$HOME/.claude/$dir"
  if [ -d "$target" ]; then
    # Count std items
    case "$dir" in
      skills)
        count=$(find "$target" -maxdepth 1 -name 'std-*' -type d | wc -l | tr -d ' ')
        echo "  skills/std-*: $count item(s)"
        ;;
      rules)
        std_dir="$target/std"
        if [ -d "$std_dir" ]; then
          count=$(find "$std_dir" -maxdepth 1 -mindepth 1 | wc -l | tr -d ' ')
          echo "  rules/std/: $count item(s)"
        fi
        ;;
      agents)
        count=$(find "$target" -maxdepth 1 -name 'std-*' | wc -l | tr -d ' ')
        echo "  agents/std-*: $count item(s)"
        ;;
    esac
  fi
done

if [ -f "$HOME/.claude/rules/std-index.md" ]; then
  echo "  Standards index: ~/.claude/rules/std-index.md"
fi

echo ""
info "On every Claude Code session start, the sync server will:"
echo "  1. Pull latest from the standards repo (if on default branch)"
echo "  2. Sync skills, rules, and agents to ~/.claude/"
echo "  3. Regenerate the org standards index"
echo "  4. Regenerate the project index (if the project has opted in)"
echo ""
info "To opt a project in, run /sync-index from within that project."
echo ""
