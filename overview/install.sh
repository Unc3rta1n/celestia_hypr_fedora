#!/usr/bin/env bash
# Install only the standalone overview. Quickshell watches the live QML files.
set -euo pipefail
src=$(cd "$(dirname "$0")" && pwd)
dest=${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/overview
files=(config.json common services modules shell.qml)
cd "$src"
mkdir -p "$dest"
for file in "${files[@]}"; do
    if ! diff -qr "$file" "$dest/$file" >/dev/null 2>&1; then
        if [[ -n $(ls -A "$dest") ]]; then
            backups=${XDG_STATE_HOME:-$HOME/.local/state}/overview-backups
            mkdir -p "$backups"
            backup=$(mktemp -d "$backups/$(date +%Y%m%d-%H%M%S)-XXXXXX")
            cp -a "$dest/." "$backup/"
            printf 'Overview backup: %s\n' "$backup"
        fi
        cp -R "${files[@]}" "$dest/"
        break
    fi
done
