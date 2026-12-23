#!/usr/bin/env bash
# Build & install caelestia-shell + deps on Fedora 44.
# Everything is pinned; quickshell/m3shapes/lib/cli follow caelestia-shell's flake.lock.
# Move to a newer caelestia with ./update-caelestia.sh (checks patches first), not by editing refs.
set -euo pipefail

QS_REV=9b0f339b19057f4731bf3b48293307d7ef241671       # quickshell
M3_REV=32ad9ce328bb77ed349b40a3be10ee9ea610b8ab       # qt6-m3shapes
CLI_REV=979a5e79299cbd4144f59435c1754093f85f9a8b      # caelestia-cli
LIB_REV=4b30efa6a40e8e3268d3980a992ffa9aae1a880e      # caelestia-lib
COLOURS_REV=f38b9185357d22bd1b63e7dd14c0c044c268c4cd  # m3colours
FTXUI_REV=f921fad208912747c17d129a8ef75ec7624b6eec    # FTXUI v7.0.3
SHELL_REF=ebe500dd4262158962ddde541511141b3214d284    # caelestia-shell (bump with ./update-caelestia.sh)

case ${1:-} in
    --check-patches) check_only=true ;;
    "") check_only=false ;;
    *) echo "Usage: $0 [--check-patches]" >&2; exit 2 ;;
esac
(( $# <= 1 )) || exit 2
for tool in git jq; do
    command -v "$tool" >/dev/null || { echo "Missing $tool. Run sudo dnf install git jq first." >&2; exit 1; }
done
HERE=$(cd "$(dirname "$0")" && pwd)
BUILD=$(realpath -m "${BUILD:-$HOME/.cache/caelestia-build}")
mkdir -p "$BUILD"

# finished steps leave a stamp; rerun skips them (rm $BUILD/*.done to force)
done_or() { [[ -e $BUILD/$1.done ]] && { printf '\n\033[1;32m==> %s already built, skipping\033[0m\n' "$1"; return 0; }; return 1; }
mark() { touch "$BUILD/$1.done"; }

step() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }

clone() { # url dir rev
    if [[ ! -d $2/.git ]]; then git clone "$1" "$2"; fi
    git -C "$2" fetch --tags origin
    git -C "$2" checkout -q "$3"
}

# Fail before the first privileged command. Never modify the running source during a check.
SRC=$BUILD/shell
[[ -d $SRC/.git ]] || git clone https://github.com/caelestia-dots/shell "$SRC"
git -C "$SRC" cat-file -e "$SHELL_REF^{commit}" 2>/dev/null || git -C "$SRC" fetch --tags origin
STAGE=$(mktemp -d "$BUILD/shell-patched.XXXXXXXX")
cleanup() { git -C "$SRC" worktree remove --force "$STAGE" || rmdir "$STAGE"; }
git -C "$SRC" worktree add -q --detach "$STAGE" "$SHELL_REF"
trap cleanup EXIT
for p in "$HERE"/patches/caelestia/*.patch; do
    echo "applying ${p##*/}"
    git -C "$STAGE" apply "$p"
done
for pair in "quickshell:$QS_REV" "m3shapes:$M3_REV" "caelestia-lib:$LIB_REV" \
            "m3colours:$COLOURS_REV" "caelestia-cli:$CLI_REV"; do
    [[ $(jq -er --arg key "${pair%:*}" '.nodes[$key].locked.rev' "$STAGE/flake.lock") == "${pair#*:}" ]] || {
        echo "Pin mismatch: ${pair%:*} in flake.lock" >&2
        exit 1
    }
done
if $check_only; then
    step "All patches applied and dependency pins match ${SHELL_REF:0:8}"
    exit 0
fi

