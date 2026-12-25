#!/bin/bash

set -e

DIR="$(dirname "$(readlink -f "$0")")"

# shellcheck disable=SC1091
source "$DIR/../shell/prompt_utils.sh"

# Fail early with an install hint instead of dying halfway through
require_cmds dconf:dconf-cli gsettings:libglib2.0-bin gnome-shell:gnome-shell curl:curl unzip:unzip jq:jq || exit 1

EGO='https://extensions.gnome.org'
EXT_DIR="$HOME/.local/share/gnome-shell/extensions"
LIST="$DIR/extensions.list"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# Highest GNOME Shell major: "GNOME Shell 50.1" -> 50
major="$(gnome-shell --version | grep -oE '[0-9]+' | head -n1)"
prompt_txt "GNOME Shell $major — applying the dotfiles GNOME setup..."

# True when the extension is installed system-wide or in $HOME
installed() {
  [ -d "$EXT_DIR/$1" ] || [ -d "/usr/share/gnome-shell/extensions/$1" ]
}

install_apt_extension() {
  local uuid="$1" pkg="$2"
  prompt_txt "Extension $uuid: apt package '$pkg'..."
  if dpkg -s "$pkg" >/dev/null 2>&1; then
    show_success 'Already installed\n'
  elif command -v sudo >/dev/null 2>&1 && sudo -v; then
    if sudo apt install -y "$pkg"; then
      show_success "Success\n"
    else
      show_error "Failed to install '$pkg'"
    fi
  else
    # The 'packages' step of scripts/ubuntu.sh installs it too
    show_warn "Package '$pkg' is missing and there is no sudo — install it manually\n"
  fi
}

install_ego_extension() {
  local uuid="$1" pk="$2"
  prompt_txt "Extension $uuid: from extensions.gnome.org (pk $pk)..."
  local info
  info="$(curl -fsSL "$EGO/extension-info/?pk=$pk")" ||
    { show_error "Failed to query $EGO"; return 1; }

  # Download id is the per-version pk; exact shell version when supported,
  # otherwise the closest older one
  local ver_pk
  ver_pk="$(jq -r --argjson m "$major" '.shell_version_map[$m | tostring].pk // empty' <<<"$info")"
  if [ -z "$ver_pk" ]; then
    ver_pk="$(jq -r --argjson m "$major" '
      [.shell_version_map | to_entries[]
        | select(.key | test("^[0-9]+$") and (.key | tonumber <= $m))
        | .value.pk] | max // empty' <<<"$info")"
  fi
  [ -n "$ver_pk" ] ||
    { show_warn "No version compatible with GNOME Shell $major — skipped\n"; return 0; }

  local version
  version="$(jq -r --argjson v "$ver_pk" '
    [.shell_version_map | to_entries[] | select(.value.pk == $v)][0].value.version // empty' <<<"$info")"

  local url="$EGO/download-extension/${uuid}.shell-extension.zip?version_tag=${ver_pk}"
  local zip="$TMP/$uuid.shell-extension.zip"
  curl -fsSL -o "$zip" "$url" ||
    { show_error "Failed to download $url"; return 1; }

  mkdir -p "$EXT_DIR/$uuid"
  unzip -oq "$zip" -d "$EXT_DIR/$uuid" ||
    { show_error "Failed to unpack $zip"; return 1; }
  show_success "Version ${version:-?} installed\n"
}

