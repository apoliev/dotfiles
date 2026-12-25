#!/bin/bash

set -e

DIR="$(dirname "$(readlink -f "$0")")"
TERMUX_ROOT="$DIR/../termux"
# Canonical path — stow gets a clean -d without a literal "/.." in it
REPO_ROOT="$(cd "$DIR/.." && pwd)"

source "$REPO_ROOT/shell/prompt_utils.sh"

ALL_STEPS=(update packages chsh stow shell zsh vim tmux)

# ---- Steps ---------------------------------------------------------------

update_system() {
  prompt_txt 'Update all...'
  pkg upgrade ||
    { show_error 'pkg upgrade failed'; return 1; }
  show_success "Success\n"
}

install_system_packages() {
  prompt_txt 'Install programs...'
  # Unquoted on purpose: the package list is intentionally word-split.
  # shellcheck disable=SC2046
  pkg install $(cat "$TERMUX_ROOT/libs.list") ||
    { show_error 'Failed to install packages'; return 1; }
  show_success "Success\n"
}

set_default_shell() {
  command -v chsh >/dev/null 2>&1 || { show_error 'chsh not available'; return 1; }
  if [ "$(basename "${SHELL:-}")" = "zsh" ]; then
    show_warn "Default shell is already zsh\n"
  else
    prompt_txt 'Setting zsh as default shell...'
    chsh -s zsh || { show_error 'Failed to set default shell'; return 1; }
    show_success "Success — restart the Termux session to apply\n"
  fi
}

stow_home() {
  require_cmds stow:stow || return 1

  prompt_txt 'Stowing dotfiles...'

  backup_once "$HOME/.zshrc"
  backup_once "$HOME/.tmux.conf"
  backup_once "$HOME/.vimrc"
  backup_once "$HOME/.config/opencode/cli.json"
  backup_once "$HOME/.config/herdr/config.toml"

  # ~/.config must exist before stow runs — otherwise stow symlinks the whole
  # directory into the repo and programs write their configs into it
  mkdir -p "$HOME/.config"

  stow -d "$REPO_ROOT" -t "$HOME" . ||
    { show_error 'stow failed — resolve the conflicts listed above'; return 1; }

  show_success "Success\n"
}

# ---- Dispatcher ----------------------------------------------------------

usage() {
  cat <<'EOF'
Usage: bash scripts/termux.sh [STEP...|--except STEP...]

Run the whole Termux setup when called without arguments, or only the
selected steps.

Steps:
  update    pkg upgrade
  packages  install packages from termux/libs.list
  chsh      set zsh as the default shell
  stow      stow dotfiles into $HOME
  shell     link prompt_utils into ~/.local/lib
  zsh       oh-my-zsh + plugins + theme
  vim       vim-plug + theme + plugins
  tmux      TPM + plugins
  all       everything, in the default order
  help      show this help

Options:
  --except STEP...   run every step except the named ones; steps are
                     space- or comma-separated, the flag may repeat.
                     Not combinable with an explicit step list.

Examples:
  bash scripts/termux.sh                 # everything
  bash scripts/termux.sh stow zsh        # only these steps
  bash scripts/termux.sh --except vim    # everything except vim
EOF
}

run_step() {
  case "$1" in
    update)   update_system ;;
    packages) install_system_packages ;;
    chsh)     set_default_shell ;;
    stow)     stow_home ;;
    shell)    bash "$REPO_ROOT/shell/install.sh" ;;
    zsh)      bash "$REPO_ROOT/zsh/install.sh" ;;
    vim)      bash "$REPO_ROOT/vim/install.sh" ;;
    tmux)     bash "$REPO_ROOT/tmux/install.sh" ;;
  esac
}

# ---- Main ----------------------------------------------------------------

# Positional steps ("only these") and --except ("everything but these") are
# two modes; --except consumes all following arguments, comma lists work and
# the flag may repeat. Same parser as scripts/ubuntu.sh.
steps=()
excluded=()
saw_all=0
mode=steps

add_excluded() {
  local arg="$1" part ok=1
  IFS=',' read -ra parts <<<"$arg"
  for part in "${parts[@]}"; do
    [ -n "$part" ] || continue
    case " ${ALL_STEPS[*]} " in
      *" $part "*) excluded+=("$part") ;;
      *) ok=0; break ;;
    esac
  done
  [ "$ok" = 1 ] || { show_error "Unknown step: $arg"; usage; exit 1; }
}

if [ $# -eq 0 ]; then
  steps=("${ALL_STEPS[@]}")
else
  for arg in "$@"; do
    if [ "$mode" = except ]; then
      # a repeated --except just keeps collecting
      [ "$arg" = --except ] || add_excluded "$arg"
      continue
    fi
    case "$arg" in
      help|-h|--help) usage; exit 0 ;;
      --except) mode=except ;;
      all) saw_all=1; steps=("${ALL_STEPS[@]}") ;;
      update|packages|chsh|stow|shell|zsh|vim|tmux) steps+=("$arg") ;;
      *) show_error "Unknown step: $arg"; usage; exit 1 ;;
    esac
  done
fi

if [ "${#excluded[@]}" -gt 0 ]; then
  # "all --except x" is fine (all means everything); a concrete step list
  # combined with --except is a mistake — refuse instead of guessing
  if [ "$saw_all" = 0 ] && [ "${#steps[@]}" -gt 0 ]; then
    show_error 'Use either an explicit step list or --except, not both'
    usage
    exit 1
  fi
  steps=()
  for step in "${ALL_STEPS[@]}"; do
    case " ${excluded[*]} " in
      *" $step "*) ;;
      *) steps+=("$step") ;;
    esac
  done
elif [ "$mode" = except ]; then
  show_error '--except needs at least one step'
  usage
  exit 1
fi

failed=()

for step in "${steps[@]}"; do
  if run_step "$step"; then
    :
  else
    failed+=("$step")
  fi
done

echo
if [ "${#failed[@]}" -gt 0 ]; then
  show_error "Failed steps: ${failed[*]}"
fi
[ "${#failed[@]}" -eq 0 ]
