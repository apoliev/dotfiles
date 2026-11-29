# AGENTS.md

Dotfiles deployed as one GNU Stow package into `$HOME`. Tests: `bash tests/run_tests.sh`;
CI: `.github/workflows/ci.yml` (no build step).

## Layout & Stow

- Repo root **is** the stow package: `stow -d ~/.dotfiles -t "$HOME" .` symlinks
  top-level dotfiles (`.zshrc`, `.vimrc`, `.tmux.conf`, `.irbrc`, `.config/`) into `$HOME`.
- `stow_home()` pre-creates `~/.config` (`mkdir -p`) so stow folds into it and
  links only entries from `.config/` (mise, opencode) — if `~/.config` didn't
  exist, stow would symlink the whole directory into the repo and programs
  would write their configs into it.
- `.stow-local-ignore` excludes non-dotfiles from stowing. **Any new top-level
  file/dir that is not a dotfile must be added there**, or stow symlinks it into `$HOME`.
  It also ignores `.agents` and opencode's machine-local artifacts (`node_modules`,
  `package*.json`, `service.json`): opencode keeps its own copies in the real
  `~/.config/opencode`, and `service.json` holds a secret. Git-cleanliness for
  those paths lives in the root `.gitignore`.
- `~/.config/opencode/` is stowed: `cli.json` (TUI settings) only —
  server config (`opencode.jsonc`) and agent definitions live machine-local,
  outside this repo. `service.json` stays machine-local too.
- `~/.config/nvim/` is stowed: the whole Neovim config (`init.lua` + `lua/`).
  lazy.nvim writes `lazy-lock.json` into it at runtime — gitignored. Plugin
  state lives in `~/.local/share/nvim` / `~/.local/state/nvim` (machine-local).
- Per-area dirs (`zsh/`, `vim/`, `nvim/`, `tmux/`, `shell/`) are NOT stowed — their `install.sh`
  scripts symlink pieces into `~/.oh-my-zsh/custom`, `~/.local/lib`, `~/.vim`, `~/.tmux/plugins`.
- `fonts/` is NOT stowed: `install.sh` installs the Nerd Font into the CLIENT
  terminal environment (WSL → Windows side + Windows Terminal settings; desktop
  Linux → `~/.local/share/fonts`; headless → no-op).
- `gnome/*.dconf` files are stored here only; no script applies them.

## Install flow

`scripts/ubuntu.sh` (apt/snap) and `scripts/termux.sh` (pkg) duplicate the same step
order: update system → install packages from `libs.list` / `termux/libs.list` →
set default shell (`chsh -s zsh`) → stow →
[ubuntu only: install mise + `mise install` + `mise up`] → run `shell/zsh/vim/nvim/tmux` install scripts.

- Both installers are step dispatchers: no arguments = everything in the
  default order, otherwise only the listed steps (`bash scripts/ubuntu.sh stow zsh`,
  `help` lists them; `all` forces the full run). Failed steps are collected and
  reported at the end; sudo-only steps (`update`, `packages`, `chsh`) are skipped
  with a warning when the account has no admin rights (an explicitly requested
  sudo step counts as failed).
- Area `install.sh` scripts are independent: each one checks its dependencies
  up front via `require_cmds` (shell/prompt_utils.sh) and fails with an
  `apt`/`pkg` install hint instead of dying halfway through.
- **Mirror every installer change in both scripts.** Termux never gets mise
  (`.zshrc` guards the mise plugin with `$TERMUX_VERSION`); nvim comes from
  `pkg install neovim` there (`termux/libs.list`), from mise on Ubuntu.
- Package lists are per-platform with different names (e.g. `gnupg2` vs `gnupg`).
  Ubuntu system packages go in root `libs.list`, Termux in `termux/libs.list`.
- CLI tools (bat, fd, fzf, jq, ripgrep, node, python, ruby, neovim, go,
  tree-sitter, opencode, …) come from `.config/mise/config.toml`, **not** libs.list.
