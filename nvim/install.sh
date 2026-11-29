#!/bin/bash

set -e

DIR="$(dirname "$(readlink -f "$0")")"

# shellcheck disable=SC1091
source "$DIR/../shell/prompt_utils.sh"

# Fail early with an install hint instead of dying halfway through.
# The package is "neovim" (apt/pkg name); the binary it provides is nvim.
require_cmds git:git nvim:neovim || exit 1

# The stowed config must be present, or nvim starts empty: lazy.nvim never
# bootstraps and "+Lazy! sync" dies with a cryptic E492. Link it via stow first.
nvim_config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/nvim"
if [ ! -f "$nvim_config_dir/init.lua" ]; then
  show_error "Neovim config not found at $nvim_config_dir/init.lua — run the 'stow' step first to link it from the repo"
  exit 1
fi

# The full config (and thus the Lazy command) only loads on nvim >= 0.11;
# older builds get init.lua's minimal fallback, so "+Lazy! sync" would fail
# with E492. Bail out with a hint instead of a misleading error.
ver="$(nvim --version | awk 'NR == 1 { sub(/^v/, "", $2); print $2 }')"
major="${ver%%.*}"
minor="$(printf '%s' "$ver" | cut -d. -f2)"
if [ "$major" -lt 1 ] && [ "$minor" -lt 11 ]; then
  show_error "nvim $ver is too old (need >= 0.11) — install a newer neovim (mise installs 'latest')"
  exit 1
fi

# Not fatal: only the gopls mason package needs the go toolchain to build.
# The mise step installs go; without it the other servers still install.
command -v go >/dev/null 2>&1 ||
  show_warn "go not found — the gopls (Go LSP) install will be skipped\n"

# Run a nvim Ex command headlessly and report success/failure. nvim exits 0
# even when a "+cmd" errors (e.g. E492 when Lazy isn't defined), so the output
# is also scanned for "E<number>:" error lines to catch that case and print
# the real cause instead of a false "Success".
run_nvim_cmd() {
  local label="$1" cmd="$2" out
  prompt_txt "$label"
  if out="$(nvim --headless "+$cmd" +qa 2>&1)" \
     && ! printf '%s' "$out" | grep -Eq '^E[0-9]+:'; then
    show_success "Success\n"
    return 0
  fi
  show_error 'Error'
  [ -n "$out" ] && printf '%s\n' "$out" >&2
  return 1
}

# Install/update plugins headlessly via lazy.nvim. The first run clones
# lazy.nvim and every plugin (treesitter parsers are compiled too — the
# config installs them synchronously); repeated runs are no-ops.
run_nvim_cmd 'Install/update Neovim plugins...' 'Lazy! sync' || exit 1

# LSP servers via mason (see lua/plugins/lsp.lua for the full list:
# ruby-lsp, gopls, pyright, typescript-language-server, vue_ls, jsonls,
# bashls, lemminx, dockerls, docker-compose). MasonInstallAll waits for the
# installs to finish; if the network fails here it is not fatal — the config
# re-runs it on the next nvim launch.
run_nvim_cmd 'Install LSP servers (mason)...' 'MasonInstallAll' || exit 1
