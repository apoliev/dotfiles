#!/bin/bash

set -e

DIR="$(dirname "$(readlink -f "$0")")"

# shellcheck disable=SC1091
source "$DIR/../shell/prompt_utils.sh"

# Fail early with an install hint instead of dying halfway through
require_cmds curl:curl git:git zsh:zsh || exit 1

CUSTOM_DIR="$HOME/.oh-my-zsh/custom"

# Oh My Zsh (downloaded to a file, executed explicitly with bash)
oh_my_zsh_dir="$HOME/.oh-my-zsh"
if [ -d "$oh_my_zsh_dir" ]; then
  show_warn "Oh My Zsh already installed\n"
else
  tmp_installer="$HOME/.local/lib/oh-my-zsh-install.sh"
  mkdir -p "$HOME/.local/lib"

  prompt_txt 'Downloading Oh My Zsh installer...'
  curl -fsSL -o "$tmp_installer" \
    https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh ||
    { show_error 'Failed to download Oh My Zsh installer'; exit 1; }

  prompt_txt 'Installing Oh My Zsh...'
  RUNZSH=no CHSH=no bash "$tmp_installer" ||
    { show_error 'Failed to install Oh My Zsh'; exit 1; }

  # oh-my-zsh overwrites ~/.zshrc (even a stowed symlink) with its template —
  # put the repo config back in place. The link must be RELATIVE, exactly as
  # stow creates it: stow treats absolute symlinks as foreign and fails on
  # the next run with "existing target is not owned by stow".
  rm -f "$HOME/.zshrc"
  zsh_repo_rel="$(realpath --relative-to="$HOME" "$DIR/..")"
  ln -sfn "$zsh_repo_rel/.zshrc" "$HOME/.zshrc" ||
    { show_error 'Failed to restore stowed ~/.zshrc'; exit 1; }
fi

# vendor plugin: fzf-tab (shallow clone, updated in place when possible)
fzf_tab_dir="$CUSTOM_DIR/plugins/fzf-tab"
prompt_txt 'Loading fzf-tab...'
if [ -d "$fzf_tab_dir/.git" ]; then
  git -C "$fzf_tab_dir" pull --ff-only ||
    { show_error 'Failed to update fzf-tab'; exit 1; }
elif [ -d "$fzf_tab_dir" ]; then
  show_warn "fzf-tab exists but is not a git checkout — leaving as-is\n"
else
  git clone --depth=1 https://github.com/Aloxaf/fzf-tab "$fzf_tab_dir" ||
    { show_error 'Failed to clone fzf-tab'; exit 1; }
fi
show_success "Success\n"

# custom plugin: copy
prompt_txt 'Linking copy plugin...'
mkdir -p "$CUSTOM_DIR/plugins"
rm -rf "$CUSTOM_DIR/plugins/copy"
ln -s "$DIR/custom/plugins/copy" "$CUSTOM_DIR/plugins/copy" ||
  { show_error 'Failed to link copy plugin'; exit 1; }
show_success "Success\n"

# custom plugin: herdr (aliases, session picker, prompt helper)
prompt_txt 'Linking herdr plugin...'
mkdir -p "$CUSTOM_DIR/plugins"
rm -rf "$CUSTOM_DIR/plugins/herdr"
ln -s "$DIR/custom/plugins/herdr" "$CUSTOM_DIR/plugins/herdr" ||
  { show_error 'Failed to link herdr plugin'; exit 1; }
show_success "Success\n"

# theme
prompt_txt 'Linking theme...'
rm -rf "$CUSTOM_DIR/themes/bira-shell.zsh-theme"
ln -s "$DIR/themes/bira-shell.zsh-theme" "$CUSTOM_DIR/themes/bira-shell.zsh-theme" ||
  { show_error 'Failed to link theme'; exit 1; }
show_success "Success\n"