install_github_extension() {
  local uuid="$1" repo="$2"
  prompt_txt "Extension $uuid: from github.com/$repo..."
  local json
  json="$(curl -fsSL "https://api.github.com/repos/$repo/releases/latest")" ||
    { show_error 'Failed to query GitHub releases'; return 1; }
  local asset tag
  asset="$(jq -r '[.assets[] | select(.name | endswith(".shell-extension.zip"))][0].name // empty' <<<"$json")"
  if [ -z "$asset" ]; then
    show_warn 'No *.shell-extension.zip asset in the latest release — skipped\n'
    return 0
  fi
  tag="$(jq -r '.tag_name' <<<"$json")"
  local base="https://github.com/$repo/releases/download/$tag"
  curl -fsSL -o "$TMP/$asset" "$base/$asset" ||
    { show_error "Failed to download $asset"; return 1; }
  # Verify against the sibling .sha256 asset when the release provides one
  if curl -fsSL -o "$TMP/$asset.sha256" "$base/$asset.sha256" 2>/dev/null; then
    (cd "$TMP" && sha256sum -c "$asset.sha256" >/dev/null) ||
      { show_error "$asset checksum mismatch — aborting"; return 1; }
    show_success "Checksum verified\n"
  else
    show_warn 'No checksum asset — skipping verification\n'
  fi
  mkdir -p "$EXT_DIR/$uuid"
  unzip -oq "$TMP/$asset" -d "$EXT_DIR/$uuid" ||
    { show_error "Failed to unpack $asset"; return 1; }
  show_success "Installed ($tag)\n"
}

# ---- Extensions ----------------------------------------------------------

present=()
while read -r uuid source target _; do
  case "$source" in
    apt) install_apt_extension "$uuid" "$target" ;;
    ego) install_ego_extension "$uuid" "$target" ;;
    github) install_github_extension "$uuid" "$target" ;;
    *) show_warn "Unknown source '$source' for $uuid — skipped\n" && continue ;;
  esac
  if installed "$uuid"; then
    present+=("$uuid")
  else
    show_warn "$uuid is not on disk — it will not be enabled\n"
  fi
done < <(grep -vE '^[[:space:]]*(#|$)' "$LIST")

if [ "${#present[@]}" -gt 0 ]; then
  prompt_txt 'Enabling extensions...'
  quoted=""
  printf -v quoted "'%s'," "${present[@]}"
  gsettings set org.gnome.shell enabled-extensions "[${quoted%,}]"
  show_success "Enabled ${#present[@]}\n"
fi

# ---- Settings ------------------------------------------------------------

# dconf load merges: keys absent from the dumps keep whatever is already set
load_dump() {
  local path="$1" file="$2"
  if [ ! -s "$file" ]; then
    show_warn "'$(basename "$file")' is empty — skipped\n"
    return 0
  fi
  prompt_txt "Loading $(basename "$file") into dconf..."
  if dconf load "$path" < "$file"; then
    show_success "Success\n"
  else
    show_error "Failed to load $file"
    return 1
  fi
}

command -v ptyxis >/dev/null 2>&1 ||
  show_warn 'Ptyxis not found — its settings will be loaded but unused\n'

load_dump /org/gnome/shell/extensions/ "$DIR/extensions.dconf"
load_dump / "$DIR/settings.dconf"
load_dump /org/gnome/Ptyxis/ "$DIR/ptyxis.dconf"

# ---- Wallpapers ----------------------------------------------------------

prompt_txt 'Applying wallpapers...'
shopt -s nullglob
wallpapers=("$DIR/wallpapers/"*.jpg "$DIR/wallpapers/"*.jpeg "$DIR/wallpapers/"*.png "$DIR/wallpapers/"*.webp)
shopt -u nullglob
if [ "${#wallpapers[@]}" -eq 0 ]; then
  show_warn 'Nothing in gnome/wallpapers — keeping the current ones\n'
else
  if [ "${#wallpapers[@]}" -gt 1 ]; then
    show_warn 'Several wallpapers found — using the first one\n'
  fi
  dest="$HOME/.local/share/backgrounds/$(basename "${wallpapers[0]}")"
  mkdir -p "${dest%/*}"
  cp -f "${wallpapers[0]}" "$dest"
  gsettings set org.gnome.desktop.background picture-uri "file://$dest"
  gsettings set org.gnome.desktop.background picture-uri-dark "file://$dest"
  show_success "Applied $(basename "$dest") for both light and dark modes\n"
fi

# New extension code is only loaded by a fresh shell
show_success 'Done — log out and back in (X11: Alt+F2, type r, Enter) to load the extensions\n'
