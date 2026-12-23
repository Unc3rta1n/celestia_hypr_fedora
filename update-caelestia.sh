#!/usr/bin/env bash
# Move caelestia-shell to a newer revision without breaking the running setup.
#   ./update-caelestia.sh            latest upstream main
#   ./update-caelestia.sh <rev>      a specific commit/tag
#   ./update-caelestia.sh --check    only report (no install)
#   --no-qml                         skip static QML parsing (weekly check)
# Apply the patches in a scratch worktree, compare flake.lock pins and parse changed QML.
# Never start a second shell on the user's compositor. It may take over a locked session.
# Anything failing stops here; the installed shell is untouched.
# Rollback: restore the matching installer, patch series and config from the same revision
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
INSTALL=$HERE/install-caelestia.sh
BUILD=${BUILD:-$HOME/.cache/caelestia-build}
SRC=$BUILD/shell
WT=$BUILD/shell-update

step() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
die() { printf '\033[1;31m%s\033[0m\n' "$*" >&2; exit 1; }
pin() { sed -n "s/^$1=\([0-9a-f]*\).*/\1/p" "$INSTALL"; }

check_only=false
qml_test=true
rev=origin/main
for a in "$@"; do
    case $a in
    --check) check_only=true ;;
    --no-qml) qml_test=false ;;
    -h | --help) sed -n '2,13p' "$0"; exit 0 ;;
    *) rev=$a ;;
    esac
done

[[ -d $SRC/.git ]] || die "no caelestia source in $SRC: run ./install-caelestia.sh once first"

step "fetch caelestia-shell"
git -C "$SRC" fetch -q --tags origin
old=$(pin SHELL_REF)
new=$(git -C "$SRC" rev-parse "$rev^{commit}") || die "unknown revision: $rev"
[[ $old == "$new" ]] && { echo "already at ${new:0:8}"; exit 0; }
echo "${old:0:8} -> ${new:0:8}"
git -C "$SRC" log --oneline --no-decorate --max-count=40 "$old..$new" # not | head: SIGPIPE under pipefail kills the script

step "apply local patches on ${new:0:8}"
git -C "$SRC" worktree remove --force "$WT" 2>/dev/null || rm -rf "$WT"
git -C "$SRC" worktree prune
git -C "$SRC" worktree add -q --detach "$WT" "$new"
cleanup() { git -C "$SRC" worktree remove --force "$WT" 2>/dev/null || true; }
trap cleanup EXIT
failed=()
for p in "$HERE"/patches/caelestia/*.patch; do
    if git -C "$WT" apply "$p" 2>/dev/null; then
        echo "  ok    $(basename "$p")"
    else
        echo "  FAIL  $(basename "$p")"
        failed+=("$(basename "$p")")
    fi
done
((${#failed[@]} == 0)) || die "patches need rebasing onto ${new:0:8}: ${failed[*]} (nothing installed)"

step "dependency pins (flake.lock)"
lock() { git -C "$SRC" show "$new:flake.lock" | jq -r --arg n "$1" '.nodes[$n].locked.rev // empty'; }
declare -A want=([QS_REV]=$(lock quickshell) [M3_REV]=$(lock m3shapes) [CLI_REV]=$(lock caelestia-cli) [LIB_REV]=$(lock caelestia-lib) [COLOURS_REV]=$(lock m3colours))
for k in QS_REV M3_REV CLI_REV LIB_REV COLOURS_REV; do
    [[ ${want[$k]} =~ ^[0-9a-f]{40}$ ]] || die "missing flake.lock revision for $k"
    have=$(pin "$k")
    if [[ -n ${want[$k]} && ${want[$k]} != "$have" ]]; then
        echo "  $k ${have:0:8} -> ${want[$k]:0:8}"
    else
        echo "  $k ${have:0:8} (unchanged)"
    fi
done

step "Static QML syntax check"
if ! $qml_test; then
    echo "  skipped (--no-qml)"
else
    formatter=$(command -v qmlformat || true)
    formatter=${formatter:-/usr/lib64/qt6/bin/qmlformat}
    [[ -x $formatter ]] || die "qmlformat missing. Install Qt declarative tools or use --no-qml."
    git -C "$WT" add -N -- '*.qml'
    git -C "$WT" diff --name-only --diff-filter=ACMR -z "$old" -- '*.qml' |
        while IFS= read -r -d '' file; do
            "$formatter" "$WT/$file" >/dev/null || die "QML parse failed: $file"
        done
    echo "  QML parsed without starting Quickshell"
fi

$check_only && { echo -e "\n--check: patches apply to ${new:0:8} (runtime not tested)"; exit 0; }

read -rp $'\nBump pins to '"${new:0:8}"$' and run install-caelestia.sh? [y/N] ' ans
[[ $ans == [yY]* ]] || { echo "not installed"; exit 0; }

sed -i -E "s/^SHELL_REF=[0-9a-f]+/SHELL_REF=$new/" "$INSTALL"
for k in QS_REV M3_REV CLI_REV LIB_REV COLOURS_REV; do
    [[ -n ${want[$k]} ]] && sed -i -E "s/^$k=[0-9a-f]+/$k=${want[$k]}/" "$INSTALL"
done
"$INSTALL"
echo -e "\nInstalled ${new:0:8}. Restart the shell (Super+Alt+R) and commit install-caelestia.sh."
