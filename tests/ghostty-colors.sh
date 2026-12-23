#!/usr/bin/env bash
# Check startup order and palette updates without signalling a live terminal.
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
sandbox=$(mktemp -d)
trap 'rm -rf -- "$sandbox"' EXIT
export HOME=$sandbox PATH="$sandbox/bin:$PATH"
mkdir -p "$HOME/bin" "$HOME/.local/state/caelestia"
ln -s /usr/bin/true "$HOME/bin/systemctl"
ln -s /usr/bin/false "$HOME/bin/pkill"
cat > "$HOME/.zshrc" <<'ZSH'
fastfetch
[[ -o interactive && -r ~/.local/state/caelestia/sequences.txt ]] && cat ~/.local/state/caelestia/sequences.txt
ZSH
for pass in 1 2; do "$repo/zsh/setup-colors.sh"; done
[[ $(grep -c sequences.txt "$HOME/.zshrc") == 1 ]]
[[ $(head -1 "$HOME/.zshrc") == *sequences.txt* ]]
[[ $(grep -c '^config-file' "$HOME/.config/ghostty/config") == 1 ]]
scheme=$HOME/.local/state/caelestia/scheme.json
out=$HOME/.config/ghostty/caelestia-background.conf
sync=$HOME/.config/hypr/scripts/caelestia-ghostty-colors
for color in 0d0e12 aabbcc; do
    printf '{"colours":{"background":"%s"}}\n' "$color" > "$scheme"
    "$sync"
    grep -Fxq "background = #$color" "$out"
done
echo '{}' > "$scheme"
if "$sync"; then exit 1; fi
grep -Fxq 'background = #aabbcc' "$out"
