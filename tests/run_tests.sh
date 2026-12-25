#!/bin/bash
# Test suite for the dotfiles repo: syntax checks, backup_once unit tests,
# stow package integration and package list sanity. No framework, pure bash.
# Run from anywhere: bash tests/run_tests.sh

set -u

DIR="$(dirname "$(readlink -f "$0")")"
REPO_ROOT="$(dirname "$DIR")"

pass=0
fail=0

ok()  { pass=$((pass + 1)); echo "  ok   - $1"; }
bad() { fail=$((fail + 1)); echo "  FAIL - $1"; }

expect_ok() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi; }

# shellcheck disable=SC1091
source "$REPO_ROOT/shell/prompt_utils.sh"

echo "== syntax: bash -n =="
while IFS= read -r f; do
  expect_ok "bash -n $f" bash -n "$f"
done < <(find "$REPO_ROOT" -name '*.sh' -not -path '*/.git/*' | sort)

echo "== syntax: zsh -n =="
if command -v zsh >/dev/null 2>&1; then
  while IFS= read -r f; do
    expect_ok "zsh -n $f" zsh -n "$f"
  done < <(find "$REPO_ROOT" \( -name '*.zsh' -o -name '*.zsh-theme' -o -name '.zshrc' \) -not -path '*/.git/*' | sort)
else
  echo "  skip - zsh not installed"
fi

echo "== unit: backup_once =="
t="$(mktemp -d)"

expect_ok "missing file: rc 0, no backup created" bash -c "
  source '$REPO_ROOT/shell/prompt_utils.sh'
  backup_once '$t/missing' && [ ! -e '$t/missing.bak' ]"

echo x > "$t/f"
expect_ok "real file: moved to .bak" bash -c "
  source '$REPO_ROOT/shell/prompt_utils.sh'
  backup_once '$t/f' && [ -e '$t/f.bak' ] && [ ! -e '$t/f' ]"

echo x > "$t/g"; echo y > "$t/g.bak"
expect_ok "file + .bak both exist: refuses (rc 1), both kept" bash -c "
  source '$REPO_ROOT/shell/prompt_utils.sh'
  if backup_once '$t/g'; then exit 1; fi
  [ -e '$t/g' ] && [ -e '$t/g.bak' ]"

ln -s /etc/hostname "$t/l"
owned_rel="$(realpath --relative-to "$t" "$REPO_ROOT")"

expect_ok "stow-owned relative link: rc 0, untouched" bash -c "
  ln -s '$owned_rel/README.md' '$t/owned'
  source '$REPO_ROOT/shell/prompt_utils.sh'
  backup_once '$t/owned' && [ -L '$t/owned' ] && [ ! -e '$t/owned.bak' ]"

expect_ok "stow-owned dangling link: rc 0, untouched (stow repairs it)" bash -c "
  ln -s '$owned_rel/nonexistent-file-xyz' '$t/owned_dangling'
  source '$REPO_ROOT/shell/prompt_utils.sh'
  backup_once '$t/owned_dangling' && [ -L '$t/owned_dangling' ]"

expect_ok "absolute symlink: foreign, moved to .bak" bash -c "
  source '$REPO_ROOT/shell/prompt_utils.sh'
  backup_once '$t/l' && [ -L '$t/l.bak' ] && [ ! -e '$t/l' ]"

expect_ok "relative foreign link: moved to .bak" bash -c "
  ln -s elsewhere/x '$t/foreign'
  source '$REPO_ROOT/shell/prompt_utils.sh'
  backup_once '$t/foreign' && [ -L '$t/foreign.bak' ] && [ ! -e '$t/foreign' ]"

