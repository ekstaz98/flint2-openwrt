# Flint 2 (GL-MT6000) — OpenWrt 25.12.6: настройка «под ключ»

Полная инструкция по переводу роутера GL.iNet Flint 2 на OpenWrt 25.12.6: прошивка, AmneziaWG-туннель, маршрутизация RU-трафика и торрентов мимо VPN, AdGuard Home, живучий DNS, Transmission, DLNA, Samba, SFTP, vnstat, Tailscale и веб-стек (nginx + PHP-FPM + MariaDB) на самом роутере.

Репозиторий: https://github.com/olegav-cmyk/flint2-openwrt

## Что в наборе

- **docs/flint2-openwrt-setup.md** — пошаговая инструкция (v8.0). Все шаги, где это возможно, выполняются готовыми скриптами из `scripts/`; вручную остаются только GUI-этапы: прошивка, мастера LuCI/AdGuard Home, админка Tailscale, проброс портов на терминале провайдера.
- **scripts/** — 17 скриптов автоматизации (busybox ash, без массивов и `[[ ]]`):
  - `awg-mgr.sh` — управление туннелем AmneziaWG: check / single / apply-conf / on / off / restart / fail-open; парсер .conf с заменой endpoint, PrivateKey не печатается;
  - `ru-direct.sh` (v9) — правила RU-direct: nft-набор RU-подсетей, fail-open, отдельная таблица `torrentdirect` — трафик Transmission идёт напрямую, мимо туннеля;
  - `dns-aguard.sh` — перенос DNS на AdGuard Home (порт 53, DHCP-опция 6, прямой маршрут для DoH-апстрима), одинаковые on/off/check;
  - `dns-survival.sh` — живучий DNS на dnsmasq без зависимости от туннеля;
  - `setup-lan.sh`, `setup-wifi.sh` — LAN и Wi-Fi (SSID/каналы/пароли аргументами или интерактивно);
  - `install.sh` — меню установки пакетов: AWG-модули, торренты, DLNA, Samba, SFTP, vnstat, Tailscale, AdGuard Home, веб-стек;
  - `status.sh` — сводная проверка состояния системы, туннеля, DNS (включая детектор DNS-подмен провайдера), сервисов и портов;
  - `transmission-setup.sh` — носитель, конфиг и файрвол для Transmission;
  - `minidlna-setup.sh`, `samba-setup.sh`, `vnstat-setup.sh`, `tailscale-setup.sh` — настройка соответствующих сервисов;
  - `webstack-setup.sh` — PHP-FPM / nginx / MariaDB: сокеты, конфиги, «безопасная установка» и база под сайт;
  - `ru-update.sh`, `backup.sh`, `cron-setup.sh` — обновление RU-списка, бэкап конфига, планировщик.
- **tools/install.ps1** — загрузка всего набора на роутер одной командой с ПК (PowerShell): раскладывает файлы по местам (`/etc/` и `/root/scripts/`), ставит права, умеет сразу запустить скрипт (`-Run`).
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

## Изменения набора v4 (инструкция v8.0)

- Инструкция переведена на скриптовый путь: прежние блоки `uci`/heredoc заменены вызовами скриптов; в тексте остались пояснения и проверенная механика, а не копипаста.
- `ru-direct.sh` v9: трафик Transmission вынесен в отдельную nft-таблицу `torrentdirect` (mark 0x2000, таблица 260, приоритет 50) — качание идёт напрямую мимо туннеля; прежние «skuid»-правила из основной таблицы убраны.
- DNS: апстрим AdGuard Home переведён на DoH `9.9.9.9` с закреплённым прямым маршрутом через WAN (DoH не зависит от состояния туннеля); в `status.sh` — детектор DNS-заглушек провайдера.
- Добавлен `tools/install.ps1` — вся загрузка одним действием.

## О методе

Инструкция — выжимка реальной настройки: грабли и проверки — то, на что наступили на живом роутере. Тексты готовились с ИИ-агентом Алиса AI (режим «Действуй!»), а работа руками — моя. Вопросы — на 4PDA (Олег Верещагин) или в Issues.

## Лицензия

См. LICENSE.
