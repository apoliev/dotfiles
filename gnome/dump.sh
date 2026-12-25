#!/bin/bash

set -e

DIR="$(dirname "$(readlink -f "$0")")"

# shellcheck disable=SC1091
source "$DIR/../shell/prompt_utils.sh"

# Fail early with an install hint instead of dying halfway through
require_cmds dconf:dconf-cli gsettings:libglib2.0-bin jq:jq || exit 1

SCRUB_LIST="$DIR/scrub.list"

if ! grep -qEv '^[[:space:]]*(#|$)' "$SCRUB_LIST" 2>/dev/null; then
  show_error "scrub.list is missing or has no key paths — refusing to dump"
  exit 1
fi

# Filter a raw dconf dump on stdin:
#   $1 root  — path the dump was taken from ("" for a root-relative dump)
#   $2 allow — comma-separated path prefixes to keep ("" keeps everything)
#   $3 deny  — comma-separated path prefixes to always drop
#   $4 scrub — file with exact key paths to drop (see scrub.list)
# Sections arrive as "[section/path]", keys as "key=value". Section dirs are
# rebuilt as absolute paths by prefixing the dump root, so the same scrub.list
# works for every dump file regardless of what it was taken from.
filter_dump() {
  local root="$1" allow="$2" deny="$3" scrub="$4"
  awk -v root="$root" -v allow="$allow" -v deny="$deny" -v scrub_file="$scrub" '
    BEGIN {
      m = split(allow, a, ",")
      for (i = 1; i <= m; i++) { p = a[i]; sub(/^\/|\/$/, "", p); allow_p[p] = 1 }
      m = split(deny, d, ",")
      for (i = 1; i <= m; i++) { p = d[i]; sub(/^\/|\/$/, "", p); deny_p[p] = 1 }
      while ((getline line < scrub_file) > 0) {
        gsub(/^[ \t]+|[ \t]+$/, "", line)
        if (line != "" && line !~ /^#/) scrub_p[line] = 1
      }
      close(scrub_file)
      keep = 0; dir = ""
    }
    /^\[/ {
      s = $0
      gsub(/^\[/, "", s); gsub(/\]$/, "", s)
      dir = root "/" s
      gsub(/\/+/, "/", dir)
      keep = (allow == "")
      if (!keep)
        for (p in allow_p)
          if (dir == "/" p || index(dir, "/" p "/") == 1) { keep = 1; break }
      for (p in deny_p)
        if (dir == "/" p || index(dir, "/" p "/") == 1) { keep = 0; break }
      if (keep) print
      next
    }
    keep && /=/ {
      line = $0
      key = line; sub(/=.*/, "", key)
      full = dir "/" key
      if (!(full in scrub_p)) print line
    }
  '
}

# dump <subtree-root> <allow-list> <deny-list> <outfile>
dump() {
  local root="$1" allow="$2" deny="$3" out="$4"
  local raw
  raw="$(mktemp)"
  dconf dump "$root" > "$raw"
  filter_dump "$root" "$allow" "$deny" "$SCRUB_LIST" < "$raw" > "$out"
  rm -f "$raw"
  [ -s "$out" ] || show_warn "'$out' came out empty\n"
}

prompt_txt 'Refreshing GNOME dumps from live settings...'

# Per-extension settings
dump /org/gnome/shell/extensions/ '' '' "$DIR/extensions.dconf"

# Desktop look & feel. Root-relative dump keeps full section paths, so one
# `dconf load /` restores it. Allow-list only — everything else stays out by
# construction, including /org/gnome/desktop/background (install.sh sets it
# from wallpapers/) and the remote-access / remote-desktop trees, which hold
# VNC/RDP credentials.
ALLOWED='org/gnome/desktop/app-folders,org/gnome/desktop/input-sources,org/gnome/desktop/interface,org/gnome/desktop/media-keys,org/gnome/desktop/peripherals,org/gnome/desktop/wm,org/gnome/mutter,org/gnome/shell'
dump / "$ALLOWED" 'org/gnome/shell/extensions' "$DIR/settings.dconf"

# Ptyxis (terminal) profiles — profile uuids are random but self-consistent
# inside the dump, so it can be loaded as-is on another machine
dump /org/gnome/Ptyxis/ '' '' "$DIR/ptyxis.dconf"

# extensions.list must stay in sync with the dconf key install.sh manages —
# NOT with `gnome-extensions list --enabled`, which also shows extensions the
# Ubuntu session enables on its own (snapd-*, web-search-provider, …)
live="$(gsettings get org.gnome.shell enabled-extensions |
        sed 's/^@as//' | sed "s/'/\"/g" |
        jq -r '.[] // empty' | sort)"
listed="$(awk '!/^[[:space:]]*#/ && NF {print $1}' "$DIR/extensions.list" | sort)"
if [ "$live" != "$listed" ]; then
  show_warn 'Enabled extensions differ from extensions.list — update the file:\n'
  diff --unified=0 <(printf '%s\n' "$live") <(printf '%s\n' "$listed") | sed -n '3,$s/^/    /p'
fi

show_success "Done: $(wc -l < "$DIR/extensions.dconf") + $(wc -l < "$DIR/settings.dconf") + $(wc -l < "$DIR/ptyxis.dconf") lines\n"
