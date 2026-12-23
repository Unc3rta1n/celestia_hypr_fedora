# Hyprland (Lua) + caelestia-shell on Fedora 44

KoolDots hyprlang config migrated to Hyprland Lua; waybar/rofi/wofi/swaync/wlogout/swww
replaced by a locally patched [caelestia-shell](https://github.com/caelestia-dots/shell).

## Parallel Niri session

Run `./install-niri-dms.sh` as the desktop user after setting up Hyprland.
Choose Niri or Hyprland in SDDM. Only Niri starts DMS. The installer preserves
existing DMS settings and refuses to replace modified Niri files. For an existing
bar, enable **CMF Buds & Telegram** in DMS and add its widget manually.
The plugin shares the CMF reader from `~/.config/hypr/scripts` across monitors.
It drops KDE Connect notifications titled Telegram only while Telegram Desktop
has an open window. SSH and capture actions reuse the deployed Hyprland helpers.

Workspaces 1–3 belong to DP-1, 4 to eDP-1 and 5 to HDMI-A-1. Super+S and
Super+Alt+S split with the right or left column. Super+wheel changes columns.
Super+Ctrl+R records a portal source with system audio. Super+Alt+R selects a
silent region (requires GPU Screen Recorder with working KMS capture).
Either shortcut stops the recording. Super+Ctrl+Shift+R pauses or resumes.
Super+Alt+V opens `~/Videos/Recordings`. Recording requires
`gpu-screen-recorder` and `gsr-cli`.

## Fresh machine

The preflight needs Git and jq. Install them first with `sudo dnf install git jq`.
The OCR environment uses uv and Python 3.13. The shell targets Hyprland 0.57.

```bash
./install-caelestia.sh   # deps (dnf + COPR), builds Quickshell, m3shapes, libcava, lib, CLI, patched shell and Swappy
./deploy-lua.sh          # Lua config -> ~/.config/hypr (verify-config first), caelestia json, KDE/VS Code theming
./setup-desktop.sh       # ghostty/zsh, cursor, Dolphin, menus, overview (idempotent)
```

Then log out/in.

Fresh installs use `Caelestia - Smooth` (120 ms window movement).
`deploy-lua.sh` updates all presets, including Eco, Floating, Smooth and Snappy,
and preserves the active `~/.config/hypr/lua/animations.lua` on subsequent runs.

Dolphin uses the `plasma-integration` Qt platform theme and Fusion style so its
colours follow Caelestia independently of the global qt6ct/Kvantum settings.
Install it with `sudo dnf install --setopt=install_weak_deps=False plasma-integration`.

Other Qt apps use generated qt5ct/qt6ct palettes and a Kvantum theme. The
`caelestia-qt-colors.path` unit regenerates them when the wallpaper scheme changes;
restart Qt apps to pick up changes. The generator requires the existing
`catppuccin-mocha-blue` and `catppuccin-latte-blue` Kvantum themes under
`~/.config/Kvantum/`; the originals are left untouched. Select those themes and
the Catppuccin palette in qt5ct/qt6ct to revert.

### Hyprland crash logs

`scripts/hyprland-log` copies each session's runtime log into the persistent system
journal, which rotates logs within journald's disk limits. The follower runs outside
Hyprland and exits after its compositor process dies; each restart gets a new follower.
After a crash or reboot: `journalctl -b -1 -t hyprland-log` (omit `-b -1` for this boot).
This requires persistent journald storage, enabled on this machine. Safe Mode skips
the user config, so its own log follower starts only after the config is loaded.
Integration check (inside a user systemd session): `bash tests/hyprland-log.sh`.

### Caelestia recovery

Super+Alt+R saves the last ten restart snapshots under `$XDG_STATE_HOME/caelestia/restarts`
(default `~/.local/state/caelestia/restarts`). Each snapshot can contain private application data.
Read the binary log with `qs log /path/to/log.qslog`. The shortcut allows two seconds for
normal shutdown, then tries `eu-stack` if available before killing the same instance.
It refuses to restart while locked or when lock status is unavailable.

### Firefox

`caelestia-pywalfox.path` renders the scheme into `~/.cache/wal/colors.json` and runs `pywalfox update`.
One-time setup:

```bash
uv tool install pywalfox
sudo ~/.local/bin/pywalfox install --global
# Fedora's Firefox reads system manifests only from lib64; user hosts only from ~/.mozilla (not ~/.config/mozilla)
sudo mv /usr/lib/mozilla/native-messaging-hosts/pywalfox.json /usr/lib64/mozilla/native-messaging-hosts/
```

Then install the [Pywalfox](https://addons.mozilla.org/firefox/addon/pywalfox/) extension and press "Fetch Pywal colors".
Dark/light mode in the extension is switched together with the caelestia mode.

### Telegram Desktop

`deploy-lua.sh` installs `caelestia-telegram-theme.path` and generates `~/.local/state/caelestia/telegram.tdesktop-palette`
from the applied Caelestia scheme, including a solid chat wallpaper in the scheme's `surface` color.
After the first scheme has been applied, open Telegram Desktop Settings,
type `loadcolors`, choose that palette file (`Ctrl+L` in the file picker), and click **Keep changes**.
Telegram reloads the local palette when it changes. To keep Caelestia in control of light and dark colors,
turn off Telegram's separate automatic night mode if it is enabled.

The shared Caelestia `theme.postHook` reapplies a GTK4 workaround for
[WebKitGTK bug 329871](https://bugs.webkit.org/show_bug.cgi?id=329871), which can prevent Mini App windows
from appearing on Wayland. The default hook is in `caelestia/config.json`. Keep any existing hooks when merging settings.

## Updating caelestia

The current patch base is [ebe500dd](https://github.com/caelestia-dots/shell/commit/ebe500dd4262158962ddde541511141b3214d284).
The installer checks Quickshell, m3shapes, m3colours, lib and CLI revisions against the shell's `flake.lock`.
FTXUI 7.0.3 is built privately for the C++ CLI. Quickshell build stamps include the Qt version.

```bash
./install-caelestia.sh --check-patches  # fresh worktree, no sudo or installation
./update-caelestia.sh --check             # compare with upstream and parse QML offline
./update-caelestia.sh                   # ask before bumping pins and installing
```

The updater never starts another shell. A second Caelestia instance on the same compositor
can reclaim a locked session and leave Hyprland without a lock surface when it exits.
Use a separate compositor session for runtime checks. `--no-qml` skips the static parser.

### Upgrade from the Python CLI

1. Run `./install-caelestia.sh`. The installer backs up the old QML tree under
   `/var/backups/caelestia-*` when it contains obsolete singletons. It preserves the uv tool and
   renames its launcher to `~/.local/bin/caelestia.uv-*` so the shell uses `/usr/bin/caelestia`.
   No passwordless theme helpers are enabled.
2. Run `./deploy-lua.sh` before restarting. It deploys the new CLI commands and KDE template reader.
   Both scripts seed `~/.config/caelestia/config.json` only if absent, importing legacy
   `theme.enable*` switches, icon theme, hook and `paths.wallpaperDir` from the local JSON files.
   Existing JSON files remain untouched. Edit `paths.wallpapersDir` and `theme.targets` in the shared config.
3. Reload Hyprland and restart Caelestia with Super+Alt+R. The first launch can regenerate the old
   palette from the current wallpaper. For rollback, restore a matching installer, patch set, CLI,
   Hyprland commands and configuration together.

## Layout

| Path | What |
|---|---|
| `hypr-lua/` | source of `~/.config/hypr/{hyprland.lua,lua,scripts,UserScripts,animations}` |
| `overview/` | standalone [quickshell-overview](https://github.com/Shanu-Kumawat/quickshell-overview/tree/47f0d402822b26805ed0ecea4a770c38c537b728) runtime fork, installed by `./overview/install.sh` |
| `hypr/` | original KoolDots config (converter input, reference; obsolete scripts removed) |
| `patches/caelestia/` | shell patches, applied in order on every `install-caelestia.sh` run |
| `patches/swappy/` | Ctrl+Z & co. on non-latin layouts |
| `caelestia/` | `~/.config/caelestia/{shell,config}.json` (copied only if missing) |
| `systemd/` | `caelestia-kde-colors.path`: KDE apps follow the caelestia scheme; `caelestia-pywalfox.path`: Firefox follows it via Pywalfox (see below); `10-lid-suspend.conf`: lid suspends even with external monitors; `cpu-power-limit.service`: CPU PL1 45 W / PL2 65 W at boot and after resume (shared cooler, the CPU throttled at 97-100 °C in games) (both installed by `setup-desktop.sh`) |
| `vscode/` | caelestia's VS Code extension (theme "Caelestia") |
| `dnf/` | `snapper.actions`: snapper pre/post snapshots around dnf5 transactions (installed by `setup-desktop.sh`, needs `libdnf5-plugin-actions`) |
| `zsh/` | shell setup copies: `zshrc` -> `~/.zshrc`, `extras.zsh` + `cheatsheet.txt` -> `~/.config/zsh/`, `starship.toml` -> `~/.config/`, `atuin-config.toml` -> `~/.config/atuin/config.toml`, `fastfetch-config-mini.jsonc` -> `~/.config/fastfetch/config-mini.jsonc`, `ssh-askpass-keyring` and `ssh-add-server` -> `~/.local/bin/` (ssh passwords from GNOME Keyring, asks on the tty when a host is missing) (see below) |

## Patches

The previous 68 incremental patches are grouped by feature. Each file applies once in numeric order.

| Patch | Local changes |
|---|---|
| 0001 | Separate suspend and hibernate actions, portrait lock layout, keyboard layout, PAM fallback and GNOME Keyring unlock. |
| 0002 | Screen disconnect guards for drawers, popouts, brightness and window geometry. |
| 0003 | Weather, media, recording, microphone/camera and NVIDIA entries. Compact workspaces, Nerd Font glyphs and icon-only active window below 120 px. The GPU is polled only while runtime-active. |
| 0004 | Tray checkboxes, safe pointer movement, popout masks, network settings, media controls, battery banner suppression and compact CMF left/right/case battery readings. |
| 0005 | Player selection, sticky high-resolution Yandex covers and fallback lyrics. One compact 1.75 s toast after 200 ms, progressive cover updates, suppression for Telegram and YouTube Shorts, focused-screen toasts and a 1 s keyboard layout toast. |
| 0006 | Focused-screen notifications, sender focus, hide button, millisecond timeouts and expiry line, plain previews, HTML conversion and Telegram duplicate filtering. |
| 0007 | Prefilled launcher, random initial wallpaper and 250 ms preview delay. Set `launcher.wallpaperPreview` to `false` in `shell.json` to preview thumbnails only. |
| 0008 | Native frozen region selection, drag threshold, cursor handling, shared export guard, retry, OCR and QR. Screenshots go to the clipboard and `~/Pictures/Screenshots` with a 5 s Swappy action. |
| 0009 | Existing screenshot, OCR, QR, recorder and launcher shortcuts exposed through the new IPC handlers. |
| 0010 | Compact idle and recorder cards, collapsible recording history and night light synchronized with Hyprsunset. |
| 0011 | SSH manager, clipboard with image previews and delete confirmation, grouped key hints and searchable quick menus. |
| 0012 | Monday-first dashboard calendar. |
| 0013 | Super+Shift+A previews window opening, workspace switching and closing using the selected Lua preset’s literal timings, styles and Bézier curves. Hover or use arrows to preview, click or press Enter to apply. |
| 0014 | Switch all keyboards to the English layout when locking the session. |

Ctrl+U, session lock recovery and recording start time now come from upstream. The new C++ notification
store replaces the old QML history and popup lifetime logic. The old cover polling timer is gone.

CMF Buds Pro 2 use `hypr-lua/scripts/cmf-battery.py --watch` while the popout is open. The read-only
RFCOMM query repeats every 30 s and also receives battery updates. Missing readings show “—”.
Requires python3-dbus and python3-gobject. [Protocol reference](https://github.com/JScoder4005/cmf-control).

Outside the shell: `lua/workspace_home.lua` moves workspaces back to their monitor (rules from
`workspaces.lua`) when it is plugged in again; `lua/screenshare_dnd.lua` turns on do-not-disturb while the
screen is shared (after 2 s, so screenshots don't trigger it) and back off afterwards; `caelestia-upstream-check.timer` checks weekly whether
upstream moved and the patches still apply (`update-caelestia.sh --check --no-qml`) and notifies.

## Keys

Super+N and the Caelestia night light tile turn the filter off until explicitly enabled again, including across reboots. Turning it on applies the night temperature immediately and resumes the solar schedule at the next sunrise or sunset. The persistent off flag lives at `$XDG_STATE_HOME/hypr/nightlight-disabled` (default `~/.local/state/hypr/nightlight-disabled`).

Super+A or a four-finger swipe up opens the standalone overview. Drag windows between tiles, middle-click to close, or navigate with arrows and digits (0 selects workspace 10). Click the search field or press Ctrl+F or / to find a window by title or application. Use Up/Down and Enter to focus it, Esc to return to the grid. The special strip appears only for populated special workspaces.

Edit `overview/config.json` and QML in this repository. Run `./overview/install.sh` to update only the overview. It backs up changed installations under `$XDG_STATE_HOME/overview-backups` (default `~/.local/state/overview-backups`) before copying files. The palette follows Caelestia’s `scheme.json`.

Super+H shows every bind, grouped. New ones: Super+` Telegram scratchpad, Super+U special workspace,
Super+Shift+T OCR, Super+Alt+Q QR code, Super+Shift+R / Super+Ctrl+R record area / monitor+sound (again = stop),
Super+Ctrl+Shift+R pause.

The Caelestia menus use Super+S for web search, Super+Alt+E for emoji (select to copy),
Super+Shift+O for the zsh theme and Super+Shift+A for animations. Super+Space uses an
application picker above fullscreen windows. The Ghostty theme picker is available through
`qs -c caelestia ipc call quickmenu open ghostty`; it has no default binding. Emoji data comes
from the installed Caelestia CLI (`caelestia emoji list`). Super+C, Super+V and Super+H retain
fuzzel fallbacks when their Caelestia IPC handlers are unavailable.

Super+V opens clipboard history. Ctrl+Del deletes an entry and Alt+Del asks before clearing history.
Area OCR uses RapidOCR with Russian and English Tesseract fallback. QR links open only on explicit click.

Cursor themes can be managed by the standalone [Cursor Theme Manager fork](https://github.com/Unc3rta1n/cursor-theme-manager)
checked out at `~/cursor-theme-manager`. Hyprland starts its hidden host at login to
restore the saved theme and size; open its registered application to change them.
`setup-desktop.sh` preserves a manager selection when its state file exists.

## zsh

Run `./zsh/setup-colors.sh` to install just the terminal palette integration. The user unit `caelestia-ghostty-colors.path` updates Ghostty’s initial background from Caelestia’s scheme. Interactive Zsh applies the terminal palette before plugins and Fastfetch.

oh-my-zsh with starship, atuin, fzf-tab, eza, bat and friends; `zh` (or F1) prints the cheatsheet of all binds and aliases.
Install the tools and plugins first:

```bash
sudo dnf install -y starship eza atuin git-delta dust duf tealdeer direnv
C=~/.oh-my-zsh/custom/plugins
git clone --depth 1 https://github.com/Aloxaf/fzf-tab $C/fzf-tab
git clone --depth 1 https://github.com/zsh-users/zsh-completions $C/zsh-completions
git clone --depth 1 https://github.com/MichaelAquilina/zsh-you-should-use $C/you-should-use
```

Then copy the files as listed in the Layout table. `.zshrc` also sources `~/.config/zsh/win.zsh` (win10 VM helpers,
not in the repo): drop that line on a machine without it.

Use Super+C to open the centered Caelestia SSH panel and add or connect to a server. Alternatively, add an SSH server with `ssh-add-server`. The command prompts for the menu name, address, user, port and password, saves the password in GNOME Keyring using `secret-tool` (libsecret), and backs up an existing SSH config before changing it. Existing entries and passwords require confirmation. Select the new host with Super+C.

## TODO

- [Аквариум в правой панели](TODO-sidebar-aquarium.md)
- [Управление CMF Buds Pro 2](TODO-cmf-controls.md)
