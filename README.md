# Flint 2 (GL-MT6000) — OpenWrt 25.12.6: настройка «под ключ»

Полная инструкция по переводу роутера GL.iNet Flint 2 на OpenWrt 25.12.6: прошивка, AmneziaWG-туннель, маршрутизация RU-трафика и торрентов мимо VPN, AdGuard Home, живучий DNS, Transmission, DLNA, Samba, SFTP, vnstat, Tailscale и веб-стек (nginx + PHP-FPM + MariaDB) на самом роутере.

Репозиторий: https://github.com/olegav-cmyk/flint2-openwrt

## Что в наборе

- **docs/flint2-openwrt-setup.md** — пошаговая инструкция (v8.2). Все шаги, где это возможно, выполняются готовыми скриптами из `scripts/`; вручную остаются только GUI-этапы: прошивка, мастера LuCI/AdGuard Home, админка Tailscale, проброс портов на терминале провайдера.
- **scripts/** — 18 скриптов автоматизации (busybox ash, без массивов и `[[ ]]`):
  - `awg-mgr.sh` (v1.1) — управление туннелем AmneziaWG: check / single / apply-conf / on / off / restart / fail-open; парсер .conf с заменой endpoint, PrivateKey не печатается; `single` оставляет пир с живым хендшейком, `apply-conf` пишет опции обфускации с фактическим префиксом `awg_` (пакет 25.12.6; детект по `proto_config_add_int "awg_jc"`) и поддерживает поля AmneziaWG 2.x;
  - `ru-direct.sh` (v10) — правила RU-direct: nft-набор RU-подсетей, fail-open, отдельная таблица `torrentdirect` — трафик Transmission идёт напрямую, мимо туннеля, а локальные сети LAN/Tailscale остаются в таблице 260 (иначе веб-морда :9091 не открывалась);
  - `dns-aguard.sh` — перенос DNS на AdGuard Home (порт 53, DHCP-опция 6, прямой маршрут для DoH-апстрима), одинаковые on/off/check;
  - `dns-survival.sh` — живучий DNS на dnsmasq без зависимости от туннеля;
  - `setup-lan.sh`, `setup-wifi.sh` — LAN и Wi-Fi (SSID/каналы/пароли аргументами или интерактивно);
  - `install.sh` — меню установки пакетов: AWG-модули, торренты, DLNA, Samba, SFTP, vnstat, Tailscale, AdGuard Home, веб-стек;
  - `status.sh` — сводная проверка состояния системы, туннеля, DNS (включая детектор DNS-подмен провайдера), маршрутов (включая таблицу 260), сервисов и портов;
  - `transmission-setup.sh` — носитель, конфиг и файрвол для Transmission;
  - `minidlna-setup.sh`, `samba-setup.sh`, `vnstat-setup.sh`, `tailscale-setup.sh` — настройка соответствующих сервисов;
  - `webstack-setup.sh` — PHP-FPM / nginx / MariaDB: сокеты, конфиги, «безопасная установка» и база под сайт;
  - `ru-update.sh`, `backup.sh`, `cron-setup.sh` — обновление RU-списка, бэкап конфига, планировщик;
  - `fw-update.sh` — обновление прошивки OpenWrt: проверка последнего стабильного релиза, контроль совместимости AmneziaWG (kmod под конкретное ядро), скачивание sysupgrade.bin (со сверкой SHA-256) и APK AWG новой версии в /tmp; прошивку не выполняет — sysupgrade -k вручную.
- **tools/install.ps1** (v1.1; UTF-8 с BOM) — загрузка всего набора на роутер одной командой с ПК (PowerShell): создаёт `/root/scripts`, раскладывает файлы по местам (`/etc/` и `/root/scripts/`), ставит права, проверяет код возврата каждого scp/ssh, умеет сразу запустить скрипт (`-Run`).
- **packages/** — APK AmneziaWG для OpenWrt 25.12.6 (mediatek/filogic, aarch64) — ставятся с роутера из /tmp без сети.
- **data/** — `ru-ipv4-cidr.txt` (RU-подсети ScaniteX) и `extra-cidr.txt` (добавленные исключения).
- **firmware/** — sysupgrade-образ OpenWrt 25.12.6 + sha256sums.
- **tools/router_diagnostics.bat** — диагностика с ПК.

## Как пользоваться

1. Прошить роутер (шаг 1 инструкции).
2. На ПК: `tools/install.ps1 -Ip 192.168.1.1` (адрес роутера до смены LAN) — загрузит скрипты и данные.
3. Дальше по инструкции: `sh /root/scripts/install.sh` для пакетов, `awg-mgr.sh apply-conf` для туннеля, `ru-direct.sh apply` для правил; мастера LuCI/AdGuard Home — по редким ручным шагам.
4. Сводное состояние одним вызовом: `sh /root/scripts/status.sh`.

Пароли скрипты спрашивают интерактивно; секреты в вывод не печатаются.

## Изменения набора v5 (инструкция v8.2)

- Исправление: веб-морда Transmission `:9091` не открывалась из LAN — ответы демона (метка 0x2000 → таблица 260) уходили в WAN. `ru-direct.sh` v10 добавляет в таблицу 260 локальные маршруты `192.168.0.0/24 dev br-lan` и `100.64.0.0/10 dev tailscale0` (в apply и boot).
- Исправление: `tools/install.ps1` — создаётся `/root/scripts` (раньше scp в несуществующий каталог падал), исправлен запуск команд по ssh (было `ssh -O`), проверяются коды возврата scp/ssh.
- Исправление: `ru-update.sh` работает через встроенный `wget` (curl в базовой системе нет — cron-задание молча падало), с проверкой успеха скачивания.
- Исправление: `dns-aguard.sh on` сразу выставляет DHCP-опцию 6 (как и обещала инструкция) — клиенты не остаются без DNS до завершения мастера AdGuard Home.
- Исправление: `awg-mgr.sh` — `single` оставляет пир с живым хендшейком (а не первый: при двух импортах рабочих конфигов живым может быть второй); `apply-conf` пишет опции обфускации с фактическим префиксом `awg_` (luci-proto-amneziawg 25.12.6) и поддерживает поля AmneziaWG 2.x (S3/S4, I1–I5, HeaderProtectionKey, ContentPaddingAddition, RekeyAfterTime, RekeyTimeout, RejectAfterTime, KeepaliveTimeout, MaxHandshakeAttempts, RandomTrailers, DisableCookies), несколько Address через запятую — UCI-списком.
- Улучшения: `minidlna-setup.sh` идемпотентен и включает inotify; `transmission-setup.sh` обновляет rpc-whitelist под сеть 192.168.0.*; `install.sh` делает `apk update` один раз за вызов; `status.sh` показывает таблицу маршрутов 260 и корректно обрабатывает init-скрипты без команды status (php8-fpm).
- `data/extra-cidr.txt` синхронизирован с роутером: 109 префиксов — Беларусь (104), YouTube upload direct (17.12.2026), `/32` API-шлюза модели `api.modeler.market` (111.88.227.182) и `/32` `api.deepseek.com` (3.173.21.63, CloudFront edge; TLS 0.09 с против 0.70 с через туннель) — запросы Hermes Agent к DeepSeek идут напрямую без VPN.
- Инструкция v8.2: обновлены контрольные суммы, шаг 7.4 и диагностика по `:9091`, таблица UCI-полей AWG (`awg_*`, поля AWG 2.x), примечание про wget/curl. Тексты анонсов для 4PDA (исходные посты и новый уточняющий) — в `docs/4pda/`.

## Изменения набора v4 (инструкция v8.1)

- Инструкция переведена на скриптовый путь: прежние блоки `uci`/heredoc заменены вызовами скриптов; в тексте остались пояснения и проверенная механика, а не копипаста.
- `ru-direct.sh` v10: трафик Transmission вынесен в отдельную nft-таблицу `torrentdirect` (mark 0x2000, таблица 260, приоритет 50) — качание идёт напрямую мимо туннеля; прежние «skuid»-правила из основной таблицы убраны; в таблицу 260 добавлены локальные маршруты (`192.168.0.0/24 dev br-lan`, `100.64.0.0/10 dev tailscale0`) — без них ответы демона LAN-клиентам уходили в WAN и веб-морда :9091 не открывалась.
- DNS: апстрим AdGuard Home переведён на DoH `9.9.9.9` с закреплённым прямым маршрутом через WAN (DoH не зависит от состояния туннеля); в `status.sh` — детектор DNS-заглушек провайдера.
- Добавлен `tools/install.ps1` — вся загрузка одним действием.
- Добавлен `scripts/fw-update.sh` (в инструкции — шаг 2.6): проверка и скачивание обновлений прошивки с контролем совместимости пакетов AmneziaWG; прошивку не выполняет.

## О методе

Инструкция — выжимка реальной настройки: грабли и проверки — то, на что наступили на живом роутере. Тексты готовились с ИИ-агентом Алиса AI (режим «Действуй!»), а работа руками — моя. Вопросы — на 4PDA (Олег Верещагин) или в Issues.

## Лицензия

См. LICENSE.
