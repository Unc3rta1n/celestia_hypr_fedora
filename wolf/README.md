# Wolf для Moonlight

Сервер использует RTX 4060 (`/dev/dri/renderD129`) для виртуального Wayland-дисплея и NVENC. Wolf запускает игровой контейнер по запросу Moonlight. Звук идёт через собственный PulseAudio Wolf. В игровую сессию передаются только её виртуальные устройства ввода и сокеты. Правило udev выводит эти устройства из `seat0` и закрывает их для пользователя локальной сессии, который входит в группу `input`.

## Подключение

1. На ноутбуке клиента подключитесь к той же локальной сети. В Moonlight нажмите `+` и добавьте `192.168.0.16` вручную.
2. Откройте `Wolf Gaming`. На сервере выполните `docker compose -f wolf/compose.yaml logs --since 2m wolf | rg 'Insert pin'` из корня репозитория. Откройте адрес из журнала и введите PIN с экрана клиента.
3. Начните с `1920×1080`, `60 FPS`, H.264, стерео и `15 Мбит/с`. В Moonlight для ПК `Ctrl+Alt+Shift+S` показывает статистику кадров, потерь и декодирования.
4. Запустите `Test ball` для проверки изображения и звуковых щелчков, затем `Desktop (XFCE)` для проверки рабочего стола и ввода. В настройках клиента оставьте воспроизведение звука на клиенте.
5. Для полного завершения выберите **Quit App** у запущенного приложения в Moonlight. Обычное отключение позволяет возобновить сессию. После **Quit App** Wolf завершает и удаляет игровой контейнер, а данные приложения сохраняются.

## Игры и файлы

Данные находятся в `~/.local/share/wolf-gaming`. `server/cfg` содержит конфигурацию, сертификаты и сопряжения. Wolf хранит домашние каталоги запущенных приложений в `server/profile_data`; `games` доступен в контейнерах по описанным ниже путям.

- **Steam и Proton.** Откройте приложение `Steam`, войдите в Steam и добавьте `/games/SteamLibrary` в **Настройки → Хранилище**. Для Windows-игр включите Steam Play или выберите Proton в свойствах игры. В библиотеку уже перенесены файлы и манифест Brotato. Steam может скачать обновления, Proton и Steam Linux Runtime. Учётной записи клиента нужна лицензия или доступ к игре через Steam Families.
- **Wine и EXE.** Поместите установщик или папку с игрой в `~/.local/share/wolf-gaming/games/Installers`. В `Lutris (Wine)` установите Wine runner, добавьте локальную игру, укажите EXE из `/games/Installers` и задайте Wine-префикс внутри `/var/lutris/Games`. Этот путь хранится в `games/Lutris` на хосте. Существующую Windows-игру можно запускать из её каталога, если Wine поддерживает игру и её зависимости. Для сохранений и префиксов используйте локальный Btrfs.
- **Рабочий стол.** `Desktop (XFCE)` позволяет искать файлы в `/games` и устанавливать приложения в пользовательский Flatpak. Для Steam и Lutris предусмотрены отдельные плитки, чтобы запускать их без полного XFCE.

Steam и Lutris используют Gamescope. На этом ноутбуке Sway в их образах падал при подключении к виртуальному Wayland-дисплею Wolf. XFCE использует Xwayland.

Для другой игры в Steam скопируйте выбранный каталог и его `appmanifest_<appid>.acf` в отдельную библиотеку. На том же Btrfs `--reflink=always` использует общие блоки до записи. Для NTFS и других файловых систем понадобится обычное копирование выбранных файлов. Сначала убедитесь, что в целевой библиотеке нет другой версии этой игры.

```bash
steam_src="$HOME/.local/share/Steam/steamapps"
wolf_steam="$HOME/.local/share/wolf-gaming/games/SteamLibrary/steamapps"
cp -a --reflink=always -- "$steam_src/common/Into the Breach" "$wolf_steam/common/"
cp -a --reflink=always -- "$steam_src/appmanifest_590380.acf" "$wolf_steam/"
```

## Управление сервером

Из корня репозитория выполните команды ниже. Базовый Compose публикует порты только на loopback. `compose.lan.yaml` включает host networking, чтобы входящий трафик фильтровал firewalld.

```bash
sudo bash wolf/configure-host.sh
docker network inspect wolf-gaming-apps >/dev/null 2>&1 || docker network create wolf-gaming-apps
docker compose -f wolf/compose.yaml -f wolf/compose.lan.yaml up -d
docker compose -f wolf/compose.yaml logs --tail=80 wolf
docker compose -f wolf/compose.yaml -f wolf/compose.lan.yaml down
```

