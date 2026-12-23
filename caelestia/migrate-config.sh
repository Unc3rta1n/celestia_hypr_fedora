#!/usr/bin/env bash
# Seed lib's shared configuration without replacing user-owned files.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
dir=${XDG_CONFIG_HOME:-$HOME/.config}/caelestia
mkdir -p "$dir"
[[ ! -e $dir/config.json ]] || exit 0
legacy=$dir/cli.json
shell=$dir/shell.json
[[ -f $legacy ]] || legacy=/dev/null
[[ -f $shell ]] || shell=/dev/null

tmp=$(mktemp "$dir/.config.json.XXXXXXXX")
trap 'rm -f "$tmp"' EXIT
jq -e --slurpfile legacy "$legacy" --slurpfile shell "$shell" '
    ($legacy[0].theme // {}) as $theme |
    .paths.wallpapersDir = ($shell[0].paths.wallpaperDir // .paths.wallpapersDir) |
    .theme *= ($theme | with_entries(select(.key | startswith("enable") | not))) |
    .theme.targets *= ($theme | with_entries(
        select(.key | startswith("enable")) |
        .key |= (ltrimstr("enable") | ascii_downcase | if . == "term" then "terminal" else . end)
    ))
' "$here/config.json" > "$tmp"
ln "$tmp" "$dir/config.json"