step "dnf: build + runtime deps"
# screen recorder used by `caelestia record` / utilities panel (not in Fedora or RPM Fusion)
sudo dnf copr enable -y lezetho/gpu-screen-recorder
# Fedora's libva-intel-media-driver has H.264/HEVC encode stripped -> recorder fails; RPM Fusion has the full one
if lspci | grep -qi 'VGA.*Intel' && rpm -q libva-intel-media-driver >/dev/null 2>&1; then
    sudo dnf swap -y libva-intel-media-driver intel-media-driver --allowerasing
fi
sudo dnf install -y \
    rsync jq psmisc cargo gcc-c++ cmake ninja-build meson pkgconf-pkg-config git autoconf-archive \
    qt6-qtbase-devel qt6-qtbase-private-devel qt6-qtdeclarative-devel qt6-qtshadertools-devel \
    qt6-qtwayland-devel qt6-qtsvg-devel qt6-qtmultimedia-devel qt6-qtimageformats qt6-qt5compat \
    spirv-tools cli11-devel wayland-devel wayland-protocols-devel libdrm-devel mesa-libgbm-devel \
    jemalloc-devel pam-devel polkit-devel glib2-devel pipewire-devel libxcb-devel \
    tomlplusplus-devel 'pkgconfig(libavcodec)' 'pkgconfig(libavformat)' 'pkgconfig(libavutil)' 'pkgconfig(libswscale)' \
    xdg-utils aubio-devel libqalculate-devel fftw-devel iniparser-devel \
    fish fuzzel grim slurp wl-clipboard cliphist libnotify dconf trash-cli \
    ddcutil brightnessctl lm_sensors lm_sensors-devel NetworkManager \
    google-rubik-fonts cascadia-code-nf-fonts cascadia-mono-nf-fonts \
    gtk3-devel cairo-devel pango-devel \
    python3-pillow python3-pip python3-devel python3-dbus python3-gobject \
    gpu-screen-recorder tesseract tesseract-langpack-rus tesseract-langpack-eng zbar adw-gtk3-theme udiskie

step "wl-clip-persist (cargo; not packaged for Fedora)"
command -v wl-clip-persist >/dev/null || [[ -x $HOME/.cargo/bin/wl-clip-persist ]] || cargo install --locked --git https://github.com/Linus789/wl-clip-persist --tag v0.5.0

step "libcava (LukashonakV/cava)"
if ! done_or libcava; then
clone https://github.com/LukashonakV/cava "$BUILD/libcava" master
meson setup --reconfigure --prefix=/usr -Dcava_font=false "$BUILD/libcava/build" "$BUILD/libcava" \
    || meson setup --reconfigure --prefix=/usr "$BUILD/libcava/build" "$BUILD/libcava"
meson compile -C "$BUILD/libcava/build"
sudo meson install -C "$BUILD/libcava/build"
sudo ldconfig
mark libcava
fi

# Quickshell uses Qt private headers and must be rebuilt even on patch-level Qt updates.
QT_VERSION=$(pkg-config --modversion Qt6Core)
step "quickshell @ ${QS_REV:0:8}"
if ! done_or "quickshell-${QS_REV:0:8}-qt$QT_VERSION"; then
clone https://git.outfoxxed.me/quickshell/quickshell "$BUILD/quickshell" "$QS_REV"
cmake -S "$BUILD/quickshell" -B "$BUILD/quickshell/build" -G Ninja \
    -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_INSTALL_PREFIX=/usr \
    -DCRASH_HANDLER=OFF -DDISTRIBUTOR="fedora-local"
cmake --build "$BUILD/quickshell/build"
sudo cmake --install "$BUILD/quickshell/build"
mark "quickshell-${QS_REV:0:8}-qt$QT_VERSION"
fi