- Area `install.sh` scripts must stay idempotent: skip existing installs,
  `git pull --ff-only` vendor checkouts, `rm -rf` + `ln -s` for our own links.

## Where plugins live

- vim: vim-plug; plugin list in `.vimrc` (`Plug` lines); `vim/install.sh` installs
  vim-plug and runs `:PlugInstall`.
- tmux: TPM; plugin list in `.tmux.conf` (`@plugin` lines); `tmux/install.sh` clones
  tpm and runs install/update.
- zsh: oh-my-zsh; custom `copy` plugin + `bira-shell` theme (`zsh/custom`,
  `zsh/themes`) are symlinked into the oh-my-zsh custom dir by `zsh/install.sh`.
  New oh-my-zsh plugins must also be added to `plugins=(...)` in `.zshrc`.
  A fresh omz install overwrites `~/.zshrc` with its template — `zsh/install.sh`
  re-links the stowed one right after.
- nvim: lazy.nvim self-bootstraps into `~/.local/share/nvim` on first launch;
  `nvim/install.sh` only runs headless `+Lazy! sync` + `+MasonInstallAll`
  (idempotent). The config lives in `.config/nvim/` (stowed). LSP servers
  (the list lives in `lua/plugins/lsp.lua`: ruby-lsp, gopls, pyright,
  typescript-language-server, vue_ls, jsonls, bashls, lemminx, dockerls,
  docker-compose) install via mason; treesitter parsers compile on first run
  and need nvim >= 0.12 + the `tree-sitter` CLI (both from mise) — older
  nvim gets a minimal fallback. bashls needs `shellcheck` (libs.list /
  termux libs.list) for lint diagnostics.
  UI icons (lualine, neo-tree, diffview, which-key, trouble) need a Nerd
  Font in the CLIENT terminal (DejaVu Sans Mono NF; servers don't need it) —
  `fonts/install.sh` sets it up (WSL: installs the font on the Windows side
  and points Windows Terminal defaults at the family; desktop Linux:
  `~/.local/share/fonts` + fc-cache; headless: no-op).

## Script conventions

- `set -e`; resolve own dir with `DIR="$(dirname "$(readlink -f "$0")")"`;
  all output via `shell/prompt_utils.sh` helpers (`prompt_txt` / `show_success` /
  `show_warn` / `show_error`).
- Remote installers are downloaded to a file and run with explicit `bash` (never
  piped to a shell); the mise installer is SHA-256 verified against the GitHub
  release digest.
- Symlinks that stow owns (`.zshrc`, `.vimrc`, …) must be created RELATIVE,
  exactly the way stow does (`realpath --relative-to="$HOME"`): stow treats
  absolute symlinks as foreign and fails on the next run with
  "existing target is not owned by stow". The oh-my-zsh installer overwrites
  `~/.zshrc` — `zsh/install.sh` re-links it relatively right after.
- `backup_once` relocates foreign symlinks (absolute, or relative links not
  pointing into the repo) to `.bak` as well, so the next stow run self-heals.
  Paths resolving INSIDE the repo (real files reached through a stow
  tree-fold, e.g. `~/.config/opencode` → repo dir on a fresh machine) are
  kept: mv-ing them to `.bak` renames them inside the repo.
- Installers never clobber: existing dotfiles are moved to `.bak` once
  (`backup_once` in shell/prompt_utils.sh); if file and `.bak` both exist the
  installer skips and lets stow fail safely.

## Verification

`bash tests/run_tests.sh` — syntax (`bash -n` / `zsh -n`), unit tests for
`backup_once`, stow integration into a fake `$HOME` (catches `.stow-local-ignore`
leaks), package list sanity. Lint shell scripts with `shellcheck` — CI enforces
both. The `smoke` CI job additionally runs every `install.sh` on a clean runner;
every installer and area script is safe to re-run (e.g. `bash zsh/install.sh`).
