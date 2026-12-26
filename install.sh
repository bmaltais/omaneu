#!/bin/bash
# Installs the neumorphism themes into ~/.config/omarchy/themes. Safe to run again: that is also how you update. It does not
# switch themes; it prints the commands that do. Needs no root.
# --files-only prints no hints (omalook uses it).
set -eu

files_only=0
for arg in "$@"; do
  case $arg in
    --files-only) files_only=1 ;;
    *) echo "usage: install.sh [--files-only]" >&2; exit 1 ;;
  esac
done

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
dest=$HOME/.config/omarchy/themes
state=${XDG_STATE_HOME:-$HOME/.local/state}/omaneu
marker=.omaneu

themes=()
for dir in "$here"/themes/*/; do
  themes+=("$(basename "$dir")")
done

# A folder with one of our names that is not ours is somebody's own theme: touch nothing.
for name in "${themes[@]}"; do
  if [[ -e $dest/$name && ! -f $dest/$name/$marker ]]; then
    echo "install: $dest/$name exists and is not an omaneu theme; not touching it." >&2
    echo "install: move or rename it, then run this again." >&2
    exit 1
  fi
done

mkdir -p "$dest"
stage=
trap '[[ -z $stage ]] || rm -rf "$stage"' EXIT
for name in "${themes[@]}"; do
  stage=$(mktemp -d "$dest/.$name.XXXXXX")
  chmod 755 "$stage"
  cp -R "$here/themes/$name/." "$stage/"
  cp "$here/lua/neumorphism.lua" "$stage/neumorphism.lua"
  echo "Installed by omaneu install.sh. Reinstalling replaces this folder; uninstall.sh removes it." >"$stage/$marker"
  rm -rf "${dest:?}/$name"
  mv "$stage" "$dest/$name"
  stage=
  echo "installed $name"
done

# Remember the theme to go back to: the active one, unless it is a neumorphism theme.
active=$(cat "$HOME/.local/state/omarchy/current/theme.name" 2>/dev/null || true)
if [[ -n $active && ! -f $dest/$active/$marker ]]; then
  mkdir -p "$state"
  echo "$active" >"$state/previous-theme"
fi

if ((files_only)); then
  exit 0
fi

echo
echo "Switch with one of:"
for name in "${themes[@]}"; do
  echo "  omarchy theme set $name"
done
echo "Raised buttons and sunk wells change your Omarchy git checkout (see README.md):"
echo "  $here/extras on depth"
if [[ -n $active && -f $dest/$active/$marker ]]; then
  echo "$active is active: run 'omarchy theme set $active' again to load this update."
fi