step "qt6-m3shapes @ ${M3_REV:0:8}"
if ! done_or "m3shapes-${M3_REV:0:8}"; then
clone https://github.com/soramanew/m3shapes "$BUILD/m3shapes" "$M3_REV"
cmake -S "$BUILD/m3shapes" -B "$BUILD/m3shapes/build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DINSTALL_QMLDIR=lib64/qt6/qml
cmake --build "$BUILD/m3shapes/build"
sudo cmake --install "$BUILD/m3shapes/build"
# pinned m3shapes defaulted INSTALL_QMLDIR to "usr/lib/qt6/qml" -> stray /usr/usr from first run
[[ -d /usr/usr/lib/qt6/qml/M3Shapes ]] && sudo rm -rf /usr/usr/lib/qt6/qml/M3Shapes && sudo rmdir -p --ignore-fail-on-non-empty /usr/usr/lib/qt6/qml 2>/dev/null || true
mark "m3shapes-${M3_REV:0:8}"
fi

step "FTXUI @ ${FTXUI_REV:0:8} (private static build for CLI)"
FT_PREFIX=$BUILD/ftxui-prefix-$FTXUI_REV
clone https://github.com/ArthurSonzogni/FTXUI.git "$BUILD/ftxui" "$FTXUI_REV"
cmake -S "$BUILD/ftxui" -B "$BUILD/ftxui/build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$FT_PREFIX" -DBUILD_SHARED_LIBS=OFF
cmake --build "$BUILD/ftxui/build"
cmake --install "$BUILD/ftxui/build"

step "caelestia-lib @ ${LIB_REV:0:8}"
clone https://github.com/soramanew/m3colours.git "$BUILD/m3colours" "$COLOURS_REV"
clone https://github.com/caelestia-dots/lib.git "$BUILD/lib" "$LIB_REV"
common=(-G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
        -DCMAKE_INSTALL_LIBDIR=lib64 -DDISTRIBUTOR=fedora-local)
cmake -S "$BUILD/lib" -B "$BUILD/lib/build" "${common[@]}" \
    -DINSTALL_SUDOERS=OFF -DFETCHCONTENT_SOURCE_DIR_M3COLOURS="$BUILD/m3colours" -DINSTALL_QMLDIR=lib64/qt6/qml
cmake --build "$BUILD/lib/build"
sudo cmake --install "$BUILD/lib/build"
sudo ldconfig

step "caelestia-cli @ ${CLI_REV:0:8}"
clone https://github.com/caelestia-dots/cli.git "$BUILD/cli" "$CLI_REV"
cmake -S "$BUILD/cli" -B "$BUILD/cli/build" "${common[@]}" -DCMAKE_PREFIX_PATH="$FT_PREFIX"
cmake --build "$BUILD/cli/build"

step "caelestia-shell @ ${SHELL_REF:0:8}"
# Keep the persistent source tree for incremental builds. Only sync after preflight.
rsync -rlpc --delete --exclude=/.git --exclude=/build "$STAGE/" "$SRC/"
git -C "$SRC" reset -q "$SHELL_REF"
cmake -S "$SRC" -B "$SRC/build" "${common[@]}" \
    -DINSTALL_QMLDIR=lib64/qt6/qml -DINSTALL_QSCONFDIR=/etc/xdg/quickshell/caelestia
cmake --build "$SRC/build"
sudo cmake --install "$BUILD/cli/build"
# CMake install leaves deleted QML singletons behind. They shadow the new C++ types.
shell_dir=/etc/xdg/quickshell/caelestia
if [[ -f $shell_dir/services/Recorder.qml || -f $shell_dir/services/Wallpapers.qml ]]; then
    sudo mkdir -p /var/backups
    backup=$(sudo mktemp -d /var/backups/caelestia-XXXXXXXX)
    echo "Backing up the previous shell in $backup"
    sudo mv -- "$shell_dir" "$backup/shell"
    if ! sudo cmake --install "$SRC/build"; then
        if [[ -e $shell_dir ]]; then sudo mv -- "$shell_dir" "$backup/incomplete"; fi
        sudo mv -- "$backup/shell" "$shell_dir"
        exit 1
    fi
else
    sudo cmake --install "$SRC/build"
fi
sudo install -Dm644 "$BUILD/lib/src/theme/data/qt.colors" /usr/share/caelestia/qt.colors

