#!/usr/bin/env bash
# Exercise the lock requests without contacting logind or the compositor.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
. "$root/hypr-lua/scripts/sleep-watch"

fixture=$(mktemp -d)
trap 'rm -rf "$fixture"' EXIT
log="$fixture/log"
LOCK_SETTLE_SECONDS=0

timeout() { shift; "$@"; }
hyprctl() {
    [[ $* == locked ]]
    if [[ -e $fixture/locked ]]; then echo true; else echo false; fi
}
qs() {
    echo caelestia >>"$fixture/calls"
    case $scenario in
        normal) touch "$fixture/locked" ;;
        fallback) return 124 ;;
        unconfirmed) return 0 ;;
    esac
}
hyprlock() {
    [[ $1 == --config && -r $2 ]]
    echo hyprlock >>"$fixture/calls"
    if [[ $scenario == fallback ]]; then touch "$fixture/locked"; fi
}

scenario=normal
lock_screen
[[ $(<"$fixture/calls") == caelestia ]]
rg -q 'lock confirmed after Caelestia' "$log"

scenario=fallback
rm -f "$fixture/locked"
: >"$fixture/calls"
lock_screen
[[ $(<"$fixture/calls") == $'caelestia\nhyprlock' ]]
rg -q 'lock confirmed after hyprlock' "$log"

scenario=unconfirmed
rm -f "$fixture/locked"
: >"$fixture/calls"
if lock_screen; then
    echo "Expected a failure when neither locker establishes a lock" >&2
    exit 1
fi
[[ $(<"$fixture/calls") == $'caelestia\nhyprlock' ]]
rg -q 'compositor has not confirmed a lock' "$log"
echo 'PASS: lock confirmation, fallback on timeout, and failure without confirmation'
