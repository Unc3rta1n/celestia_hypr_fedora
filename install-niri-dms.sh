#!/usr/bin/env bash
# Run as the desktop user. Keep the existing SDDM greeter for session selection.
set -euo pipefail
cd -- "$(dirname -- "$0")"
if (( EUID == 0 )); then
    echo "Run without sudo. Only package and SDDM changes use sudo." >&2
    exit 1
fi

config=${XDG_CONFIG_HOME:-"$HOME/.config"}
install_config() {
    local source=$1 destination=$2
    if [[ -e $destination || -L $destination ]]; then
        if ! cmp -s "$source" "$destination"; then
            echo "Refusing to overwrite $destination. Compare it with $source." >&2
            exit 1
        fi
        return
    fi
    install -Dm644 "$source" "$destination"
}

install_config niri/split "$config/niri/split"
install_config niri/capture "$config/niri/capture"
install_config niri/record "$config/niri/record"
for file in niri/SessionExtras/*; do
    install_config "$file" "$config/dms/plugins/SessionExtras/${file##*/}"
done
if [[ ! -e $config/dms/plugin_settings.json ]]; then
    install_config niri/plugin_settings.json "$config/dms/plugin_settings.json"
fi
install_config niri/config.kdl "$config/niri/config.kdl"
install_config niri/niri-portals.conf "$config/xdg-desktop-portal/niri-portals.conf"
if [[ ! -e $config/dms/settings.json ]]; then
    install_config niri/dms-defaults.json "$config/dms/settings.json"
fi

for project in dux-repo dms; do
    if [[ ! -f /etc/yum.repos.d/_copr:copr.fedorainfracloud.org:duxlabs:$project.repo ]]; then
        sudo dnf copr enable "duxlabs/$project"
    fi
done
sudo dnf install niri xwayland-satellite dms dux-qt-runtime jq playerctl fuzzel \
    xdg-desktop-portal-gnome xdg-desktop-portal-gtk
niri validate -c "$config/niri/config.kdl"
for path in /usr/bin/{dms,niri-session} /usr/share/wayland-sessions/{niri,hyprland}.desktop; do
    [[ -r $path ]] || { echo "Missing $path" >&2; exit 1; }
done

# Override hyprland.conf at boot and after logout. Accept the previous drop-in.
override=/etc/sddm.conf.d/zz-niri-session.conf
if [[ -L $override ]] || { [[ -e $override ]] &&
    ! cmp -s niri/zz-niri-session.conf "$override" &&
    ! printf '[Autologin]\nRelogin=false\n' | cmp -s - "$override"; }; then
    echo "Conflicting $override" >&2
    exit 1
fi
if ! cmp -s niri/zz-niri-session.conf "$override"; then
    sudo install -Dm644 niri/zz-niri-session.conf "$override"
fi
echo "Reboot and select Niri or Hyprland in SDDM."