# Keep the old uv environment for rollback, but do not let its launcher shadow /usr/bin.
legacy=$HOME/.local/bin/caelestia
if [[ -L $legacy && $(readlink -f "$legacy") == */uv/tools/caelestia/bin/caelestia ]]; then
    mv -- "$legacy" "$legacy.uv-$(date +%Y%m%d-%H%M%S)"
fi
hash -r
if [[ ! $(command -v caelestia) -ef /usr/bin/caelestia ]]; then
    echo "Another CLI shadows /usr/bin/caelestia: $(command -v caelestia)" >&2
    exit 1
fi
"$HERE/caelestia/migrate-config.sh"

step "screen OCR (RapidOCR venv for scripts/screen-ocr, used by the area picker's OCR mode)"
# tesseract misread small light-on-dark screen text ("https://www" -> "nttp:/Avww"); ~360 MB, no sudo
OCR_VENV=${XDG_DATA_HOME:-$HOME/.local/share}/screen-ocr/venv
OCR_PKGS=(rapidocr==3.10.0 onnxruntime==1.31.0)
OCR_DONE=$OCR_VENV/.done-$(IFS=_; echo "${OCR_PKGS[*]}")
if [[ -e $OCR_DONE ]]; then
    printf '\033[1;32m==> screen-ocr venv up to date, skipping\033[0m\n'
else
    uv venv -q --clear --python 3.13 "$OCR_VENV"
    VIRTUAL_ENV=$OCR_VENV uv pip install -q "${OCR_PKGS[@]}"
    # models are downloaded on first use: run once on a generated image so the first OCR is not slow
    "$OCR_VENV/bin/python" -I -c '
import sys, tempfile, cv2, numpy as np
img = np.full((60, 400, 3), 255, np.uint8)
cv2.putText(img, "Test 123 OCR", (10, 40), cv2.FONT_HERSHEY_SIMPLEX, 1, (0, 0, 0), 2)
f = tempfile.NamedTemporaryFile(suffix=".png", delete=False).name
cv2.imwrite(f, img)
print(f)' | xargs -I{} sh -c '"$1" "$2" && rm -f "$2"' sh "$(realpath "$(dirname "$0")")/hypr-lua/scripts/screen-ocr" {}
    touch "$OCR_DONE"
fi

step "swappy (patched: shortcuts work on non-latin layouts) -> ~/.local/bin"
if ! done_or swappy; then
clone https://github.com/jtheoof/swappy "$BUILD/swappy" v1.5.1
git -C "$BUILD/swappy" reset -q --hard
git -C "$BUILD/swappy" clean -fdq -e build
git -C "$BUILD/swappy" apply "$(realpath "$(dirname "$0")")/patches/swappy/0001-layout-independent-shortcuts.patch"
meson setup --reconfigure --prefix="$HOME/.local" --buildtype=release "$BUILD/swappy/build" "$BUILD/swappy"
meson compile -C "$BUILD/swappy/build"
meson install -C "$BUILD/swappy/build"
mark swappy
fi

step "Material Symbols Rounded font"
FONT_DIR=$HOME/.local/share/fonts/material-symbols
mkdir -p "$FONT_DIR"
# downloaded once (rm the .ttf to refresh); .part keeps a broken download from counting as done
if [[ -s $FONT_DIR/MaterialSymbolsRounded.ttf ]]; then
    printf '\033[1;32m==> font already installed, skipping\033[0m\n'
else
    curl -fL -o "$FONT_DIR/MaterialSymbolsRounded.ttf.part" \
        "https://github.com/google/material-design-icons/raw/master/variablefont/MaterialSymbolsRounded%5BFILL,GRAD,opsz,wght%5D.ttf"
    mv "$FONT_DIR/MaterialSymbolsRounded.ttf.part" "$FONT_DIR/MaterialSymbolsRounded.ttf"
    fc-cache -f "$FONT_DIR"
fi


step "done — deploy the matching Hyprland files with ./deploy-lua.sh before restarting"
command -v qs caelestia
