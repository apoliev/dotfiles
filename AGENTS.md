# AGENTS.md

Dotfiles deployed as one GNU Stow package into `$HOME`. Tests: `bash tests/run_tests.sh`;
CI: `.github/workflows/ci.yml` (no build step).

## Layout & Stow

- Repo root **is** the stow package: `stow -d ~/.dotfiles -t "$HOME" .` symlinks
  top-level dotfiles (`.zshrc`, `.vimrc`, `.tmux.conf`, `.irbrc`, `.config/`) into `$HOME`.
- `stow_home()` pre-creates `~/.config` (`mkdir -p`) so stow folds into it and
  links only entries from `.config/` (mise, opencode, herdr) — if `~/.config` didn't
  exist, stow would symlink the whole directory into the repo and programs
  would write their configs into it.
- `.stow-local-ignore` excludes non-dotfiles from stowing. **Any new top-level
  file/dir that is not a dotfile must be added there**, or stow symlinks it into `$HOME`.
  It also ignores `.agents`, opencode's machine-local artifacts (`node_modules`,
  `package*.json`, `service.json`): opencode keeps its own copies in the real
  `~/.config/opencode`, and `service.json` holds a secret. Herdr's runtime
  (sockets, logs, `session.json`, `session-snapshots/`) is ignored the same
  way. Git-cleanliness for those paths lives in the root `.gitignore`.
- `~/.config/opencode/` is stowed: `cli.json` (TUI settings) only —
  server config (`opencode.jsonc`) and agent definitions live machine-local,
  outside this repo. `service.json` stays machine-local too.
- `~/.config/herdr/` is stowed the same way: `config.toml` (theme, UI settings)
  only — herdr's runtime (sockets, logs, session state) stays machine-local.
  On fresh machines stow tree-folds the dir, so herdr writes its runtime
  INTO the repo — that is why it must stay ignored in both ignore lists.
- Per-area dirs (`zsh/`, `vim/`, `tmux/`, `shell/`) are NOT stowed — their `install.sh`
  scripts symlink pieces into `~/.oh-my-zsh/custom`, `~/.local/lib`, `~/.vim`, `~/.tmux/plugins`.
- `gnome/` is NOT stowed either — `install.sh` applies everything directly
  (GNOME Shell extensions per `extensions.list`: apt packages / EGO API resolved
  for the running shell version / GitHub release zips with sha256 check;
  `extensions.dconf` + `settings.dconf` + `ptyxis.dconf` via `dconf load`;
  wallpapers from `wallpapers/`; rebuilds `enabled-extensions` from
  `extensions.list`). `dump.sh` regenerates the dumps from live settings on a
  configured machine: only allow-listed dconf subtrees are dumped, and keys
  from `scrub.list` (secrets like API keys, machine ids like `eDP-1`) are
  stripped from the output. Background/remote-desktop trees are never dumped
  — `install.sh` owns the background, remote trees hold credentials. Any new
  dumped subtree ⇒ review the allow-list and `scrub.list` first.

## Install flow

`scripts/ubuntu.sh` (apt/snap) and `scripts/termux.sh` (pkg) duplicate the same step
order: update system → install packages from `libs.list` / `termux/libs.list` →
set default shell (`chsh -s zsh`) → stow →
[ubuntu only: install mise + `mise install` + `mise up`] → run `shell/zsh/vim/tmux` install scripts →
[ubuntu only: `gnome/install.sh` — extensions, dconf settings, wallpapers].

- Both installers are step dispatchers: no arguments = everything in the
  default order, otherwise only the listed steps (`bash scripts/ubuntu.sh stow zsh`,
  `help` lists them; `all` forces the full run). `--except STEP...` inverts the
  selection — runs everything except the named steps; the same parser lives in
  both installers, and mixing an explicit step list with `--except` is an error.
  Failed steps are collected and reported at the end; sudo-only steps (`update`,
  `packages`, `chsh`) are skipped with a warning when the account has no admin
  rights (an explicitly requested sudo step counts as failed). The gnome step
  additionally skips itself without `gnome-shell` (KDE flavours) — but fails
  loudly when `gnome` was requested by name.
