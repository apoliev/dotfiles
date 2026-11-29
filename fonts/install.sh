#!/bin/bash

set -e

DIR="$(dirname "$(readlink -f "$0")")"

# shellcheck disable=SC1091
source "$DIR/../shell/prompt_utils.sh"

# The Nerd Font variant the nvim UI (lualine, neo-tree, diffview, which-key,
# trouble) expects in the CLIENT terminal — the program that actually renders
# the glyphs, not this machine. See the AGENTS.md nvim section.
FONT_VERSION="v3.5.1"
FONT_ZIP="DejaVuSansMono.zip"
# Per-asset sha256 from the release page (github assets API, "digest" field)
FONT_ZIP_SHA256="45d26b54728e01a665de4a1899ec146c79ea0752f6a0b09e1335e49187d04652"
# The name table of the patched DejaVu font carries ONLY nameID=1
# "DejaVuSansM Nerd Font" (no typographic nameID=16), so both GDI and
# DirectWrite — and thus the Windows Terminal font.face value — use the
# short form, not "DejaVuSansMono Nerd Font".
FONT_FAMILY="DejaVuSansM Nerd Font"
FONT_URL="https://github.com/ryanoasis/nerd-fonts/releases/download/${FONT_VERSION}/${FONT_ZIP}"

is_wsl() {
  [ -n "${WSL_DISTRO_NAME:-}" ] && return 0
  grep -qi microsoft /proc/version 2>/dev/null
}

# Download the release zip into $1 and verify its digest (mise-installer style:
# pinned version + pinned sha256, no pipe-to-shell).
fetch_font() {
  local dest="$1"
  prompt_txt "Downloading ${FONT_ZIP} ${FONT_VERSION}..."
  curl -fsSL -o "$dest/$FONT_ZIP" "$FONT_URL"
  echo "$FONT_ZIP_SHA256  $dest/$FONT_ZIP" | sha256sum -c - >/dev/null ||
    { show_error "sha256 mismatch for $FONT_ZIP"; return 1; }
}

# Native desktop Linux: user-level font install, no sudo needed.
install_native() {
  require_cmds fc-cache:fontconfig fc-list:fontconfig || return 1
  if fc-list 2>/dev/null | grep -qi "$FONT_FAMILY"; then
    show_success "$FONT_FAMILY is already installed\n"
    return 0
  fi

  local tmp dest
  tmp="$(mktemp -d)"
  dest="$HOME/.local/share/fonts/nerd-fonts"
  fetch_font "$tmp"
  prompt_txt "Installing into $dest..."
  mkdir -p "$dest"
  unzip -o -j -q "$tmp/$FONT_ZIP" '*.ttf' -d "$dest"
  rm -rf "$tmp"
  fc-cache -f "$dest" >/dev/null 2>&1

  if fc-list 2>/dev/null | grep -qi "$FONT_FAMILY"; then
    show_success "$FONT_FAMILY installed — pick it in your terminal settings\n"
  else
    show_error "Installed but fontconfig does not see it yet — re-open the terminal\n"
    return 1
  fi
}