# Regression: on a fresh machine stow tree-folds ~/.config/opencode into a
# symlink to the repo dir, so cli.json is reached through the fold and looks
# like a regular file. backup_once must NOT mv it — that renamed the repo's
# own file to cli.json.bak and git showed it as deleted (Termux bug).
fold_repo="$(mktemp -d)"
fold_home="$(mktemp -d)"
fold_new="$(mktemp -d)"
mkdir -p "$fold_repo/.config/opencode" "$fold_home/.config"
printf '{}\n' >"$fold_repo/.config/opencode/cli.json"
ln -s "$fold_repo/.config/opencode" "$fold_home/.config/opencode"
expect_ok "folded-dir file resolving into the repo: rc 0, untouched" bash -c "
  source '$REPO_ROOT/shell/prompt_utils.sh'
  DOTFILES_ROOT='$fold_repo'
  backup_once '$fold_home/.config/opencode/cli.json' &&
    [ -e '$fold_repo/.config/opencode/cli.json' ] &&
    [ ! -e '$fold_repo/.config/opencode/cli.json.bak' ]"
expect_ok "folded-dir file resolving outside the repo: foreign, moved to .bak" bash -c "
  source '$REPO_ROOT/shell/prompt_utils.sh'
  DOTFILES_ROOT='$fold_new'
  backup_once '$fold_home/.config/opencode/cli.json' &&
    [ -e '$fold_repo/.config/opencode/cli.json.bak' ] &&
    [ ! -e '$fold_repo/.config/opencode/cli.json' ]"
rm -rf "$fold_repo" "$fold_home" "$fold_new"

rm -rf "$t"

echo "== unit: require_cmds =="
expect_ok "all present: rc 0" bash -c "
  source '$REPO_ROOT/shell/prompt_utils.sh'
  require_cmds bash:bash grep:grep"
expect_ok "missing: rc 1" bash -c "
  source '$REPO_ROOT/shell/prompt_utils.sh'
  if require_cmds bash:bash opencode-selftest-missing:pkgname; then exit 1; fi"

