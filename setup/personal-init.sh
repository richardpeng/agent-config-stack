#!/bin/bash
set -euo pipefail

# Layer 1: Personal configuration setup
# Creates a version-controlled dotfiles structure for Claude Code personal config
# and symlinks it into ~/.claude/
#
# Symlinks entire managed directories so all new content is automatically
# version-controlled without rerunning this script.
#
# Safe to run on existing setups: prompts before every destructive action.

CLAUDE_DIR="$HOME/.claude"
DEFAULT_DOTFILES="$HOME/dotfiles/claude"

# Files and directories to manage via symlinks
MANAGEABLE_FILES=(CLAUDE.md settings.json)
MANAGEABLE_DIRS=(rules skills agents)

# Org-standards patterns to .gitignore in the dotfiles repo
# (managed by Layer 3 sync, version-controlled in the standards repo)
ORG_GITIGNORE_PATTERNS=(
  "skills/std-*"
  "rules/std/"
  "rules/std-index.md"
  "agents/std-*"
)

# Colors for output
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

  case "$yn" in
    [Yy]*) return 0 ;;
    *) return 1 ;;
  esac
}

prompt_value() {
  local prompt="$1"
  local default="$2"
  local value

  read -rp "$(echo -e "${BOLD}$prompt${NC} [${default}]: ")" value
  echo "${value:-$default}"
}

is_symlink() { [ -L "$1" ]; }
is_real()    { [ -e "$1" ] && ! [ -L "$1" ]; }

preview_file() {
  local file="$1"
  echo -e "${CYAN}--- preview: $file ---${NC}"
  head -10 "$file" 2>/dev/null || echo "(unable to read)"
  local lines
  lines=$(wc -l < "$file" 2>/dev/null || echo "0")
  if [ "$lines" -gt 10 ]; then
    echo "... ($lines lines total)"
  fi
  echo -e "${CYAN}--- end preview ---${NC}"
}

