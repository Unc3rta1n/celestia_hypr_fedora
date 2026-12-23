#!/usr/bin/env bash
# Install only the terminal palette integration. Keep unrelated user settings intact.
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
cfg=$HOME/.config/ghostty/config
mkdir -p "${cfg%/*}" "$HOME/.config/systemd/user" "$HOME/.config/hypr/scripts"
touch "$cfg" "$HOME/.zshrc"
if ! grep -Fxq 'config-file = ?caelestia-background.conf' "$cfg"; then
    printf '\nconfig-file = ?caelestia-background.conf\n' >> "$cfg"
fi

# Move the old installer snippet ahead of plugins and Fastfetch.
z=$HOME/.zshrc
snippet=$(grep -F '&& command cat ~/.local/state/caelestia/sequences.txt' "$repo/zsh/zshrc")
if ! grep -Fxq -- "$snippet" "$z"; then
    tmp=$(mktemp)
    trap 'rm -f -- "$tmp"' EXIT
    printf '%s\n\n' "$snippet" > "$tmp"
    sed '/^# caelestia: apply the current colour scheme to new terminals/d; /^\[\[ -o interactive .*caelestia\/sequences\.txt \]\] && cat ~\/.local\/state\/caelestia\/sequences\.txt$/d' "$z" >> "$tmp"
    cat "$tmp" > "$z"
fi
install -m755 "$repo/hypr-lua/scripts/caelestia-ghostty-colors" "$HOME/.config/hypr/scripts/"
cp "$repo"/systemd/caelestia-ghostty-colors.{service,path} "$HOME/.config/systemd/user/"
systemctl --user daemon-reload
systemctl --user enable --now caelestia-ghostty-colors.path
systemctl --user start caelestia-ghostty-colors.service
