#!/usr/bin/env bash
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp XDG_CONFIG_HOME=$tmp/.config
dir=$XDG_CONFIG_HOME/caelestia
migrate=$repo/caelestia/migrate-config.sh
"$migrate"
jq -e '.theme.targets.terminal and (.theme.targets.qt == false) and .paths.wallpapersDir == "~/Pictures/wallpapers"' "$dir/config.json" >/dev/null
mv "$dir/config.json" "$tmp/defaults"
echo '{"paths":{"wallpaperDir":"~/My Pictures"}}' >"$dir/shell.json"
echo '{"theme":{"enableTerm":false,"enableQt":true,"iconTheme":"Custom","postHook":"custom"}}' >"$dir/cli.json"
"$migrate"
jq -e '.paths.wallpapersDir == "~/My Pictures" and .theme.targets.qt and (.theme.targets.terminal == false)
       and .theme.iconTheme == "Custom" and .theme.postHook == "custom" and (.theme | has("enableQt") | not)' "$dir/config.json" >/dev/null
cp "$dir/config.json" "$tmp/expected"
echo 'bad json' > "$dir/cli.json"
"$migrate"
cmp "$tmp/expected" "$dir/config.json"
rm "$dir/config.json"
if "$migrate" 2>/dev/null; then exit 1; fi
[[ ! -e $dir/config.json ]]