# Count non-hidden items in a directory, optionally excluding a pattern
count_items() {
  local dir="$1"
  local exclude="${2:-}"
  local count=0
  for item in "$dir"/*; do
    [ -e "$item" ] || continue
    if [ -n "$exclude" ]; then
      basename=$(basename "$item")
      [[ "$basename" == $exclude ]] && continue
    fi
    count=$((count + 1))
  done
  echo "$count"
}

# ─────────────────────────────────────────────────────────
# Phase 1: Determine dotfiles location
# ─────────────────────────────────────────────────────────

echo ""
echo -e "${BOLD}Layer 1: Personal Configuration Setup${NC}"
echo "Sets up a version-controlled dotfiles structure for Claude Code."
echo ""

DOTFILES_DIR=$(prompt_value "Dotfiles location" "$DEFAULT_DOTFILES")
DOTFILES_DIR="${DOTFILES_DIR/#\~/$HOME}"

echo ""
info "Dotfiles location: $DOTFILES_DIR"
info "Claude config dir: $CLAUDE_DIR"
echo ""

# ─────────────────────────────────────────────────────────
# Phase 2: Check for existing dotfiles repo
# ─────────────────────────────────────────────────────────

if [ -d "$DOTFILES_DIR" ]; then
  warn "Dotfiles directory already exists at $DOTFILES_DIR"
  if [ -d "$DOTFILES_DIR/.git" ]; then
    info "It's a git repo. Existing content will be preserved."
  fi
  if ! confirm "Continue with this directory?"; then
    echo "Aborted."
    exit 0
  fi
  echo ""
fi

# ─────────────────────────────────────────────────────────
# Phase 3: Create dotfiles directory structure
# ─────────────────────────────────────────────────────────

info "Creating dotfiles directory structure..."

for dir in "${MANAGEABLE_DIRS[@]}"; do
  if [ ! -d "$DOTFILES_DIR/$dir" ]; then
    mkdir -p "$DOTFILES_DIR/$dir"
    ok "Created $DOTFILES_DIR/$dir/"
  else
    ok "Already exists: $DOTFILES_DIR/$dir/"
  fi
done

echo ""

# ─────────────────────────────────────────────────────────
# Phase 4: Migrate existing files (CLAUDE.md, settings.json)
# ─────────────────────────────────────────────────────────

info "Checking for existing files to migrate..."
echo ""

for file in "${MANAGEABLE_FILES[@]}"; do
  filepath="$CLAUDE_DIR/$file"

  if is_symlink "$filepath"; then
    target=$(readlink "$filepath")
    expected="$DOTFILES_DIR/$file"
    if [ "$target" = "$expected" ]; then
      ok "$file is already a symlink -> $target"
    else
      warn "$file symlink points to $target (expected $expected)"
      if confirm "  Update symlink to point to $expected?"; then
        ln -sf "$expected" "$filepath"
        ok "  Updated symlink: $filepath -> $expected"
      fi
    fi
    continue
  fi

  if is_real "$filepath"; then
    warn "Found existing $file"
    preview_file "$filepath"
    echo ""

    if [ "$file" = "settings.json" ]; then
      warn "Review settings.json for sensitive values (API keys, tokens)"
      warn "before committing to version control."
      echo ""
    fi

    echo "  Options:"
    echo "    m) Move to dotfiles repo and create symlink"
    echo "    s) Skip (leave as-is, no symlink)"
    echo ""

    while true; do
      read -rp "$(echo -e "${BOLD}  Action for $file [m/s]:${NC} ")" action
      case "$action" in
        [Mm])
          if [ -f "$DOTFILES_DIR/$file" ]; then
            warn "$DOTFILES_DIR/$file already exists"
            if ! confirm "  Overwrite with $filepath?"; then
              info "  Skipping $file"
              break
            fi
          fi
          cp "$filepath" "$DOTFILES_DIR/$file"
          ok "  Copied to $DOTFILES_DIR/$file"
          rm "$filepath"
          ln -s "$DOTFILES_DIR/$file" "$filepath"
          ok "  Symlinked: $filepath -> $DOTFILES_DIR/$file"
          break
          ;;
        [Ss])
          info "  Skipping $file"
          break
          ;;
        *)
          echo "  Please enter 'm' or 's'"
          ;;
      esac
    done
    echo ""
  fi
done

# ─────────────────────────────────────────────────────────
# Phase 5: Migrate existing directories (rules, skills, agents)
#
# Strategy: move the entire directory to dotfiles, then
# symlink the directory itself. All future content added
# to ~/.claude/skills/ (etc.) goes into the dotfiles repo
# automatically.
# ─────────────────────────────────────────────────────────

for dir in "${MANAGEABLE_DIRS[@]}"; do
  claude_path="$CLAUDE_DIR/$dir"
  dotfiles_path="$DOTFILES_DIR/$dir"

  # Already a symlink at the directory level
  if is_symlink "$claude_path"; then
    target=$(readlink "$claude_path")
    if [ "$target" = "$dotfiles_path" ]; then
      ok "$dir/ is already a symlink -> $target"
    else
      warn "$dir/ symlink points to $target (expected $dotfiles_path)"
      if confirm "  Update symlink to point to $dotfiles_path?"; then
        ln -sfn "$dotfiles_path" "$claude_path"
        ok "  Updated symlink: $claude_path -> $dotfiles_path"
      fi
    fi
    continue
  fi

  # Directory exists with content
  if [ -d "$claude_path" ]; then
    item_count=$(count_items "$claude_path")

    if [ "$item_count" -gt 0 ]; then
      warn "Found $dir/ with $item_count item(s):"
      for item in "$claude_path"/*; do
        [ -e "$item" ] || continue
        basename=$(basename "$item")
        if [ -d "$item" ]; then
          echo "    [dir]  $basename/"
        else
          echo "    [file] $basename"
        fi
      done
      echo ""

      echo "  The entire $dir/ directory will be moved to the dotfiles repo"
      echo "  and replaced with a symlink. All items move together."
      echo ""

      if confirm "  Move $dir/ to dotfiles repo?" "y"; then
        # Move each item from claude dir to dotfiles dir
        for item in "$claude_path"/*; do
          [ -e "$item" ] || continue
          basename=$(basename "$item")
          dest="$dotfiles_path/$basename"

          if [ -e "$dest" ]; then
            warn "  $dest already exists, skipping $basename"
            continue
          fi

          mv "$item" "$dest"
          ok "  Moved $basename"
        done

        # Remove the now-empty directory and replace with symlink
        rmdir "$claude_path" 2>/dev/null || {
          warn "  $claude_path not empty after migration (hidden files?)"
          warn "  Skipping symlink creation. Review manually."
          continue
        }
        ln -s "$dotfiles_path" "$claude_path"
        ok "  Symlinked: $claude_path -> $dotfiles_path"
      else
        info "  Skipping $dir/"
      fi
    else
      # Empty directory, safe to replace with symlink
      rmdir "$claude_path" 2>/dev/null || true
      ln -s "$dotfiles_path" "$claude_path"
      ok "$dir/ (empty) -> symlinked to $dotfiles_path"
    fi
  else
    # Directory doesn't exist at all, create the symlink
    ln -s "$dotfiles_path" "$claude_path"
    ok "$dir/ -> symlinked to $dotfiles_path"
  fi
  echo ""
done

# ─────────────────────────────────────────────────────────
# Phase 6: Create template files for missing content
# ─────────────────────────────────────────────────────────

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TEMPLATES_DIR="$SCRIPT_DIR/../templates/personal"

for file in "${MANAGEABLE_FILES[@]}"; do
  # Only create templates if the file doesn't exist in dotfiles yet
  # and there's no active symlink
  if [ ! -f "$DOTFILES_DIR/$file" ] && [ ! -L "$CLAUDE_DIR/$file" ]; then
    if [ -f "$TEMPLATES_DIR/$file" ]; then
      if confirm "Create starter $file from template?"; then
        cp "$TEMPLATES_DIR/$file" "$DOTFILES_DIR/$file"
        # Ensure symlink exists
        if [ ! -L "$CLAUDE_DIR/$file" ]; then
          ln -sf "$DOTFILES_DIR/$file" "$CLAUDE_DIR/$file"
        fi
        ok "Created $file from template and symlinked"
      fi
    fi
  fi
done

echo ""

# ─────────────────────────────────────────────────────────
# Phase 7: Git initialization and .gitignore
# ─────────────────────────────────────────────────────────

if [ ! -d "$DOTFILES_DIR/.git" ]; then
  if confirm "Initialize git repo at $DOTFILES_DIR?" "y"; then
    git -C "$DOTFILES_DIR" init
    ok "Initialized git repo"
  fi
fi

# Ensure .gitignore has org patterns
GITIGNORE="$DOTFILES_DIR/.gitignore"
if [ ! -f "$GITIGNORE" ]; then
  touch "$GITIGNORE"
fi

gitignore_updated=false
for pattern in "${ORG_GITIGNORE_PATTERNS[@]}"; do
  if ! grep -qF "$pattern" "$GITIGNORE" 2>/dev/null; then
    echo "$pattern" >> "$GITIGNORE"
    gitignore_updated=true
  fi
done

# Also exclude common non-versionable content
for pattern in "*.bak" "*.tmp"; do
  if ! grep -qF "$pattern" "$GITIGNORE" 2>/dev/null; then
    echo "$pattern" >> "$GITIGNORE"
    gitignore_updated=true
  fi
done

if [ "$gitignore_updated" = true ]; then
  ok "Updated .gitignore (org content excluded)"
fi

echo ""

# ─────────────────────────────────────────────────────────
# Summary
# ─────────────────────────────────────────────────────────

echo -e "${BOLD}Setup complete.${NC}"
echo ""
info "Dotfiles repo: $DOTFILES_DIR"
echo ""
info "Symlinked structure:"

for file in "${MANAGEABLE_FILES[@]}"; do
  if is_symlink "$CLAUDE_DIR/$file"; then
    echo "  ~/.claude/$file -> $(readlink "$CLAUDE_DIR/$file")"
  else
    echo "  ~/.claude/$file (not symlinked)"
  fi
done

for dir in "${MANAGEABLE_DIRS[@]}"; do
  if is_symlink "$CLAUDE_DIR/$dir"; then
    echo "  ~/.claude/$dir/ -> $(readlink "$CLAUDE_DIR/$dir")"
  else
    echo "  ~/.claude/$dir/ (not symlinked)"
  fi
done

echo ""
info "Any files you add to ~/.claude/skills/, ~/.claude/agents/, or"
info "~/.claude/rules/ will automatically be in the dotfiles repo."
echo ""
info "Layer 3 org content is .gitignored in the dotfiles repo"
info "and managed separately by the standards sync script."
echo ""
info "Next steps:"
echo "  1. Review the files in $DOTFILES_DIR"
echo "  2. Commit and push: cd $DOTFILES_DIR && git add -A && git commit -m 'Initial Layer 1 setup'"
echo "  3. (Optional) Run project-init.sh in a project to set up project-level config"
echo ""
