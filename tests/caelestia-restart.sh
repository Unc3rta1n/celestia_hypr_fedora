#!/usr/bin/env bash
# Exercise recovery with a disposable sleep process and no compositor access.
set -euo pipefail
script="$(dirname "$0")/../hypr-lua/scripts/caelestia-restart"
tmp=$(mktemp -d)
trap 'if [[ -n ${victim:-} ]]; then kill "$victim" 2>/dev/null || true; fi; rm -rf "$tmp"' EXIT
export XDG_RUNTIME_DIR="$tmp" XDG_STATE_HOME="$tmp/state" PATH="$tmp:$PATH"
unset WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE
sleep 60 &
export victim=$!
mkdir -p "$tmp/quickshell/by-id/mock" "$tmp/quickshell/by-pid"
ln -s "$tmp/quickshell/by-id/mock" "$tmp/quickshell/by-pid/$victim"
echo diagnostic >"$tmp/quickshell/by-id/mock/log.log"
cat >"$tmp/qs" <<'MOCK'
#!/usr/bin/env bash
if [[ $1 == kill ]]; then
    [[ $3 == "$victim" ]] && sleep 30
elif kill -0 "$victim" 2>/dev/null; then
    printf '[{"pid":%s,"id":"mock"}]\n' "$victim"
else
    echo 'No running instances for mock'
fi
MOCK
printf '%s\n' '#!/bin/sh' 'echo "$locked"' >"$tmp/hyprctl"
printf '%s\n' '#!/bin/sh' 'kill -0 "$victim" 2>/dev/null && exit 1' 'touch "$XDG_RUNTIME_DIR/started"' >"$tmp/caelestia"
for cmd in journalctl eu-stack; do ln -s /usr/bin/true "$tmp/$cmd"; done
chmod +x "$tmp"/{qs,hyprctl,caelestia}
if locked=true "$script"; then exit 1; fi
[[ ! -e $tmp/started ]]
kill -0 "$victim"
locked=false "$script"
wait "$victim" || [[ $? == 137 ]]
unset victim
[[ -f $tmp/started ]]
grep -qx diagnostic "$tmp"/state/caelestia/restarts/*/log.log
