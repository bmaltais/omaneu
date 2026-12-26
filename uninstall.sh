#!/bin/bash
# Turns the depth extra off, then removes the neumorphism themes. If one of them is active, switches back first to the theme that
# was active when you installed. If depth cannot be taken out cleanly or the switch fails, nothing is removed.
set -eu

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
dest=$HOME/.config/omarchy/themes
state=${XDG_STATE_HOME:-$HOME/.local/state}/omaneu
marker=.omaneu

if ! "$here/extras" off depth; then
  echo "uninstall: depth is still in your Omarchy checkout (see above). Nothing removed." >&2
  exit 1
fi

ours=()
for dir in "$dest"/*/; do
  [[ -f $dir$marker ]] && ours+=("$(basename "$dir")")
done
active=$(cat "$HOME/.local/state/omarchy/current/theme.name" 2>/dev/null || true)
for name in "${ours[@]}"; do
  [[ $name == "$active" ]] || continue
  previous=$(cat "$state/previous-theme" 2>/dev/null || true)
  if [[ -z $previous ]]; then
    echo "uninstall: $active is active and no earlier theme is recorded." >&2
    echo "uninstall: pick another theme with 'omarchy theme set', then run this again. Nothing removed." >&2
    exit 1
  fi
  if ! omarchy theme set "$previous"; then
    echo "uninstall: could not switch back to $previous. Nothing removed." >&2
    echo "uninstall: switch to another theme yourself, then run this again." >&2
    exit 1
  fi
  echo "switched back to $previous"
done

for name in "${ours[@]}"; do
  rm -rf "${dest:?}/$name"
  echo "removed $name"
done
((${#ours[@]} > 0)) || echo "uninstall: no omaneu themes in $dest"
rm -f "$state/previous-theme"
rmdir "$state" 2>/dev/null || true
