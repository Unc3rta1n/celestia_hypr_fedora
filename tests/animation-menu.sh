#!/usr/bin/env bash
# Exercise the menu against a disposable HOME without touching the compositor.
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
menu=$repo/hypr-lua/scripts/caelestia-menu.sh
export HOME
HOME=$(mktemp -d)
trap 'rm -rf -- "$HOME"' EXIT
base=$HOME/.config/hypr
mkdir -p "$base/lua" "$HOME/bin"
cp -R "$repo/hypr-lua/animations" "$base/"
export PATH="$HOME/bin:$PATH"
ln -s /usr/bin/true "$HOME/bin/hyprctl"
ln -s /usr/bin/true "$HOME/bin/notify-send"
"$menu" animations list > "$HOME/list"
for preset in "$base"/animations/*.lua; do
    name=$(basename "$preset" .lua)
    grep -Fxq -- "$name" "$HOME/list"
    "$menu" animations apply "$name"
    cmp "$preset" "$base/lua/animations.lua"
done
cp "$base/lua/animations.lua" "$base/outside.lua"
if "$menu" animations apply ../outside; then exit 1; fi