Образы XFCE и Lutris уже подготовлены локально. При их обновлении пересоберите варианты с исправлением Fedora bubblewrap.

```bash
for app in xfce lutris; do
  docker pull "ghcr.io/games-on-whales/$app:fedora"
  docker build --network=none --build-arg "BASE_IMAGE=ghcr.io/games-on-whales/$app:fedora" \
    -t "wolf-gaming/$app:fedora" -f wolf/Dockerfile.bwrap wolf
done
```

`configure-host.sh` сохраняет прежние конфигурации в `/var/lib/wolf-host-backup.*`. Он добавляет TCP `47984`, `47989`, `48010` и UDP `47999`, `48100`, `48200` только из `192.168.0.0/24` к `192.168.0.16` в зоне `public`. Те же порты блокируются со стороны локальных мостов зон `docker` и `libvirt`. Если адрес изменится, сначала остановите Wolf, затем обновите адрес в скрипте и в `compose.lan.yaml`. На маршрутизаторе держите переадресацию этих портов выключенной.

Если клиент не видит сервер, проверьте доступ к `http://192.168.0.16:47989/serverinfo` с клиента. Если HTTP работает, а видео или звук зависают, проверьте UDP и маршрут командой `ip route get <IP-клиента> from 192.168.0.16`. Для этой сети маршрут должен идти через `wlo1`. Если Mihomo перехватывает именно этот маршрут, исключите `192.168.0.0/24` из TUN в активном профиле и повторите проверку. На гостевой Wi-Fi точка доступа может блокировать трафик между клиентами. Игровые контейнеры используют мост `wolf-gaming-apps`. На стандартном `docker0` текущий Mihomo возвращает синтетические DNS-адреса, а соединение с Flathub зависает.

Во время потока выполните на сервере следующие команды. В `nvidia-smi` ожидается активная сессия кодировщика, после **Quit App** счётчик возвращается к нулю, если другие приложения не кодируют видео. В `docker ps` можно увидеть игровой контейнер и его исчезновение.

```bash
nvidia-smi --query-gpu=encoder.stats.sessionCount,encoder.stats.averageFps,utilization.encoder --format=csv -l 1
docker ps --format '{{.Names}} {{.Status}}'
```

## Обновление драйвера

Том `wolf-gaming-nvidia-620.70.06` содержит пользовательские библиотеки NVIDIA для того же драйвера, что и на хосте. После смены версии драйвера остановите Wolf и создайте том с новой версией. Сохраняйте `WOLF_NVIDIA_VOLUME` в окружении для следующих запусков Compose.

```bash
wolf_nv=$(cat /sys/module/nvidia/version)
wolf_volume="wolf-gaming-nvidia-$wolf_nv"
curl -fsSL https://raw.githubusercontent.com/games-on-whales/gow/c6f3f3df9b89ddce5d283e9c73f5d4e6c95b3dfe/images/nvidia-driver/Dockerfile |
  docker build --network=host -t "gow/wolf-nvidia-driver:$wolf_nv" --build-arg "NV_VERSION=$wolf_nv" -
wolf_seed=$(docker create --mount "type=volume,source=$wolf_volume,target=/usr/nvidia" "gow/wolf-nvidia-driver:$wolf_nv" /bin/sh)
docker rm "$wolf_seed"
WOLF_NVIDIA_VOLUME="$wolf_volume" docker compose -f wolf/compose.yaml -f wolf/compose.lan.yaml up -d
```

На Fedora сервису Wolf требуется `label=disable` для доступа к системному сокету Docker и событиям устройств. Образы XFCE и Lutris убирают setuid с `bwrap`, а их контейнеры используют `label=disable` для монтирования `devpts` внутри песочницы. Хост остаётся в режиме SELinux Enforcing. Сокет Docker доступен серверу Wolf для создания и удаления приложений. У игровых приложений собственные файловые системы, данные и устройства. Записи в `apps.toml` использованы для начальной настройки, текущую конфигурацию Wolf читает из `server/cfg/config.toml`.

[Wolf Quickstart](https://games-on-whales.github.io/wolf/stable/user/quickstart.html) · [Настройка Wolf](https://games-on-whales.github.io/wolf/stable/user/configuration.html) · [Moonlight Setup Guide](https://github.com/moonlight-stream/moonlight-docs/wiki/Setup-Guide)