# First settings.json of a per-user Windows Terminal install (stable, preview
# or unpackaged) found under /mnt/c/Users/<user>.
find_wt_settings() {
  local user_dir f
  for user_dir in /mnt/c/Users/*; do
    [ -d "$user_dir" ] || continue
    case "$(basename "$user_dir")" in
      Public | Default | 'Default User' | 'All Users' | 'Все пользователи') continue ;;
    esac
    for f in \
      "$user_dir/AppData/Local/Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState/settings.json" \
      "$user_dir/AppData/Local/Packages/Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe/LocalState/settings.json" \
      "$user_dir/AppData/Local/Microsoft/Windows Terminal/settings.json"; do
      if [ -f "$f" ]; then
        printf '%s\n' "$f"
        return 0
      fi
    done
  done
  return 1
}

find_powershell() {
  if command -v powershell.exe >/dev/null 2>&1; then
    command -v powershell.exe
  elif [ -x "/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe" ]; then
    echo "/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe"
  else
    return 1
  fi
}

# Number of Windows font families matching FONT_FAMILY (0 when not installed).
windows_family_count() {
  local ps="$1"
  "$ps" -NoProfile -Command \
    "Add-Type -AssemblyName System.Drawing; @([System.Drawing.Text.InstalledFontCollection]::new().Families | Where-Object { \$_.Name -eq '$FONT_FAMILY' }).Count" \
    2>/dev/null || echo 0
}

# WSL: fonts must land on the WINDOWS side (the terminal that renders them),
# then the Windows Terminal default font face is pointed at the family.
install_wsl() {
  require_cmds python3:python3 || return 1
  local ps settings
  ps="$(find_powershell)" || {
    show_warn "powershell.exe not found — install ${FONT_ZIP} on Windows manually\n"
    return 1
  }

  # Locate the Windows user (via Terminal settings, else the first real
  # profile dir) and the staging dir used for download/manual fallback.
  local ps settings win_user="" win_staging settings_win
  ps="$(find_powershell)" || {
    show_warn "powershell.exe not found — install ${FONT_ZIP} on Windows manually\n"
    return 1
  }
  settings="$(find_wt_settings)" || settings=""
  if [ -n "$settings" ]; then
    # /mnt/c/Users/<u>/AppData/... -> derive the Windows user dir (field 5:
    # the leading slash makes field 1 empty)
    win_user="$(printf '%s' "$settings" | cut -d/ -f5)"
  else
    win_user="$(find /mnt/c/Users -mindepth 1 -maxdepth 1 -type d \
      ! -name Public ! -name Default ! -name 'Default User' \
      ! -name 'All Users' ! -name 'Все пользователи' 2>/dev/null \
      | head -1 | cut -d/ -f5)"
  fi
  [ -n "$win_user" ] || { show_error "No Windows user dir found under /mnt/c/Users"; return 1; }
  win_staging="/mnt/c/Users/$win_user/AppData/Local/Temp/dejavu-nerd-font"
  settings_win="C:\\Users\\$win_user\\AppData\\Local\\Temp\\dejavu-nerd-font"

  # Already installed (previous run)? Just make sure WT points at it.
  if [ "$(windows_family_count "$ps")" -ge 1 ] 2>/dev/null; then
    rm -rf "$win_staging" # leftovers from a failed attempt
    show_success "$FONT_FAMILY already installed on Windows\n"
  else
    prompt_txt "Installing $FONT_FAMILY for Windows user '$win_user'..."
    mkdir -p "$win_staging"
    fetch_font "$win_staging"
    unzip -o -j -q "$win_staging/$FONT_ZIP" '*.ttf' -d "$win_staging"

    # CopyHere into the shell fonts namespace installs for the CURRENT user
    # (no UAC); the PS snippet is written to disk to keep the quoting sane.
    cat > "$win_staging/install-fonts.ps1" <<PS1
\$ErrorActionPreference = 'Stop'
\$shell = New-Object -ComObject Shell.Application
\$fonts = \$shell.Namespace(0x14)
if (-not \$fonts) { throw 'fonts namespace unavailable' }
Get-ChildItem -Path '$settings_win' -Filter '*.ttf' |
  ForEach-Object { \$fonts.CopyHere(\$_.FullName, 0x14) }
PS1
    "$ps" -NoProfile -ExecutionPolicy Bypass -File \
      "${settings_win}\\install-fonts.ps1"

    # CopyHere is asynchronous — poll until GDI actually lists the family
    local tries=24
    while [ "$tries" -gt 0 ]; do
      [ "$(windows_family_count "$ps")" -ge 1 ] 2>/dev/null && break
      tries=$((tries - 1))
      sleep 5
    done
    if [ "$(windows_family_count "$ps")" -ge 1 ] 2>/dev/null; then
      rm -rf "$win_staging"
      show_success "$FONT_FAMILY installed on Windows\n"
    else
      show_warn "Automatic install did not finish — do it manually:\n"
      show_warn "  open C:/Users/$win_user/AppData/Local/Temp/dejavu-nerd-font\n"
      show_warn "  select all .ttf -> right click -> Install\n"
      return 1
    fi
  fi

  # Point Windows Terminal defaults at the family (all profiles).
  settings="$(find_wt_settings)" || {
    show_warn "Windows Terminal settings.json not found — set the font face manually\n"
    return 0
  }
  local state
  state="$(python3 - "$settings" "$FONT_FAMILY" <<'PY'
import json, sys, pathlib
path = pathlib.Path(sys.argv[1])
family = sys.argv[2]
try:
    data = json.loads(path.read_text(encoding="utf-8-sig"))
except Exception:
    print("unparsable"); raise SystemExit(3)
profiles = data.get("profiles")
if not isinstance(profiles, dict):
    print("legacy-schema"); raise SystemExit(3)
defaults = profiles.setdefault("defaults", {})
font = defaults.setdefault("font", {})
if font.get("face") == family:
    print("already")
else:
    bak = path.with_suffix(".json.bak")
    if not bak.exists():
        bak.write_bytes(path.read_bytes())
    font["face"] = family
    path.write_text(json.dumps(data, indent=4, ensure_ascii=True) + "\n", encoding="utf-8")
    print("updated")
PY
)" || state="error"
  case "$state" in
    already) show_success "Windows Terminal already uses $FONT_FAMILY\n" ;;
    updated) show_success "Windows Terminal defaults font face set to $FONT_FAMILY (restart Windows Terminal)\n" ;;
    legacy-schema | unparsable | error)
      show_warn "Could not edit settings.json ($state) — set the font face manually:\n"
      show_warn "  Windows Terminal -> Settings -> Defaults -> Appearance -> Font face: $FONT_FAMILY\n" ;;
  esac
}

if is_wsl; then
  install_wsl
elif [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; then
  install_native
else
  # Headless (SSH, CI, server): the client terminal renders the glyphs, so
  # there is nothing meaningful to install here. Not an error.
  show_warn "Headless session — install the Nerd Font on the machine running your terminal\n"
fi
