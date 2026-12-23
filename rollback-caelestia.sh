#!/usr/bin/env bash
# Selective rollback of the 4b1dae84 -> ebe500dd migration on this machine.
# Run as the regular user. Preview by default, --apply only from a logged-out TTY.
set -euo pipefail

die() { printf 'Ошибка: %s\n' "$*" >&2; exit 1; }
apply=false
root_id=
home_id=
while (($#)); do
    case $1 in
        --apply) apply=true ;;
        --root|--home)
            [[ ${2:-} =~ ^[1-9][0-9]*$ ]] || die "Нужен номер снимка после $1"
            if [[ $1 == --root ]]; then root_id=$2; else home_id=$2; fi
            shift ;;
        *) die "Использование: $0 [--root N] [--home N] [--apply]" ;;
    esac
    shift
done
[[ $EUID != 0 && $HOME == /home/unc3rta1n && $(id -un) == unc3rta1n ]] ||
    die "Запусти от unc3rta1n без sudo"
check_session() {
    local rc
    if pgrep -u "$UID" -x 'Hyprland|quickshell|qs' >/dev/null; then
        die "Полностью выйди из Hyprland и QuickShell перед откатом. Переключения на TTY недостаточно."
    else
        rc=$?
        [[ $rc == 1 ]] || die "Не удалось проверить процессы"
    fi
}
if $apply; then check_session; fi
sudo -v

# Snapper numbers are independent. Never assume that home and root share an ID.
choose_snapshot() {
    local config=$1 id=$2 rows matches
    rows=$(sudo snapper -c "$config" --csvout --separator '|' list --columns number,description) || return 1
    if [[ -z $id ]]; then
        matches=$(awk -F'|' '$2 == "Before Caelestia upgrade" {print $1}' <<< "$rows")
        if grep -qx 552 <<< "$matches"; then id=552; else id=$matches; fi
    fi
    [[ $id =~ ^[1-9][0-9]*$ ]] || die "Уточни --$config N по выводу sudo snapper -c $config list"
    printf '%s\n' "$id"
}
explicit=false
if [[ -n $root_id && -n $home_id ]]; then explicit=true; fi
root_id=$(choose_snapshot root "$root_id")
home_id=$(choose_snapshot home "$home_id")
if ! $explicit && [[ $root_id != 552 && $home_id != 552 ]]; then
    die "Не найден снимок 552 с ожидаемым описанием. Проверь и укажи оба номера."
fi
root=/.snapshots/$root_id/snapshot
home=/home/.snapshots/$home_id/snapshot$HOME
for config in root home; do
    id=$root_id
    if [[ $config == home ]]; then id=$home_id; fi
    printf '%s — ' "$config"
    sudo snapper -c "$config" --iso --csvout --separator ',' list --columns number,date,description |
        awk -F, -v id="$id" '$1 == id {print; found=1} END {exit !found}'
done

system_dirs=(/etc/xdg/quickshell/caelestia /usr/lib64/qt6/qml/Caelestia)
user_dirs=(.config/hypr .config/caelestia .local/state/caelestia)
for path in /etc/xdg/quickshell/caelestia/services/Recorder.qml /usr/lib/caelestia/version /usr/bin/quickshell; do
    sudo test -f "$root$path" || die "Нет $root$path"
done
sudo test -L "$root/usr/bin/qs" || die "Нет старой ссылки qs"
sudo test ! -e "$root/usr/bin/caelestia" || die "В снимке уже есть нативный CLI"
for dir in "${system_dirs[@]}"; do
    sudo test -d "$root$dir" && [[ ! -L $dir ]] || die "Проверь $dir"
done
for dir in "${user_dirs[@]}" .config/systemd/user; do
    sudo test -d "$home/$dir" && [[ ! -L $HOME/$dir ]] || die "Проверь $dir"
done
cli=.local/bin/caelestia
target=$(sudo readlink "$home/$cli")
[[ $target == "$HOME/.local/share/uv/tools/caelestia/bin/caelestia" && -x $target ]] ||
    die "Не найден старый CLI в uv"

echo "Будут заменены QuickShell, QML, версия, CLI, конфиги Hyprland и Caelestia, состояние и юниты Caelestia."
echo "Более поздние изменения в этих каталогах останутся в новых снимках. Пакеты и темы не откатываются."
if ! $apply; then
    printf 'Только проверка. Для отката после выхода из Hyprland: %q --root %s --home %s --apply\n' "$0" "$root_id" "$home_id"
    exit 0
fi
read -r -p "Проверь даты снимков. Для отката введи ROLLBACK: " answer
[[ $answer == ROLLBACK ]] || die "Отменено"
check_session
for config in root home; do
    printf 'Страховочный снимок %s: ' "$config"
    sudo snapper -c "$config" create -p -d "Before Caelestia rollback"
done

# Extract home data as the user, never write through user-controlled paths as root.
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
sudo tar -C "$home" -cf - "${user_dirs[@]}" .config/systemd/user "$cli" |
    tar -C "$stage" -xf -
for dir in "${system_dirs[@]}"; do
    sudo rsync -aHAX --delete "$root$dir/" "$dir/"
done
sudo rsync -aHAX "$root/usr/bin/"{qs,quickshell} /usr/bin/
sudo rsync -aHAX "$root/usr/lib/caelestia/version" /usr/lib/caelestia/
if [[ -e /usr/bin/caelestia || -L /usr/bin/caelestia ]]; then
    sudo mv -T /usr/bin/caelestia "/usr/bin/caelestia.failed-$(date +%s)"
fi
for dir in "${user_dirs[@]}"; do
    rsync -a --delete "$stage/$dir/" "$HOME/$dir/"
done
rsync -a "$stage/$cli" "$HOME/.local/bin/"
for subdir in . paths.target.wants timers.target.wants default.target.wants; do
    src=$stage/.config/systemd/user/$subdir
    dst=$HOME/.config/systemd/user/$subdir
    [[ -d $src || -d $dst ]] || continue
    mkdir -p "$src" "$dst"
    rsync -a --delete --exclude='*/' --include='caelestia-*' --exclude='*' "$src/" "$dst/"
done
systemctl --user daemon-reload
echo "Откат завершён. Перезагрузи компьютер командой sudo reboot."