- Area `install.sh` scripts are independent: each one checks its dependencies
  up front via `require_cmds` (shell/prompt_utils.sh) and fails with an
  `apt`/`pkg` install hint instead of dying halfway through.
- **Mirror every installer change in both scripts.** Termux never gets mise
  (`.zshrc` guards the mise plugin with `$TERMUX_VERSION`).
- Package lists are per-platform with different names (e.g. `gnupg2` vs `gnupg`).
  Ubuntu system packages go in root `libs.list`, Termux in `termux/libs.list`.
  Desktop-specific packages stay out of `libs.list` (it must also install on
  KDE flavours) — `gnome/install.sh` apt-installs its own extras
  (`gnome-shell-ubuntu-extensions`) on demand.
- CLI tools (bat, fd, fzf, jq, ripgrep, node, python, ruby, go,
  opencode, …) come from `.config/mise/config.toml`, **not** libs.list.
- Area `install.sh` scripts must stay idempotent: skip existing installs,
  `git pull --ff-only` vendor checkouts, `rm -rf` + `ln -s` for our own links.

## Where plugins live

- vim: vim-plug; plugin list in `.vimrc` (`Plug` lines); `vim/install.sh` installs
  vim-plug and runs `:PlugInstall`. Vim is the ONLY editor this repo deploys —
  the config must stay low-dependency: no Nerd Font requirements (lightline
  plain separators, text-only highlights), no compilation, and every optional
  feature is guarded (`executable('fzf')` / `executable('rg')` for the fzf
  maps, `has('terminal')` for the terminal toggle and the vim-test strategy),
  so it also works in Termux and for users without admin rights.
- vim LSP: `vim-lsp` + `mattn/vim-lsp-settings` (the mason analog). The
  settings plugin owns the per-filetype server registry and installs missing
  binaries on demand into `~/.vim` (y/n prompt on first open of a file, or
  `:LspSettingsInstall <server>`); keymaps (`gd`/`gD`/`K`/`gr`/`<leader>rn`/
  `<leader>ca`) are wired in the `lsp_buffer_enabled` autocmd in `.vimrc`.
  No server installed = no LSP, the editor still works. Diagnostics live in
  the quickfix list (`<leader>d` → `:LspDocumentDiagnostics`).
- tmux: TPM; plugin list in `.tmux.conf` (`@plugin` lines); `tmux/install.sh` clones
  tpm and runs install/update.
- zsh: oh-my-zsh; custom `copy` plugin + `bira-shell` theme (`zsh/custom`,
  `zsh/themes`) are symlinked into the oh-my-zsh custom dir by `zsh/install.sh`.
  New oh-my-zsh plugins must also be added to `plugins=(...)` in `.zshrc`.
  A fresh omz install overwrites `~/.zshrc` with its template — `zsh/install.sh`
  re-links the stowed one right after.
- tagbar needs `universal-ctags` (Ubuntu libs.list only — it does not install
  on Termux, `<F8>` is only usable there when ctags exists some other way);
  fzf maps need `fzf`, the grep maps (`<C-w>f`, `<F5>` TODO search) also need
  `ripgrep` (Ubuntu libs.list only — Termux has no ripgrep, the maps just stay
  unmapped there).
- gnome: Shell extensions are not vendored — `gnome/extensions.list` maps each
  uuid to its source (apt package, extensions.gnome.org pk, GitHub repo) and
  `gnome/install.sh` downloads at apply time, so versions track the GNOME
  Shell release of the target machine. `gnome/dump.sh` must be re-run on the
  home machine to refresh the dconf dumps after GNOME settings change; it
  refuses to dump when `gnome/scrub.list` has no key paths.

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
