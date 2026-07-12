#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
HOME_DIR="${HOME:-/Users/$(id -un)}"

BREWS=(herdr)
CASKS=(claude-code wezterm)

function print_help() {
  cat <<'EOF'
Usage: ./uninstall.sh [--remove-nix] [--yes]

Removes the config and Homebrew packages installed by this repo.
It also attempts to revert the nix-darwin generation to the prior state before bootstrap.sh.

Options:
  --remove-nix   Also remove /nix and Nix-related profile files. This is destructive.
  --yes          Skip confirmation prompts.
  -h, --help     Show this help message.
EOF
}

function info() {
  printf '\033[1;34m%s\033[0m\n' "$*"
}

function warn() {
  printf '\033[1;33m%s\033[0m\n' "$*"
}

function die() {
  printf '\033[1;31m%s\033[0m\n' "$*" >&2
  exit 1
}

REMOVE_NIX=false
ASSUME_YES=false
for arg in "$@"; do
  case "$arg" in
    --remove-nix) REMOVE_NIX=true ;; 
    --yes) ASSUME_YES=true ;; 
    -h|--help) print_help; exit 0 ;; 
    *) die "Unknown argument: $arg" ;; 
  esac
done

if [[ "$ASSUME_YES" != true ]]; then
  echo "This will remove the dotfiles config installed by this repo and uninstall its Homebrew packages."
  echo "It will attempt to revert the previous nix-darwin generation if one exists."
  echo "It will NOT remove your unrelated files unless you also pass --remove-nix."
  read -r -p "Continue? [y/N] " reply
  case "${reply:-}" in
    [yY]|[yY][eE][sS]) ;;
    *) echo "Aborted."; exit 0 ;;
  esac
fi

SUDO=""
if [[ "$(id -u)" -ne 0 ]]; then
  if command -v sudo >/dev/null 2>&1; then
    SUDO=sudo
  fi
fi

if command -v darwin-rebuild >/dev/null 2>&1; then
  if [[ "$ASSUME_YES" == true ]]; then
    info "Attempting darwin-rebuild rollback..."
    $SUDO darwin-rebuild switch --rollback || warn "Rollback failed or no previous generation exists."
  else
    read -r -p "Attempt darwin-rebuild rollback? [y/N] " reply
    if [[ "$reply" =~ ^[yY] ]]; then
      info "Running darwin-rebuild switch --rollback"
      $SUDO darwin-rebuild switch --rollback || warn "Rollback failed or no previous generation exists."
    else
      warn "Skipping darwin-rebuild rollback."
    fi
  fi
else
  warn "darwin-rebuild not found; skipping rollback."
fi

REPO_SYMLINK="$HOME_DIR/.dotfiles"
if [[ -L "$REPO_SYMLINK" ]]; then
  if [[ "$(readlink "$REPO_SYMLINK")" == "$DIR" ]]; then
    info "Removing repo symlink $REPO_SYMLINK"
    rm "$REPO_SYMLINK"
  else
    warn "$REPO_SYMLINK is a symlink but does not point to this repo; skipping."
  fi
else
  warn "$REPO_SYMLINK does not exist or is not a symlink; skipping."
fi

for relative in ".config/nvim" ".config/wezterm" ".config/herdr"; do
  full="$HOME_DIR/$relative"
  if [[ -L "$full" ]]; then
    target="$(readlink "$full")"
    expected="$DIR/home/$relative"
    if [[ "$target" == "$expected" ]]; then
      info "Removing symlink $full"
      rm "$full"
    else
      warn "$full is a symlink to $target, not $expected; skipping."
    fi
  else
    warn "$full is not a symlink; skipping."
  fi
done

for relative in ".claude/settings.json" ".claude/CLAUDE.md" ".codex/AGENTS.md" ".config/opencode/AGENTS.md"; do
  full="$HOME_DIR/$relative"
  if [[ -L "$full" ]]; then
    target="$(readlink "$full")"
    expected="$DIR/home/$relative"
    if [[ "$target" == "$expected" ]]; then
      info "Removing symlink $full"
      rm "$full"
    else
      warn "$full is a symlink to $target, not $expected; skipping."
    fi
  else
    warn "$full is not a symlink; skipping."
  fi
done

if command -v brew >/dev/null 2>&1; then
  info "Uninstalling Homebrew casks: ${CASKS[*]}"
  brew uninstall --cask "${CASKS[@]}" || warn "Some casks could not be uninstalled or were not present."
  info "Uninstalling Homebrew packages: ${BREWS[*]}"
  brew uninstall "${BREWS[@]}" || warn "Some formulas could not be uninstalled or were not present."
  info "Running brew cleanup"
  brew cleanup || warn "brew cleanup failed."
else
  warn "Homebrew not found; skipping package uninstall."
fi

if [[ "$REMOVE_NIX" == true ]]; then
  info "Removing Nix directories and profile files. This is destructive."
  if [[ -d /nix ]]; then
    $SUDO rm -rf /nix || warn "Failed to remove /nix."
  else
    warn "/nix does not exist; skipping."
  fi
  rm -rf "$HOME_DIR/.nix-profile" "$HOME_DIR/.nix-defexpr" "$HOME_DIR/.nix-channels" || warn "Failed to remove one or more Nix user profile files."
  if [[ -d /etc/nix ]]; then
    $SUDO rm -rf /etc/nix || warn "Failed to remove /etc/nix."
  fi
fi

echo
info "Uninstall script finished."
if [[ "$REMOVE_NIX" != true ]]; then
  echo "If you want to remove Nix entirely, rerun with --remove-nix."
fi