echo "== integration: stow into fake \$HOME =="
if command -v stow >/dev/null 2>&1; then
  fake="$(mktemp -d)"
  # mirror stow_home(): ~/.config must pre-exist, or stow claims the whole dir
  mkdir -p "$fake/.config"
  # opencode keeps its own artifacts in the real ~/.config/opencode; stow must
  # skip them (.stow-local-ignore), never back them up and never link over them
  mkdir -p "$fake/.config/opencode"
  mkdir -p "$fake/.config/opencode/node_modules"
  printf '{}\n' >"$fake/.config/opencode/package.json"
  printf 'lock\n' >"$fake/.config/opencode/package-lock.json"
  printf 'ig\n' >"$fake/.config/opencode/.gitignore"
  # herdr keeps runtime artifacts next to its config in the real
  # ~/.config/herdr; stow must skip them, same as opencode's
  mkdir -p "$fake/.config/herdr/session-snapshots"
  printf 'state\n' >"$fake/.config/herdr/session.json"
  printf 'log\n' >"$fake/.config/herdr/herdr-server.log"
  # stale repo-side artifacts (opencode once ran inside the repo): must be
  # ignored too, or stow tree-folds/conflicts with the fake $HOME copies
  repo_nm="$REPO_ROOT/.config/opencode/node_modules"
  repo_pj="$REPO_ROOT/.config/opencode/package.json"
  test_nm=0; test_pj=0
  if [ ! -e "$repo_nm" ]; then mkdir -p "$repo_nm"; test_nm=1; fi
  if [ ! -e "$repo_pj" ]; then printf '{}\n' >"$repo_pj"; test_pj=1; fi
  # same for herdr's runtime (written into the repo on tree-folded machines)
  repo_hs="$REPO_ROOT/.config/herdr/herdr.sock"
  test_hs=0
  if [ ! -e "$repo_hs" ]; then printf '' >"$repo_hs"; test_hs=1; fi
  expect_ok "stow succeeds" stow -d "$REPO_ROOT" -t "$fake" .
  for l in .zshrc .vimrc .tmux.conf .irbrc; do
    expect_ok "linked: $l" bash -c "[ -L '$fake/$l' ] && [ '$fake/$l' -ef '$REPO_ROOT/$l' ]"
  done
  expect_ok "not hijacked: .config" bash -c "[ -d '$fake/.config' ] && [ ! -L '$fake/.config' ]"
  expect_ok "linked: .config/mise" bash -c "[ '$fake/.config/mise/config.toml' -ef '$REPO_ROOT/.config/mise/config.toml' ]"
  expect_ok "linked: opencode cli.json" \
    bash -c "[ -L '$fake/.config/opencode/cli.json' ] && [ '$fake/.config/opencode/cli.json' -ef '$REPO_ROOT/.config/opencode/cli.json' ]"
  expect_ok "untouched: opencode artifacts" bash -c "
    [ -d '$fake/.config/opencode/node_modules' ] &&
    [ \"\$(cat '$fake/.config/opencode/package.json')\" = '{}' ] &&
    [ ! -L '$fake/.config/opencode/package.json' ]"
  expect_ok "repo artifacts not linked into \$HOME node_modules" \
    bash -c "[ -z \"\$(ls -A '$fake/.config/opencode/node_modules')\" ]"
  expect_ok "linked: herdr config.toml" \
    bash -c "[ -L '$fake/.config/herdr/config.toml' ] && [ '$fake/.config/herdr/config.toml' -ef '$REPO_ROOT/.config/herdr/config.toml' ]"
  expect_ok "untouched: herdr artifacts" bash -c "
    [ \"\$(cat '$fake/.config/herdr/session.json')\" = 'state' ] &&
    [ ! -L '$fake/.config/herdr/session.json' ]"
  expect_ok "repo herdr artifacts not linked into \$HOME" \
    bash -c "[ ! -e '$fake/.config/herdr/herdr.sock' ]"
  for f in README.md AGENTS.md libs.list .stow-local-ignore .git .gitignore \
           .agents scripts shell zsh vim tmux termux gnome tests .github; do
    expect_ok "not leaked: $f" bash -c "[ ! -e '$fake/$f' ] && [ ! -L '$fake/$f' ]"
  done
  [ "$test_pj" -eq 1 ] && rm -f "$repo_pj"
  [ "$test_nm" -eq 1 ] && rm -rf "$repo_nm"
  [ "$test_hs" -eq 1 ] && rm -f "$repo_hs"
  stow -D -d "$REPO_ROOT" -t "$fake" .
  rm -rf "$fake"
else
  echo "  skip - stow not installed"
fi

echo "== integration: stow fold + backup_once (fresh-machine regression) =="
# On a fresh machine nothing pre-creates ~/.config/opencode, so stow
# tree-folds it into a single symlink to the repo dir. backup_once must then
# recognize cli.json as the repo's own file reached through the fold and
# never mv it to .bak — that renamed cli.json inside the repo and git showed
# it as deleted (Termux).
if command -v stow >/dev/null 2>&1; then
  fold="$(mktemp -d)"
  mkdir -p "$fold/.config"
  expect_ok "stow succeeds without a pre-made opencode dir" stow -d "$REPO_ROOT" -t "$fold" .
  expect_ok "folded: .config/opencode is a symlink into the repo" \
    bash -c "[ -L '$fold/.config/opencode' ]"
  expect_ok "backup_once keeps folded cli.json (rc 0, no .bak anywhere)" bash -c "
    source '$REPO_ROOT/shell/prompt_utils.sh'
    backup_once '$fold/.config/opencode/cli.json' &&
      [ '$fold/.config/opencode/cli.json' -ef '$REPO_ROOT/.config/opencode/cli.json' ] &&
      [ ! -e '$REPO_ROOT/.config/opencode/cli.json.bak' ]"
  expect_ok "folded: .config/herdr is a symlink into the repo" \
    bash -c "[ -L '$fold/.config/herdr' ]"
  # herdr running on a folded machine drops its runtime inside the repo; a
  # later stow run must ignore it, not conflict with or manage it
  test_json=0; test_sock=0; test_snap=0
  if [ ! -e "$REPO_ROOT/.config/herdr/session.json" ]; then
    printf '' >"$REPO_ROOT/.config/herdr/session.json"; test_json=1
  fi
  if [ ! -e "$REPO_ROOT/.config/herdr/herdr.sock" ]; then
    printf '' >"$REPO_ROOT/.config/herdr/herdr.sock"; test_sock=1
  fi
  if [ ! -d "$REPO_ROOT/.config/herdr/session-snapshots" ]; then
    mkdir -p "$REPO_ROOT/.config/herdr/session-snapshots"
    printf '{}' >"$REPO_ROOT/.config/herdr/session-snapshots/s1.json"
    test_snap=1
  fi
  expect_ok "restow succeeds with herdr runtime junk in the repo" \
    stow -d "$REPO_ROOT" -t "$fold" .
  [ "$test_json" -eq 1 ] && rm -f "$REPO_ROOT/.config/herdr/session.json"
  [ "$test_sock" -eq 1 ] && rm -f "$REPO_ROOT/.config/herdr/herdr.sock"
  [ "$test_snap" -eq 1 ] && rm -rf "$REPO_ROOT/.config/herdr/session-snapshots"
  stow -D -d "$REPO_ROOT" -t "$fold" .
  rm -rf "$fold"
else
  echo "  skip - stow not installed"
fi

echo "== sanity: package lists =="
for list in "$REPO_ROOT/libs.list" "$REPO_ROOT/termux/libs.list"; do
  label="${list#"$REPO_ROOT"/}"
  expect_ok "exists and non-empty: $label" test -s "$list"
  expect_ok "no duplicates: $label" bash -c "! sort '$list' | uniq -d | grep -q ."
done

echo "== sanity: install scripts check their dependencies =="
expect_ok "zsh/install.sh checks curl/git/zsh" \
  bash -c "grep -q 'require_cmds curl:curl git:git zsh:zsh' '$REPO_ROOT/zsh/install.sh'"
expect_ok "vim/install.sh checks curl/git/vim" \
  bash -c "grep -q 'require_cmds curl:curl git:git vim:vim' '$REPO_ROOT/vim/install.sh'"
expect_ok "vimrc uses vim-lsp-settings for LSP servers" \
  bash -c "grep -q 'mattn/vim-lsp-settings' '$REPO_ROOT/.vimrc'"
expect_ok "tmux/install.sh checks git/tmux" \
  bash -c "grep -q 'require_cmds git:git tmux:tmux' '$REPO_ROOT/tmux/install.sh'"
expect_ok "gnome/install.sh checks its dependencies" \
  bash -c "grep -q 'require_cmds dconf:dconf-cli' '$REPO_ROOT/gnome/install.sh'"
expect_ok "gnome/dump.sh refuses to run without scrub.list paths" \
  bash -c "grep -q 'refusing to dump' '$REPO_ROOT/gnome/dump.sh'"

echo "== sanity: step dispatchers =="
t="$(mktemp -d)"
if bash "$REPO_ROOT/scripts/ubuntu.sh" help >"$t/ubuntu.txt"; then
  ok "ubuntu.sh help runs"
else
  bad "ubuntu.sh help runs"
fi
if bash "$REPO_ROOT/scripts/termux.sh" help >"$t/termux.txt"; then
  ok "termux.sh help runs"
else
  bad "termux.sh help runs"
fi
for s in update packages chsh stow mise shell zsh vim tmux gnome; do
  expect_ok "ubuntu.sh help lists: $s" grep -qw "$s" "$t/ubuntu.txt"
done
for s in update packages chsh stow shell zsh vim tmux; do
  expect_ok "termux.sh help lists: $s" grep -qw "$s" "$t/termux.txt"
done
expect_ok "ubuntu.sh help lists: --except" grep -qF -- '--except' "$t/ubuntu.txt"
expect_ok "termux.sh help lists: --except" grep -qF -- '--except' "$t/termux.txt"
# Parse-time misuse fails before any step runs, so the real system is safe
expect_ok "step list + --except together is an error" \
  bash -c "! bash '$REPO_ROOT/scripts/ubuntu.sh' stow --except gnome >/dev/null 2>&1"
expect_ok "--except needs at least one step" \
  bash -c "! bash '$REPO_ROOT/scripts/ubuntu.sh' --except >/dev/null 2>&1"
expect_ok "--except rejects unknown steps" \
  bash -c "! bash '$REPO_ROOT/scripts/ubuntu.sh' --except nope >/dev/null 2>&1"
rm -rf "$t"

echo "== integration: dispatcher without admin rights =="
# Fake $HOME + fake PATH with every binary except sudo/curl/git/vim/tmux/
# gnome-shell: sudo-only steps must be skipped with a warning, the rest must
# fail loudly. gnome is excluded here — its auto-skip has its own test below.
make_fake_bin() {
  local dest="$1" d f
  mkdir -p "$dest"
  for d in /usr/bin /bin; do
    [ -d "$d" ] || continue
    for f in "$d"/*; do
      ln -s "$f" "$dest/$(basename "$f")" 2>/dev/null || true
    done
  done
  rm -f "$dest/sudo" "$dest/curl" "$dest/git" "$dest/vim" "$dest/tmux" "$dest/gnome-shell"
}

fb="$(mktemp -d)"
fh="$(mktemp -d)"
make_fake_bin "$fb"
if HOME="$fh" PATH="$fb" bash "$REPO_ROOT/scripts/ubuntu.sh" --except gnome >"$fh/out.txt" 2>&1; then
  rc=0
else
  rc=$?
fi
for s in update packages chsh; do
  expect_ok "dispatcher skips without sudo: $s" grep -qF "step '$s' skipped" "$fh/out.txt"
done
expect_ok "dispatcher reports failed steps in order" \
  grep -qF "Failed steps: mise zsh vim tmux" "$fh/out.txt"
expect_ok "dispatcher exits 1 when steps fail" test "$rc" -eq 1
rm -rf "$fb" "$fh"

echo "== integration: dispatcher skips gnome without gnome-shell =="
# Kubuntu and other KDE flavours: the default run must degrade the gnome step
# to a warning-skip instead of failing
fb="$(mktemp -d)"
fh="$(mktemp -d)"
make_fake_bin "$fb"
if HOME="$fh" PATH="$fb" bash "$REPO_ROOT/scripts/ubuntu.sh" >"$fh/out.txt" 2>&1; then
  rc=0
else
  rc=$?
fi
expect_ok "gnome auto-skips without gnome-shell" \
  grep -qF "gnome-shell not found — step 'gnome' skipped" "$fh/out.txt"
expect_ok "gnome skip does not mask the other failures" \
  grep -qF "Failed steps: mise zsh vim tmux" "$fh/out.txt"
rm -rf "$fb" "$fh"

echo "== integration: stow self-heals a foreign ~/.zshrc =="
# Emulate what oh-my-zsh leaves behind after a fresh install: an absolute
# ~/.zshrc symlink stow does not own (stow used to abort with
# "existing target is not owned by stow" until it was deleted by hand).
fb="$(mktemp -d)"
fh="$(mktemp -d)"
make_fake_bin "$fb"
ln -s /nonexistent/old-repo/.zshrc "$fh/.zshrc"
if HOME="$fh" PATH="$fb" bash "$REPO_ROOT/scripts/ubuntu.sh" stow >"$fh/out.txt" 2>&1; then
  ok "stow succeeds over a foreign symlink"
else
  bad "stow succeeds over a foreign symlink"
fi
expect_ok "foreign .zshrc backed up" test -L "$fh/.zshrc.bak"
expect_ok ".zshrc is now a relative stow link" bash -c "
  d=\"\$(readlink '$fh/.zshrc')\" && [ -n \"\$d\" ] && [ \"\${d#/}\" = \"\$d\" ]"
expect_ok ".zshrc resolves into the repo" \
  bash -c "[ '$fh/.zshrc' -ef '$REPO_ROOT/.zshrc' ]"
rm -rf "$fb" "$fh"

echo "== sanity: tpm headless fork-bomb guard =="
expect_ok "install.sh sets TMUX_HEADLESS for tpm scripts" \
  bash -c "grep -q 'TMUX_HEADLESS=1 bash' '$REPO_ROOT/tmux/install.sh'"
expect_ok ".tmux.conf guards run -b tpm with TMUX_HEADLESS" \
  bash -c "grep -q 'TMUX_HEADLESS' '$REPO_ROOT/.tmux.conf'"

echo "== sanity: opencode config is stowed, secrets are not =="
expect_ok "ubuntu.sh backs up cli.json" \
  bash -c "grep -q 'backup_once.*opencode/cli.json' '$REPO_ROOT/scripts/ubuntu.sh'"
expect_ok "termux.sh backs up cli.json" \
  bash -c "grep -q 'backup_once.*opencode/cli.json' '$REPO_ROOT/scripts/termux.sh'"
expect_ok "stow ignore covers service.json" \
  bash -c "grep -q 'service.*json' '$REPO_ROOT/.stow-local-ignore'"
expect_ok "gitignore covers service.json" \
  bash -c "grep -q 'opencode/service.json' '$REPO_ROOT/.gitignore'"

echo "== sanity: .stow-local-ignore covers opencode artifacts and .agents =="
expect_ok "ignores node_modules" \
  bash -c "grep -q '^node_modules$' '$REPO_ROOT/.stow-local-ignore'"
expect_ok "ignores package.json" \
  bash -c "grep -q '^package\.json$' '$REPO_ROOT/.stow-local-ignore'"
expect_ok "ignores .agents" \
  bash -c "grep -q '^\.agents$' '$REPO_ROOT/.stow-local-ignore'"

echo "== sanity: herdr config is stowed, runtime is not =="
expect_ok "ubuntu.sh backs up herdr config.toml" \
  bash -c "grep -q 'backup_once.*herdr/config.toml' '$REPO_ROOT/scripts/ubuntu.sh'"
expect_ok "termux.sh backs up herdr config.toml" \
  bash -c "grep -q 'backup_once.*herdr/config.toml' '$REPO_ROOT/scripts/termux.sh'"
expect_ok "stow ignore covers herdr runtime" \
  bash -c "grep -q 'herdr.*sock' '$REPO_ROOT/.stow-local-ignore'"
expect_ok "gitignore covers herdr runtime" \
  bash -c "grep -q 'config/herdr' '$REPO_ROOT/.gitignore'"

echo "== sanity: gnome dumps carry no machine-specific values or secrets =="
# dump.sh must scrub everything on scrub.list (secrets like API keys,
# machine ids like eDP-1) and never dump the background / remote-access
# trees — install.sh owns the background, remote-desktop holds credentials
expect_ok "dumps are scrubbed" \
  bash -c "! grep -rE 'sourcecraft|pv1_|keyring-secrets|preferred-monitor-by-connector|right-box-order|enabled-extensions|disabled-extensions|remote-access|remote-desktop' \
    '$REPO_ROOT/gnome/extensions.dconf' '$REPO_ROOT/gnome/settings.dconf' '$REPO_ROOT/gnome/ptyxis.dconf'"
expect_ok "every scrub.list line is an absolute dconf key path" \
  bash -c "grep -vE '^[[:space:]]*(#|$)' '$REPO_ROOT/gnome/scrub.list' | grep -qE '^/org/gnome/.+'"

echo
echo "passed: $pass, failed: $fail"
[ "$fail" -eq 0 ]
