# GL.iNet GL-MT6000 (Flint 2): OpenWrt 25.12.6 + AmneziaWG

*Версия инструкции: 8.2 (обновлено 20.12.2026: исправления после ревизии и проверки на живом роутере — в таблицу 260 добавлены локальные маршруты LAN/Tailscale, из-за отсутствия которых не открывалась веб-морда Transmission :9091 (ru-direct.sh v10); install.ps1: создаётся /root/scripts и исправлен запуск ssh (было `ssh -O`); ru-update.sh работает через wget (curl в базовой системе нет); dns-aguard.sh on сразу ставит DHCP-опцию 6, как и было написано в инструкции; awg-mgr.sh single оставляет живой пир (при двух импортах рабочим может быть второй) и apply-conf пишет опции обфускации с фактическим префиксом awg_ (пакет 25.12.6) плюс поля AmneziaWG 2.x, а также принимает несколько Address через запятую; minidlna-setup.sh идемпотентен и включает inotify; install.sh делает apk update один раз за вызов; extra-cidr.txt синхронизирован с роутером (109 префиксов: добавлены прямой YouTube upload, /32 API-шлюза модели api.modeler.market и /32 api.deepseek.com — запросы агента к LLM идут напрямую без VPN). Ранее 20.12.2026: добавлен шаг 2.6 — fw-update.sh, проверка и скачивание обновлений прошивки с контролем совместимости пакетов AmneziaWG. Ранее 16.12.2026: инструкция переведена на скрипты — все шаги командной строки выполняются набором из 18 скриптов в scripts/ вместо копипаста команд; загрузка всего набора на роутер — одним действием tools/install.ps1 (шаг 2.5); ru-direct.sh: трафик Transmission напрямую (отдельная таблица nft torrentdirect, fwmark 0x2000 → таблица 260); апстрим AdGuard Home — DoH https://9.9.9.9/dns-query с закреплённым прямым маршрутом (dns-aguard.sh); урок дня — после смены DNS-пути обязательно ipconfig /flushdns на клиентах. Ручными остаются только GUI-шаги: прошивка, мастера LuCI/AdGuard/Tailscale-админка, проброс на ZTE. Ранее (7.2, 15.12): перевыпуск конфигурации AWG как штатная реакция на мёртвый endpoint, ловушка повторного импорта (Route Allowed IPs и ::/0 сбрасываются), fail-open без ifdown, подтверждены DNS-подмены МГТС (для заблокированных доменов провайдерский DNS отдаёт заглушки — chatgpt.com как пример), DoH-каскад AGH, безопасный шаг 10.2 (без него DHCP-клиенты оставались вовсе без DNS), раздел 10.5 — живучий DNS без AGH, шаг 10 выверен на живом роутере). Полностью собранная и выверенная на реальном роутере конфигурация; переноса настроек со старого роутера не требуется. Разделы «Диагностика» содержат конкретные грабли, на которые реально наступили.*

## Что скачано (в папке downloads/)

| Файл | Что это |
|---|---|
| `openwrt-25.12.6-mediatek-filogic-glinet_gl-mt6000-squashfs-sysupgrade.bin` | Свежий стабильный OpenWrt 25.12.6 (18.10.2026) для Flint 2 |
| `kmod-amneziawg_v25.12.6_aarch64_cortex-a53_mediatek_filogic.apk` | Модуль ядра AmneziaWG |
| `amneziawg-tools_v25.12.6_aarch64_cortex-a53_mediatek_filogic.apk` | Утилиты `awg`/`awg-go` |
| `luci-proto-amneziawg_v25.12.6_aarch64_cortex-a53_mediatek_filogic.apk` | Поддержка протокола в веб-интерфейсе LuCI |
| `luci-i18n-amneziawg-ru_v25.12.6_aarch64_cortex-a53_mediatek_filogic.apk` | Русский язык для интерфейса AmneziaWG |
| `ru-ipv4-cidr.txt` | 8 534 российских IPv4-подсети (CIDR), слитые без пересечений (ScaniteX, 10.12.2026) |
| `ru-direct.sh` | Скрипт split tunnel: маркирует RU-трафик, направляет в обход туннеля; файл исключений `extra-cidr.txt` — зарубежные подсети с прямым путём; с v10 весь трафик демона Transmission идёт напрямую, мимо VPN — встроено в скрипт (отдельная таблица nft `torrentdirect`, fwmark 0x2000 → таблица 260), при этом в таблицу 260 добавлены локальные маршруты (LAN → br-lan, Tailscale → tailscale0) — иначе ответы демона клиентам LAN уходили в WAN и веб-морда :9091 не открывалась; 234 строки, SHA-256 `333924ad3f970574751608db79a82bf9d59b0271f7aaabdb84cf52c8962dd3f9`) |
| `extra-cidr.txt` | 109 IPv4-подсетей вне RU с прямым путём: Беларусь (ScaniteX + ipdeny, слито без пересечений; включает 87.232.64.0/21 — hoster.by/pcbridge.by) + секция YouTube upload direct (17.12.2026: `142.250.147.0/24` upload.youtube.com, `142.251.127.0/24` studio.youtube.com и yt3.ggpht.com, `172.217.112.0/21` jnn-pa.googleapis.com; просмотр youtube.com/googlevideo.com остаётся в туннеле) + `/32` API-шлюза модели `api.modeler.market` (111.88.227.182, 20.12.2026 — запросы Hermes Agent к deepseek-v4.1-flash-1214 идут напрямую, ~0.1 с против ~3.7 с через туннель) + `/32` `api.deepseek.com` (3.173.21.63, CloudFront; 20.12.2026 — напрямую TLS 0.09 с / ответ 0.38 с против 0.70 с / 1.17 с через туннель; IP edge может меняться — перепроверять `nslookup api.deepseek.com 192.168.0.1`, весь пул CloudFront не добавлять), 3 911 байт, SHA-256 `9b11d4228a96c612515a203f66f9d87a166707b07b6064be192ee615a4b760a1` |
| `install.ps1` (в папке tools/) | Загрузка репозитория на роутер одним действием: создаёт /root/scripts, data → /etc/, ru-direct.sh/ru-update.sh/backup.sh → /etc/, остальные скрипты → /root/scripts/, пакеты apk → /tmp/; проверяет код возврата каждого scp/ssh; опционально сразу запускает скрипт (-Run). SHA-256 `385df94495726c76ad9b8c47e018e171f34f10635ca65f6c37fa07c94177eccb` |

Скрипты автоматизации (scripts/; на роутере — /root/scripts/, кроме ru-direct.sh/ru-update.sh/backup.sh → /etc/):

| Скрипт | Что делает |
|---|---|
| `awg-mgr.sh` | Туннель AWG: ровно один пир (single — остаётся пир с живым хендшейком, иначе последний добавленный), apply-conf FILE (полный импорт .conf через SSH; опции обфускации пишутся с фактическим префиксом `awg_` или без него, поддержка полей AWG 2.x), on/off/restart, fail-open, check (SHA-256 `73429e256f7d7f4d4192fb9b13a951488918757253876d6870c2cfef07a701aa`) |
| `dns-aguard.sh` | AdGuard Home: on (порт 53 → 0 + dhcp_option 6), dhcp-option, direct-route 9.9.9.9 (DoH-канал мимо туннеля), off, check (`8e385d9fe22957c68dc37eef0f6aa97f7c1929834ab7249892100d787c74abc0`) |
| `dns-survival.sh` | Живучий DNS без AGH: noresolv, апстрим 192.168.1.1 (`36144b998ed5c913e6d549b38fb18f14b91944808851e06cfe5f3b540d6c5cd9`) |
| `setup-lan.sh` | LAN → 192.168.0.1/24 (адрес аргументом) + WAN-метрика 10 для fail-open (`65b00e9516703315c9ddaf2cd34a288b569be5756e65897ce2bb421b041d31f9`) |
| `setup-wifi.sh` | Wi-Fi 2,4/5 ГГц: SSID и пароли аргументами или интерактивно; включает и радио, и SSID-секции (`0222338c607bc3c2da178c8c97ae567e30d0d3c16c4fa7ed5cd6e31496c2c50b`) |
| `install.sh` | Установка пакетов меню или наборами: awg/torrents/dlna/samba/sftp/vnstat/tailscale/adguard/web/all (`3cf865d70a4929b8be3d5959bb3e7937581375527347ee6e7f094cfea16a95dd`) |
| `status.sh` | Сводка здоровья роутера: система, USB, связность, маршруты, туннель, DNS (с детектором заглушек МГТС), сервисы, таблица 260, порты, cron (`d08ead0fde8c9cc81729ed08756ec65bdda75e916e6779a1ad8beabde7f68e1b`) |
| `transmission-setup.sh` | Торренты: mount (форматирование + fstab), config (UCI + права + автозапуск), firewall (51413) (`80f7b65d25273d27a3c2686965bd880cb61a1fa27d69ff72a2aaaaddeae0087d`) |
| `minidlna-setup.sh` | DLNA: UCI, база на USB, права, рестарт с напоминанием о перезаходе на ТВ (`5a25121422913b6a4d47f8797a976b4100735219480be4f32e8addc191f84192`) |
| `samba-setup.sh` | Сетевая папка: chmod + шара guest, идемпотентно (`871f0a6abb89173c6c4d955fe139f2bddb243e33e74d239b521d9a05e8827728`) |
| `vnstat-setup.sh` | Учёт трафика по интерфейсам eth1/awg/br-lan (`f81380e852471ec7cd8d1af010c58aab5ba5a601238fb9dbda7ea992a4c01956`) |
| `tailscale-setup.sh` | Зоны файрвола + tailscale up со ссылкой входа и напоминанием об одобрении маршрута (`e3cbb3779cba193404401eaaa8e4f1f403bf82a622982f7e97c3aed112265b4d`) |
| `webstack-setup.sh` | nginx + PHP-FPM + MariaDB: конфиги, сокет, opcache off, datadir на USB; подкоманды all/secure/db (`8c83257c5e691621529dbafe30af2dc0aa587fdaaf3f623d712acb51059779e8`) |
| `ru-update.sh` (→ /etc/) | Обновление RU-списка с валидацией количества и откатом (`9694eaff06af6720257bbf85f68cc35f6d144444e8730bd060c22973a53c6701`) |
| `backup.sh` (→ /etc/) | Бэкап конфига на USB, хранит последние 4 копии (`8527a568a414fd346ad879eb555d4f809a76174ef0ee84f9a1853af61fa52aaa`) |
| `cron-setup.sh` | Расписание: ru-update понедельник 04:30, backup воскресенье 03:00, идемпотентно (`993f03a73bd56f893522d3218bd37a91b29ae54c19fcb845cc4ce6bfd3eac9ef`) |
| `fw-update.sh` | Обновление прошивки: проверка последнего стабильного релиза OpenWrt, контроль совместимости AmneziaWG (kmod под конкретное ядро), скачивание sysupgrade.bin + sha256sums (сверка) и 4 APK AWG в /tmp; прошивку не выполняет — sysupgrade -k вручную (`987f08643a384853f078d7c75b3e2af55357ba669659e015206cd075e605711c`) |

Быстрая проверка всего разом: `sh /root/scripts/status.sh`.

Контрольная сумма прошивки свёрена с официальным sha256sums — совпадает:
`a25a05977027deae000b10b025b75ed3e9c12a4b7d42ae57e8d5a8a019493658`

Пакеты собраны ровно под ядро релиза 25.12.6 — с другим релизом kmod не заведётся (несовпадение ABI ядра).

---

## Шаг 1. Резервная копия

На заводской прошивке GL.iNet: приложение/веб-интерфейс → экспорт конфигурации. Отдельно запишите: пароли Wi-Fi, WAN-настройки провайдера (тип подключения, VLAN, PPPoE-логин), MAC-клонирование, если использовалось.

## Шаг 2. Прошивка OpenWrt

1. Подключите ПК к роутеру кабелем (в любой LAN-порт, кроме LAN1 — он не годится для аварийной загрузки U-Boot).
2. Зайдите в веб-интерфейс GL.iNet: `http://192.168.8.1`.
3. System → Upgrade (Обновление) → перетащите файл `...gl-mt6000-squashfs-sysupgrade.bin`.
4. На вопрос о сохранении настроек ответьте **«Do not keep configuration»** — настройки GL.iNet несовместимы с чистым OpenWrt и при «сохранении» дают мусор в конфигах.
5. Дождитесь перезагрузки (3–5 минут, не выдёргивайте питание).

**Важно:** для этой модели всегда используйте только `sysupgrade.bin`. Файл `factory.bin` прошивать нельзя — есть риск «кирпича». Менять заводской U-Boot на OpenWrt-овский не нужно.

6. После перезагрузки роутер доступен на `http://192.168.1.1`. По SSH (в PowerShell): `ssh root@192.168.1.1` (пароль пустой — сразу задайте свой в LuCI: System → Administration).

## Шаг 2.5. Загрузка набора скриптов на роутер

Все шаги далее (кроме GUI) выполняются скриптами из репозитория. Загрузите их на роутер одним действием в PowerShell (из папки, где лежит репозиторий; IP — текущий адрес роутера: `192.168.1.1` до смены LAN, `192.168.0.1` после):

```powershell
powershell -ExecutionPolicy Bypass -File tools\install.ps1 -Ip 192.168.1.1
```

install.ps1 положит: файлы из data/ и скрипты ru-direct.sh / ru-update.sh / backup.sh — в /etc/, остальные скрипты — в /root/scripts/, пакеты из packages/ — в /tmp/. При первом подключении вопрос о fingerprint — ответьте `yes`; ошибка «No Such file or directory» — вы не в корне репозитория. Для scp-флага `-O` ничего делать не нужно — скрипт использует его сам.

## Шаг 2.6. Обновление прошивки OpenWrt (fw-update.sh)

Модуль AmneziaWG собирается под конкретное ядро: для нового релиза OpenWrt нужны свежие пакеты, а с несовпадающим ABI старый kmod не заведётся — туннель после прошивки останется мёртвым. Скрипт не даст сделать обновление «наугад»:

```bash
sh /root/scripts/fw-update.sh check     # только проверить, ничего не качает
sh /root/scripts/fw-update.sh           # проверить и скачать при готовности (это режим full)
```

Скрипт определяет текущую версию и профиль роутера (из /tmp/sysinfo/board_name), находит последнюю стабильную версию на downloads.openwrt.org (RC-версии игнорирует) и при доступном обновлении:

- проверяет GitHub-релизы AmneziaWG (github.com/Slava-Shchipunov/awg-openwrt): выпущены ли все четыре пакета (`kmod-amneziawg`, `amneziawg-tools`, `luci-proto-amneziawg`, `luci-i18n-amneziawg-ru`) под новый релиз;
- если да — скачивает в /tmp: sysupgrade.bin новой версии, официальные sha256sums (SHA-256 сверяется автоматически) и 4 APK AWG;
- если нет — качать прошивку отказывается (код возврата 2) и печатает, какой релиз AWG ждём. Обойти можно `sh /root/scripts/fw-update.sh full --force`, но после такого обновления туннель не поднимется, пока пакеты не выйдут.

Прошивку скрипт НЕ выполняет — запускаете сами:

```bash
sh /etc/backup.sh   # свежий бэкап конфига на USB
sysupgrade -k /tmp/openwrt-<версия>-mediatek-filogic-glinet_gl-mt6000-squashfs-sysupgrade.bin
```

либо LuCI → System → Backup/Flash Firmware с галкой **Keep settings and configuration**. Всегда только sysupgrade.bin — factory.bin прошивать нельзя.

**До прошивки** (когда скрипт скачал всё): обновите packages/ в репозитории новыми APK, забрав их с роутера (и удалив файлы со старым номером версии):

```powershell
scp -O "root@192.168.0.1:/tmp/*_aarch64_cortex-a53_mediatek_filogic.apk" packages\
```

Тогда install.ps1 (шаг 2.5) после прошивки зальёт в /tmp уже совместимые пакеты.

**Что сохраняется, а что нет.** «Keep settings» переносит только то, что перечислено в /etc/sysupgrade.conf: конфиги /etc/config (включая секцию amneziawg в network), скрипты из /etc и /root/scripts. Установленные через apk пакеты теряются — overlay пересоздаётся. Данные на /mnt/sda1 (торренты, DLNA-база, базы MariaDB, бэкапы) прошивка не трогает.

**После прошивки — по порядку:**

1. Дождитесь загрузки; SSH по тому же IP (LAN сохранится).
2. `powershell -ExecutionPolicy Bypass -File tools\install.ps1 -Ip 192.168.0.1` (шаг 2.5) — раскладывает скрипты, данные и обновлённые пакеты из packages/ в /tmp/.
3. `sh /root/scripts/install.sh all` — пакеты заново; apk требует рабочий WAN (шаг 4.2), он уже подключён.
4. Конфигурация LuCI, AdGuard Home, Tailscale и туннель AWG сохраняются прошивкой; сводная проверка — `sh /root/scripts/status.sh`.

Проверять обновления достаточно раз в месяц (или по релизным заметкам OpenWrt): если стоит последняя версия, скрипт просто напечатает это и завершится.

## Шаг 3. Базовая настройка

- **Смена подсети LAN (роутер стоит за ZTE-терминалом МТС, сеть 192.168.1.x):** LuCI → Network → Interfaces → `lan` → IPv4 address `192.168.0.1`, маска `255.255.255.0` → Save & Apply. Либо скриптом по SSH:

```bash
sh /root/scripts/setup-lan.sh 192.168.0.1
```

Скрипт задаёт адрес, маску и резервную метку WAN 10 (fail-open, шаг 6), затем рестартует сеть — SSH-сессия оборвётся (роутер примет новый адрес), перезайдите на `http://192.168.0.1`.

- **WAN:** Network → Interfaces → `wan` → тип подключения (для МТС-оптики через ZTE — DHCP). После подключения WAN на роутере появится адрес из сети ZTE (например 192.168.1.7/16), шлюз 192.168.1.1.

### Wi-Fi (оба диапазона)

Важно: после прошивки **включены только устройства (`radio0`/`radio1`), а сами интерфейсы (`default_radio0`/`default_radio1`) идут с `disabled='1'`** — без включения секций SSID в эфир не появится, хотя радио будут «up». Включать нужно и то, и другое.

Скриптом по SSH (SSID и пароли — аргументами или интерактивно; дефолтные имена Netgear-2G/Netgear-5G):

```bash
sh /root/scripts/setup-wifi.sh Netgear-2G ПАРОЛЬ_минимум_8_символов Netgear-5G ПАРОЛЬ
# или интерактивно: sh /root/scripts/setup-wifi.sh
```

Скрипт включает оба радио И обе SSID-секции (главная ловушка прошивки), выставляет канал/режим/шифрование psk2 и перезагружает Wi-Fi.

Проверка: `wifi status` — у обоих радио `"up": true` и **непустой** массив `"interfaces"` с `ifname` (`phy0-ap0` / `phy1-ap0` — в OpenWrt 25.x имя интерфейса теперь в этом формате, не `wlan0`/`wlan1`).

Пояснения:
- `psk2` — совместимый WPA2. Если вся техника современная, лучше `sae-mixed` (WPA2/WPA3 одновременно). Уязвимость закрытого драйвера mt_wifi из заводских прошивок GL.iNet (декабрь 2026, обход WPA2/WPA3) в OpenWrt с открытым драйвером mt76 не воспроизводится.
- `HE20` на 2,4 ГГц — осознанный выбор (HE40 в многоквартирном доме чаще вредит). Flint 2 — Wi-Fi 6.
- Канал 5 ГГц — не-DFS (36/40/44/48 или 149–165): без паузы радар-ожидания при загрузке. `auto` может выбрать DFS-канал — будет минутная пауза.
- LuCI-путь: Network → Wireless → Edit → General (SSID), Wireless Security (ключ), Advanced (HT-режим, канал).

- Сначала задайте пароль root и только потом выпускайте роутер наружу.

## Шаг 4. Установка AmneziaWG

В OpenWrt 24.10+ вместо opkg используется менеджер пакетов **apk**. Всё выполняется в **PowerShell** на Windows (ssh и scp встроены). Команды для ПК — **однострочные**: переносы `\` из Linux-инструкций в PowerShell не работают.

### 4.1. Пакеты уже на роутере

install.ps1 (шаг 2.5) загрузил пакеты из packages/ в /tmp/. Если по какой-то причине их там нет — повторите `powershell -ExecutionPolicy Bypass -File tools\install.ps1 -Ip <IP>`. При первом подключении вопрос о fingerprint — ответьте `yes`.

### 4.2. Установка пакетов на роутере

Важно: **`apk add` требует рабочий WAN** — без сети он не сможет подтянуть зависимости (`kmod-crypto-lib-chacha20poly1305`, `kmod-crypto-lib-curve25519`, `kmod-udptunnel4/6`, `ip`, `resolveip`). Сначала подключите WAN и проверьте:

```bash
ping -c 2 8.8.8.8
```

Затем скриптом (apk сам разрешит зависимости):

```bash
sh /root/scripts/install.sh awg
```

```bash
reboot
```

Модуль ядра AmneziaWG подхватится при старте. Кстати, `curl` в базовой системе нет — скрипты обходятся встроенным `wget` (ru-update.sh использует его с откатом на curl, если тот установлен); при желании ставится `apk add curl`.

## Шаг 5. Настройка туннеля AmneziaWG

Лучший путь — не заполнять поля руками, а **загрузить конфигурационный файл** клиента: LuCI импортирует ключи, адрес, peer, endpoint и параметры обфускации одним действием. Без веб-интерфейса то же самое делает скрипт — `sh /root/scripts/awg-mgr.sh apply-conf /tmp/awg-client.conf` (см. 5.5): он приводит конфиг к «ровно одному пиру» с правильными галочками. Ручной ввод оставлен как запасной вариант.

### 5.1. Получите конфигурационный файл клиента

Файл `.conf` выдаёт приложение AmneziaVPN (Мои ключи → AmneziaWG → сохранить конфигурацию) или сам AWG-сервер. Формат — расширенный WireGuard:

```ini
[Interface]
PrivateKey = <приватный ключ клиента>
Address = 100.110.5.201/32
Jc = 6
Jmin = 10
Jmax = 80
S1 = 932
S2 = 330
H1 = <число>
H2 = <число>
H3 = <число>
H4 = <число>

[Peer]
PublicKey = <публичный ключ сервера>
PresharedKey = <psk, если есть>
Endpoint = 131.162.144.185:6184
AllowedIPs = 0.0.0.0/0
PersistentKeepalive = 25
```

Сохраните на ПК, например `awg-client.conf`.

Заметки:
- строку `DNS = ...` из конфига для роутера игнорируйте — на шлюзе DNS решает dnsmasq;
- поля обфускации (`Jc`/`Jmin`/`Jmax`/`S1`/`S2`/`H1`–`H4`) есть только в конфигах AmneziaWG; обычный WireGuard-конфиг без них тоже годится — тогда их можно не вписывать вовсе;
- значение `Address` может содержать и маску (`/32`), и несколько адресов через запятую — импорт примет как есть.

### 5.2. Импорт в LuCI

1. LuCI → Network → Interfaces → Add new interface → протокол **AmneziaWG** → имя `awg` → Create interface.
2. В General Settings нажмите **Load configuration…** (Import configuration) и выберите `awg-client.conf`. Автоматически заполнятся: Private key, IP Addresses, секция Peers (Public key, PresharedKey, Endpoint, Allowed IPs) и параметры обфускации, если они есть в файле.
3. Проверьте и поправьте то, что импорт не переносит:
   - `Bring up on boot` — включено; `Listen Port` — `random`;
   - у пира: галочка **Route Allowed IPs** — включена (без неё маршруты в туннель не появятся — классическая ловушка);
   - флажок **No Host Routes** — снят;
   - `Persistent Keep Alive` — 25 (или из конфига);
   - **после перевыпуска конфигурации** Load configuration ЗАМЕНЯЕТ секцию пира целиком: галочка **Route Allowed IPs** сбрасывается в «выкл», а `::/0` возвращается в Allowed IPs — после каждого нового импорта проверяйте оба пункта заново;
4. Сохранить → Save & Apply.
5. **IPv6:** если сервер не раздаёт IPv6 (проверка после первого подъёма: `ifstatus awg` → `ipv6-address: []`), уберите `::/0` из Allowed IPs пира — иначе IPv6-клиенты будут лезть в мёртвый туннель:

```bash
uci del_list network.@amneziawg_awg[0].allowed_ips='::/0'
uci commit network
ifdown awg && ifup awg
```

### 5.3. Ручной ввод (запасной вариант, если конфига нет)

- Private key клиента; IP Addresses из конфига сервера (например 100.110.5.201/32); Listen Port — `random`; Bring up on boot — включено.
- Peer: публичный ключ сервера, `Allowed IPs` = `0.0.0.0/0`, `Endpoint` = `адрес:порт`, Persistent Keep Alive 25, галочка **Route Allowed IPs** включена, No Host Routes — снят.
- Обфускационные параметры сервера впишите в поля интерфейса вручную: должны совпадать байт в байт, иначе туннель молча не поднимется. Базовый набор AmneziaWG 1.x — `Jc`, `Jmin`, `Jmax`, `S1`, `S2`, `H1`–`H4`; в AmneziaWG 2.x (пакет `luci-proto-amneziawg` 25.12.6) добавляются `S3`, `S4`, `I1`–`I5`, `HeaderProtectionKey`, `ContentPaddingAddition`, `RekeyAfterTime`, `RekeyTimeout`, `RejectAfterTime`, `KeepaliveTimeout`, `MaxHandshakeAttempts`, `RandomTrailers`, `DisableCookies`. Проще не заполнять руками, а применять `.conf` скриптом `awg-mgr.sh apply-conf` — он понимает оба набора.

### 5.4. Зона фаервола и проверка

Интерфейс `awg` включите в зону **wan** (LuCI → Network → Firewall → зона wan → Covered networks → +awg; либо):

```bash
uci add_list firewall.@zone[1].network='awg'
uci commit firewall
service firewall restart
```

Проверка: `awg show` — интерфейс, пира, свежий `latest handshake` (секунды) и ненулевой `transfer received`. Счётчики RX первое время отстают от TX (это keepalive); «молчаливая» несовместимость обфускации выглядит как RX, стремящийся к нулю.

Если хендшейка нет, а `ping -c 3 <адрес endpoint>` даёт 100% потерь — сервер недоступен целиком (это не обфускация): перевыпустите конфигурацию в Premium-кабинете и загрузите новую. Amnezia время от времени меняет адреса серверов — публичный ключ может остаться прежним, а endpoint смениться. Endpoint в примерах выше (131.162.144.185:6184) — как раз от перевыпуска 15.12.2026.

### 5.5. Включение/выключение AWG и замена конфигурации через SSH

**Скрипт awg-mgr.sh (SSH):**

```bash
sh /root/scripts/awg-mgr.sh off      # выкл: fail-open штатный, интернет остаётся через WAN-резерв (метрика 10)
sh /root/scripts/awg-mgr.sh on       # вкл
sh /root/scripts/awg-mgr.sh restart  # переподнять туннель
sh /root/scripts/awg-mgr.sh check    # состояние: хендшейк, маршруты, ping
```

Скрипт сам соблюдает паузы (ifdown асинхронен) и печатает итог. Если хендшейка нет, а маршрут вернулся — чёрная дыра: `ip route del default dev awg` (вернётся при следующем живом `ifup awg`).

**Панель LuCI:** Network → Interfaces → строка `awg` — кнопки **Restart** (переподнять), **Stop** (опустить), **Start** (поднять). На вкладке General Settings флажок **Bring up on boot** — автозапуск туннеля при загрузке роутера.

**Замена конфигурации через SSH — `awg-mgr.sh apply-conf`.** Скрипт читает файл .conf и сам приводит uci-секции к правильному виду, вплоть до обфускации. Полная замена (новые ключи/адрес) — это то, что раньше делали блоком uci-команд. Соответствие полей `.conf` и uci (справочно, если правите руками):

| Поле `.conf` | uci |
|---|---|
| PrivateKey | `network.awg.private_key` |
| Address | `network.awg.addresses` (список; несколько адресов через запятую — скрипт разложит) |
| Jc/Jmin/Jmax/S1/S2 | `network.awg.awg_jc`, `awg_jmin`, `awg_jmax`, `awg_s1`, `awg_s2` |
| S3/S4/I1–I5 | `network.awg.awg_s3`, `awg_s4`, `awg_i1`–`awg_i5` |
| HeaderProtectionKey / ContentPaddingAddition | `network.awg.awg_header_protection_key`, `awg_content_padding_addition` |
| RekeyAfterTime / RekeyTimeout / RejectAfterTime / KeepaliveTimeout / MaxHandshakeAttempts | `network.awg.awg_rekey_after_time`, `awg_rekey_timeout`, `awg_reject_after_time`, `awg_keepalive_timeout`, `awg_max_handshake_attempts` |
| RandomTrailers / DisableCookies | `network.awg.awg_random_trailers`, `awg_disable_cookies` |
| PublicKey | `network.@amneziawg_awg[0].public_key` |
| PresharedKey | `network.@amneziawg_awg[0].preshared_key` |
| AllowedIPs | `network.@amneziawg_awg[0].allowed_ips` |
| Endpoint | `network.@amneziawg_awg[0].endpoint_host` + `endpoint_port` |
| PersistentKeepalive | `network.@amneziawg_awg[0].persistent_keepalive` |
| DNS | игнорировать — DNS решает dnsmasq/AdGuard |

Префикс `awg_` — у пакета `luci-proto-amneziawg` 25.12.6 (так его читает `/lib/netifd/proto/amneziawg.sh`: `proto_config_add_string "awg_jc"…`); в старых сборках опции были без префикса (`network.awg.jc`). `awg-mgr.sh apply-conf` определяет префикс сам по файлу протокола — руками сверяйте `uci show network.awg` до и после.

```bash
scp -O awg-client.conf root@192.168.0.1:/tmp/          # с ПК
sh /root/scripts/awg-mgr.sh apply-conf /tmp/awg-client.conf
sh /root/scripts/awg-mgr.sh check
```

Важные правила (проверено 16.12):
- LuCI-импорт **ДОБАВЛЯЕТ** секцию пира: при двух пирах протокол снимает allowed_ips у одного в рантайме и маршруты теряются. Ровно один пир гарантирует `sh /root/scripts/awg-mgr.sh single` — запускайте его после каждого LuCI-импорта. Скрипт оставляет **живой** пир (по свежему хендшейку в `awg show awg`), а если живых нет — последний добавленный; при двух импортах разных конфигов рабочим может оказаться именно второй, поэтому «оставить первый» — неверно.
- Если сервер не раздаёт IPv6 (ifstatus awg даёт пустой `ipv6-address`), скрипт сам уберёт `::/0` из allowed_ips.
- DNS из .conf скрипт игнорирует — на шлюзе DNS решает dnsmasq/AdGuard (шаг 10).
- PrivateKey в выводах не печатается; старые параметры обфускации, которых нет в новом конфиге, скрипт удаляет (несовпадение даёт нулевой RX — см. «Диагностика»).
- Ловушка остаётся: `uci set` с неверным именем опции создаёт неиспользуемую опцию без ошибки — при ручных правках сверяйте `uci show` до и после.

## Шаг 6. Split tunnel: российский трафик напрямую (без VPN)

Механика: nft-таблица `inet rudirect` (свой файл, НЕ в /etc/nftables.d!) помечает пакеты к российским IPv4 меткой `0x10000` в prerouting и output; правило policy-routing `fwmark 0x10000 → таблица 100` (default через WAN) с приоритетом 29999 перехватывает RU-трафик раньше main-таблицы, куда netifd кладёт default туннеля. Зарубежный трафик идёт через main → `dev awg`.

**Критично знать:** nftables/fw4 включает файлы из `/etc/nftables.d/` ВНУТРИ своей таблицы `inet fw4` — отдельная `table inet rudirect { ... }` там вызывает «unexpected table» и fw4 отказывается перезапускаться. Поэтому таблица живёт в `/etc/ru-direct.nft` и загружается скриптом через `nft -f`. Скрипт перед применением делает самопроверку `nft -c -f` и откатывается, если файл кривой.

Установка: файлы уже на роутере (install.ps1, шаг 2.5). На роутере:

```bash
/etc/ru-direct.sh apply
/etc/ru-direct.sh check
```

Проверка результата:

```bash
ip route get 77.88.8.8 mark 65536   # ожидание: via <шлюз> dev eth1 — RU напрямую
ip route get 8.8.8.8                # ожидание: dev awg — зарубежное в туннель
ping -c 3 77.88.8.8 && /etc/ru-direct.sh check   # счётчик nft вырастет на 3
```

Внимание: `ip route get 77.88.8.8` **без** `mark` покажет main-таблицу (→ awg) и это НЕ ошибка — реальные пакеты получают метку в nft. Проверяйте всегда с `mark 65536`.

Правила переживают перезагрузку: init-скрипт `/etc/init.d/ru-direct` (START=99) и hotplug-хук `/etc/hotplug.d/iface/99-ru-direct` (реагирует на `ifup`, кроме VPN-интерфейсов) восстанавливают таблицу 100 и маршруты.

### Fail-open (рекомендуется, настраивается сразу после туннеля)

Netifd при подъёме AWG **заменяет** default-маршрут WAN в main-таблице своим (обе метрики 0 — срабатывает replace). Чтобы при падении туннеля интернет не пропадал, WAN-маршруту даётся резервная метрика 10 — обе строки живут в main, туннель приоритетен, при его падении трафик автоматически уходит напрямую:

```bash
sh /root/scripts/awg-mgr.sh fail-open
```

Проверка: `ip route show default` — две строки (`default dev awg` и `default via … dev eth1 … metric 10`).

Живой тест fail-open (кратко прервёт зарубежный трафик):

```bash
ifdown awg
sleep 5                      # пауза обязательна: ifdown асинхронный!
ip route get 8.8.8.8         # ожидание: via <шлюз> dev eth1
ping -c 2 8.8.8.8            # должен отвечать напрямую
ifup awg
sleep 15 && awg show         # хендшейк восстановился
```

Список обновляется по cron автоматически (шаг 9: `/etc/ru-update.sh` — с валидацией количества и откатом при сбое); вручную: скачайте свежий CIDR (https://scanitex.com/ru/resources/ip-ranges/ru), залейте в `/etc/ru-ipv4-cidr.txt` и повторите `/etc/ru-direct.sh apply`.

### Исключения: зарубежные подсети с прямым путём (ru-direct v8)

RU-список покрывает только российские подсети — всё остальное идёт в туннель, и некоторые хостинги (например, белорусские hoster.by) не отвечают на IP выхода VPN: сайт открывается с мобильного интернета и не открывается в сети роутера (таймаут). Пример: pcbridge.by → 87.232.64.19, Минск, Beltelecom/Hosterby.

С v8 скрипт поддерживает файл исключений `/etc/extra-cidr.txt`: его CIDR попадают в тот же nft-набор `ru_v4` и идут напрямую через WAN. Обновление RU-списка (ru-update.sh) исключения не трогает — их не придётся вписывать заново. Готовый список — 109 префиксов: 104 белорусских (ScaniteX + ipdeny, слито без пересечений; 87.232.64.19 покрывается 87.232.64.0/21), 3 подсети YouTube upload direct (`142.250.147.0/24`, `142.251.127.0/24`, `172.217.112.0/21` — только загрузка видео; просмотр остаётся в туннеле), `/32` API-шлюза модели `api.modeler.market` (111.88.227.182) и `/32` `api.deepseek.com` (3.173.21.63, CloudFront edge) — чтобы Hermes Agent/DeepSeek работал напрямую без VPN. IP шлюза и edge CloudFront могут меняться: проверять `nslookup api.modeler.market 192.168.0.1` / `nslookup api.deepseek.com 192.168.0.1`; весь пул CloudFront в исключения не добавлять.

Установка: файлы уже на роутере (install.ps1, шаг 2.5). На роутере:

```bash
sh -n /etc/ru-direct.sh        # синтаксическая проверка
/etc/ru-direct.sh apply        # в выводе: «Исключения: N префиксов из /etc/extra-cidr.txt»
/etc/ru-direct.sh check        # и строка «Исключения: подключён файл /etc/extra-cidr.txt»
ip route get 87.232.64.19 mark 65536   # ожидание: via <шлюз> dev eth1 — прямая
```

Важно: проверять только с `mark` — без метки `ip route get` по-прежнему покажет `dev awg`, и это НЕ ошибка: реальные пакеты получают метку в nft.

Ведение `/etc/extra-cidr.txt`:
- по строке CIDR IPv4; `87.232.64.19/32` — точечный хост; пустые и некорректные строки скрипт игнорирует с предупреждением в apply;
- CIDR не должны пересекаться между собой и с RU-списком (nft interval): если хост уже покрыт префиксом из списка, ничего добавлять не нужно; при пересечении правила не применятся — самопроверка `nft -c` откатит apply с сообщением об ошибке;
- если ранее статический маршрут добавлялся через uci (`network.@route[...]`) — теперь он избыточен: `uci show network | grep 87.232` → `uci delete network.@route[N]` → `uci commit network` → `/etc/init.d/network reload`;
- пересобрать актуальный список: свежие файлы с https://scanitex.com/ru/resources/ip-ranges/by/download/cidr и https://www.ipdeny.com/ipblocks/data/aggregated/by-aggregated.zone объединить и слить без пересечений, залить в `/etc/extra-cidr.txt`, повторить apply.

Удалить всё: `/etc/ru-direct.sh remove`.

Ограничения:
- список IPv4; российские IPv6 не покрываются (при желании список есть на том же ресурсе);
- DNS: если DNS-серверы российские — их трафик напрямую; запросы к внешним DNS уходят в туннель;
- альтернатива без IP-списков — Podkop (sing-box): маршрутизация по доменам, поддержка WG/AWG, внешние CIDR-списки с автозагрузкой.

## Шаг 7. Transmission: торренты на роутере, напрямую мимо VPN

Flint 2 (1 ГБ RAM) тянет transmission-daemon без труда. Скачивать можно только на USB-носитель — во внутреннюю память (128 МБ) писать нельзя. Схема: весь трафик демона идёт через WAN напрямую, туннель AmneziaWG для торрентов не используется.

### 7.1. Пакеты (SSH, нужен WAN)

```bash
sh /root/scripts/install.sh torrents
```

- В стабильных репозиториях 25.12.x демон называется просто `transmission-daemon` (проверено по индексу репозитория: transmission-daemon-4.1.3-r1); варианты `-openssl`/`-mbedtls` встречаются только в snapshot-сборках. Если имя не находится: `apk search transmission`.
- Если демон не стартует с ошибкой `jail: failed to load libpreload-seccomp.so` — доустановите `apk add procd-ujail procd-seccomp`.

### 7.2. USB-носитель

Вставьте флешку/диск в USB 3.0 порт, затем:

```bash
sh /root/scripts/transmission-setup.sh mount
```

Скрипт спросит подтверждение стирания («yes» — mkfs.ext4 сотрёт ВСЁ на разделе), смонтирует носитель, создаст дерево каталогов и пропишет автомонтирование в fstab.

Подкаталоги `resume`/`torrents`/`blocklists` внутри config_dir обязательны: init-скрипт создаёт их только когда сам создаёт config_dir; если папка уже была создана ранее, их нет — и демон выдаёт «Unable to save resume file: No such file or directory». Скрипт создаёт их всегда. Автомонтирование также видно в LuCI → System → Mount Points.

### 7.3. Настройка (LuCI или SSH)

Обязательно включите **Enabled** в разделе Global settings — без галочки демон не стартует, в логе будет «Transmission not enabled». Это наименее очевидная галочка, потому что она выглядит просто одной из настроек, а не переключателем сервиса.

**Вариант LuCI:** Services → Transmission → Enabled ✓, Config file directory `/mnt/sda1/torrents/transmission`, Run daemon as user/group `transmission` (подставляются по умолчанию), Download directory `/mnt/sda1/torrents/downloads`, Incomplete directory enabled ✓ с путём `/mnt/sda1/torrents/incomplete`. Save & Apply.

**Вариант SSH — полный эквивалент** (LuCI-страница — лишь оболочка над `/etc/config/transmission`):

```bash
sh /root/scripts/transmission-setup.sh config
```

Скрипт выставляет все опции (включая обязательный `enabled='1'`), создаёт каталоги, назначает права (`chown -R transmission:transmission` — init-скрипт назначает их только когда создаёт папки сам) и включает автозапуск. Пояснения:

- Boolean-опции этого пакета в UCI пишутся словами `true`/`false`: init-скрипт вставляет их значения в settings.json как есть, а `enabled` читается через config_get_bool.
- Если `uci show transmission` пуст или в конфиге несколько секций — запустите `sh /root/scripts/transmission-setup.sh config` ещё раз: секция создаётся только при её отсутствии; лишние пустые секции удаляйте (см. «Диагностика»).

Веб-интерфейс: `http://192.168.0.1:9091` — туда добавляются `.torrent`-файлы и magnet-ссылки. Для Rutracker нужен аккаунт (регистрация), сами `.torrent`-файлы скачиваются в браузере.

### 7.4. Напрямую, мимо VPN (встроено в ru-direct.sh v10)

Демон на OpenWrt работает от пользователя `transmission`. Скрипт ru-direct.sh **v10** при apply находит uid этого пользователя и создаёт отдельную nft-таблицу `torrentdirect`: весь трафик демона получает метку `0x2000`, а правило `ip rule` с приоритетом 50 направляет её в таблицу 260 → WAN напрямую. Итог: трекер, DHT и все пиры — включая зарубежных — идут напрямую, туннель не используется.

После apply v10 в таблице rudirect прежних «skuid»-правил больше не будет — они переехали в отдельную таблицу `torrentdirect`. Если до этого правила 0x2000 добавлялись вручную (16.12) — apply их заменит; проверьте, не осталось ли таблицы-дубля: `nft list tables`.

```bash
/etc/ru-direct.sh apply
/etc/ru-direct.sh check
```

В таблице 260 кроме `default via <шлюз> dev eth1` скрипт держит локальные маршруты: `192.168.0.0/24 dev br-lan` и `100.64.0.0/10 dev tailscale0` (если Tailscale поднят). Без них ответы демона клиентам LAN/Tailscale тоже получают метку 0x2000 и уходят в WAN — веб-морда `:9091` из LAN не открывается (таймаут соединения), хотя демон слушает порт. Проверка: `ip route show table 260` и `ip route get 192.168.0.231 mark 8192` (ожидание `dev br-lan`).

Ожидаемый результат:

- при apply — строка «Transmission найден (uid …): весь его трафик пойдёт напрямую, мимо VPN» (число может отличаться — скрипт определяет uid сам); если демон установлен, а пользователя transmission нет — предупреждение;
- во время качания счётчики таблицы torrentdirect растут — наглядное подтверждение, что пир-трафик идёт через WAN напрямую:

```bash
nft list chain inet torrentdirect out
```

Как быстро определить, куда идёт качание — два замера с интервалом 30–60 секунд во время активной загрузки:

1. `awg show awg` — смотрите строку `transfer`, повторите через минуту. Если RX вырос на сотни МБ — качание идёт ЧЕРЕЗ туннель (v10 не применён или демон работает от root). Если RX стоит на месте — путь прямой.
2. `nft list chain inet torrentdirect out` — счётчики (bytes/packets) заметно растут между замерами: рост = помеченный (прямой) трафик демона.
3. Точечно для конкретного пира: `ip route get <IP_пира> mark 8192` (0x2000) — ожидание `via 192.168.1.1 dev eth1`. Без `mark` ответ покажет awg — это норма, метка ставится только трафику демона (для RU-проверок метка остаётся 65536 = 0x10000).

- Если Transmission установлен позже последнего apply — просто повторите `/etc/ru-direct.sh apply`.
- Трекер Rutracker (`bt.t-ru.org`) российский — он и так ходил бы напрямую по списку RU-подсетей; правило v7 расширяет это на весь трафик демона.
- Заметка: при прямом качании пиры видят ваш реальный IP (адрес из сети ZTE). Входящие соединения ограничены двойным NAT ZTE — для скачивания это не критично, отдача (seeding) будет реже.

## Шаг 8. DLNA-сервер (minidlna): медиатека с USB на ТВ

Ставим minidlna (ReadyMedia) 1.3.3 — лёгкий DLNA/UPnP-сервер: раздаёт файлы как есть, без транскодирования, поэтому играет только то, что умеет сам ТВ (H.264 1080p WEB-DL понимают практически все). Трафик только внутри LAN — туннель AmneziaWG и скрипт RU-direct его не касаются.

### 8.1. Пакеты (SSH, нужен WAN)

```bash
sh /root/scripts/install.sh dlna
```

Если пакет не найден: `apk search minidlna`. После установки в LuCI появится раздел Services → miniDLNA — можно настраивать и там, имена опций те же.

### 8.2. Настройка через SSH

Фильмы уже лежат в `/mnt/sda1/torrents/downloads` (файлы от transmission — 644/755, пользователь minidlna прочитает их). Для вручную скопированного материала скрипт создаст отдельный каталог `/mnt/sda1/media`:

```bash
sh /root/scripts/minidlna-setup.sh
```

Скрипт выставляет enabled/friendly_name/db_dir на USB, убирает media_dir='/mnt' (иначе отсканируется весь носитель, включая недокачанные торренты), добавляет каталог торрентов и каталог ручного материала, назначает права базе и рестартует сервис.

Грабли шага 8:
- **enabled='1' обязателен** — как и у Transmission, init-скрипт молча не стартует демона без этой опции.
- **порт 8200 и интерфейс br-lan** — дефолт правильный; не очищайте `interface`: без него скрипт вообще не создаёт конфиг.
- **db_dir на USB** (`/mnt/sda1/minidlna`) — база переживёт перезагрузку и не съест внутреннюю память. Init-скрипт создаёт каталог и назначает права только если его нет; создали сами — сделайте `chown -R minidlna:minidlna /mnt/sda1/minidlna`.
- **`uci del_list media_dir='/mnt'`** — иначе minidlna отсканирует весь носитель целиком, включая каталоги торрентов с недокачанными файлами.
- Первый скан библиотеки занимает время (минуты на сотни файлов); с `inotify='1'` новые файлы подхватываются без рестарта.
- **Файрвол не трогаем**: DLNA работает внутри LAN (SSDP 1900/UDP + HTTP 8200/TCP), доступ из LAN открыт по умолчанию.

Проверка: на ТВ или смартфоне в списке DLNA-серверов появится «Flint2 DLNA». С роутера: `netstat -lnp | grep 8200` (TCP слушается) и `logread | grep minidlna`.

### 7.5. Проброс порта 51413 на ZTE-терминале (для отдачи, seeding)

Скачивание работает и без этого — пиры подключаются через исходящие соединения. Проброс нужен только для полноценной отдачи: чужие пиры смогут подключаться к вам сами.

0) **Сначала — белый ли у вас IP.** На ZTE (192.168.1.1; вход admin/admin, для МГТС-прошивок также известен сервисный аккаунт mgts/mtsoao) посмотрите WAN-адрес интернет-соединения и сравните с тем, что показывает 2ip.ru на ПК. Совпадает — публичный, проброс сработает; отличается или начинается на 100.x — CGNAT, проброс бесполезен, просите у провайдера публичный IP.
1) **На ZTE: закрепите IP за роутером** (привязка DHCP / резервирование по MAC): за MAC-адресом WAN-порта Flint 2 закрепите 192.168.1.7, чтобы адрес не менялся после перезагрузок.
2) **На ZTE: Приложение → Переадресация порта → Добавить**: включить ✓, имя `transmission`, протокол TCP/UDP, WAN-соединение — Internet (дефолт), WAN-порты 51413–51413, LAN IP 192.168.1.7, LAN-порты 51413–51413.
3) **На Flint 2 открыть порт в файрволе** (трафик будет входом на wan-зону, сам роутер):

```bash
sh /root/scripts/transmission-setup.sh firewall
```

4) **Проверка**: порт-чекер (check-host.net или 2ip.ru) с ПК — порт 51413 должен быть «открыт»; на роутере `netstat -tn | grep 51413` — появятся ESTABLISHED-соединения. В веб-морде Transmission у пиров в статусе будет видно входящие подключения.

RPC 9091 наружу не пробрасываем никогда. Туннель AWG и RU-direct на этот проброс не влияют.

## Шаг 9. Автоматизация: обновление RU-списка и бэкап по расписанию

У ScaniteX есть прямой файл со списком: https://scanitex.com/ru/resources/ip-ranges/ru/download/cidr — по строке на префикс, ~11 180 префиксов, чистый формат (проверено) — парсить страницу не нужно.

### 9.1. Скрипт обновления RU-списка (/etc/ru-update.sh)

Скрипт уже на роутере в /etc/ (кладёт install.ps1). Первый запуск:

```bash
sh -n /etc/ru-update.sh
/etc/ru-update.sh
```

Первый запуск заменит список с 8 534 агрегированных префиксов на 11 180 «сырых» — нормально: apply пересоберёт nft-набор. При сбое применения скрипт сам откатывается к прежнему списку.

### 9.2. Скрипт бэкапа конфига (/etc/backup.sh)

Скрипт уже на роутере в /etc/. Первый запуск:

```bash
sh -n /etc/backup.sh && /etc/backup.sh
```

В бэкап попадает /etc (включая настройки и список пакетов) — свежий архив на USB = быстрая точка восстановления. Хранятся последние 4 копии.

### 9.3. Планировщик (cron)

```bash
sh /root/scripts/cron-setup.sh
```

RU-список — понедельник 04:30, бэкап — воскресенье 03:00. Скрипт идемпотентен: повторный запуск не создаст дубликаты строк. То же самое видно и в LuCI: Система → Задачи по расписанию.

## Шаг 10. AdGuard Home — блокировка рекламы на уровне DNS всей сети

Бесплатная open-source программа (подписки нет, к Amnezia Premium отношения не имеет): DNS-запросы всех домашних устройств проходят через неё, реклама и трекеры отрезаются до выхода в интернет.

### 10.1. Установка

```bash
sh /root/scripts/install.sh adguard
/etc/init.d/adguardhome enable
/etc/init.d/adguardhome start
```

Бинарник /usr/bin/AdGuardHome, конфиг /etc/adguardhome/adguardhome.yaml (проверено 15.12.2026; путь задаёт UCI-опция config_file в /etc/config/adguardhome), рабочая папка /var/lib/adguardhome.

### 10.2. Освободить порт 53 — ДО мастера настройки

dnsmasq держит порт 53, из-за этого AdGuard не сможет к нему привязаться:

```bash
sh /root/scripts/dns-aguard.sh on
```

Скрипт выполняет 10.2 и команду из 10.3 (DHCP-опция 6) одним вызовом: порт 53 освобождается, а DHCP сразу продолжает рекламировать 192.168.0.1 — «слепое окно» без DNS минимизировано. До завершения мастера DNS в сети всё равно работать не будет — мастера проходите сразу же.

**Важно (исправлено 15.12):** с этого момента и до завершения шага 10.3 на роутере нет ни одного DNS-резолвера, а dnsmasq с отключённой DNS-частью **перестаёт рекламировать DNS-сервер в DHCP** (опция 6) — новые аренды приходят клиентам без DNS, и Windows на пустом списке стучится в 127.0.0.1, где никто не отвечает («Серверы по умолчанию недоступны», nslookup — Address: 127.0.0.1). Поэтому:
- выполняйте шаги 10.2 и 10.3 **одним заходом**, не прерываясь;
- если пришлось прерваться — верните DNS командой из «Граблей шага 10» ниже (и обновите аренду `ipconfig /renew` — до неё выданные аренды остаются без DNS).

### 10.3. Мастер настройки

Откройте http://192.168.0.1:3000 :
- **Панель управления**: слушать «Все интерфейсы», порт 3000.
- **DNS-сервер**: слушать «Все интерфейсы», порт 53.
- Придумайте логин и пароль панели.
- Поле называется **«Адреса серверов»** (в разделе «Upstream DNS-серверы»; в панели называется не «Верхние DNS», проверено 15.12.2026). Конфигурация с защитой от DNS-подмен провайдера (выверена на живом роутере 15.12.2026, механика — в 10.6):
  - **«Адреса серверов»**: только `https://9.9.9.9/dns-query` — DoH Quad9 (выверено 16.12.2026). Запросы к 9.9.9.9 идут по закреплённому прямому маршруту через WAN (`sh /root/scripts/dns-aguard.sh direct-route` — после мастера) и зашифрованы: провайдер не может подменить ответы для заблокированных доменов, а DoH-канал не зависит от состояния туннеля. С апстримом 1.1.1.1 через awg так было не всегда: при деградации туннеля DoH не укладывался в таймаут, AGH уходил на провайдерский резерв с заглушками — каскад 16.12 именно об этом.
  - **«Резервные DNS-серверы»**: `192.168.1.1` — DNS терминала провайдера, подхватывается только при недоступности основного апстрима: при мёртвом туннеле DNS остаётся живым (каскад 15.12.2026 не повторится).
  - **«Время ожидания ответов от upstream-серверов»**: 2 с — чтобы при чёрной дыре туннеля резервный подхватывался быстро, а не после 10 секунд ожидания.
  - Режим upstream — любой (при одном апстриме в «Адреса» режим ни на что не влияет).
  - ⚠ НЕ ставьте МГТС-DNS в «Адреса серверов» рядом с DoH и не включайте «Параллельные запросы» для связки DoH+МГТС: при параллельном побеждает самый быстрый ответ, а подменённые RKN-ответы приходят первыми.
  - ⚠ Встроенный «Тест upstream серверов» может выдать «прошёл проверку синтаксиса, но не прошёл тест» для ОБЕИХ серверов — ложное срабатывание: тест строже реальности (первый DoH-запрос через туннель делает TCP+TLS handshake и может не уложиться в таймаут; живой 192.168.1.1 он тоже отверг). Решает живая проверка `nslookup <домен> 192.168.0.1`, а не тест панели.
  - Для dnsmasq-варианта (10.5) шифрованного пути нет — там остаётся МГТС-апстрим, и цена — видимость всех DNS-запросов провайдеру.
- **Сохранение блокируется мёртвым апстримом:** при сохранении AdGuard тестирует все серверы из списка; не прошедший тест (например, DoH через лежащий туннель — тост «прошёл проверку синтаксиса, но не прошёл тест») не даст применить изменения. До восстановления туннеля удалите мёртвый зарубежный апстрим — вернёте позже.
- Если `http://192.168.0.1:3000` сразу открывает панель управления, а не мастер, — AdGuard уже настроен: мастер пропускается, переходите к апстримам и DHCP-опции.
- **Без следующей команды DHCP-клиенты не получат DNS вообще**: dnsmasq с отключённой DNS-частью не рекламирует опцию 6, а AdGuard адреса по DHCP не раздаёт:

```bash
sh /root/scripts/dns-aguard.sh dhcp-option
```

(dns-aguard.sh on уже добавил эту опцию — команда идемпотентна.)

### 10.4. Проверка

```bash
netstat -lnp | grep :53     # строки с AdGuardHome
```
С ПК: `nslookup ya.ru 192.168.0.1` — ответ приходит; в панели наполняется журнал запросов. Если nslookup перед ответом выдаёт пару «DNS request timed out» — это косметика самого nslookup: реальную задержку проверьте в PowerShell `Measure-Command { Resolve-DnsName ya.ru -Server 192.168.0.1 -Type A }` (проверено 15.12.2026: 31 мс при «таймаутах» nslookup). **Обязательная проверка DHCP:** в PowerShell `ipconfig /renew`, затем `ipconfig /all` — должна быть строка «DNS-серверы: 192.168.0.1» (у простого `/renew` строки DNS нет); если её нет — не выполнена команда dhcp_option из шага 10.3. Реклама пропадёт в телефонах и ТВ — эффект заметите сразу. **После смены DNS-пути обязательно флашьте DNS-кэш на клиентах: в PowerShell `ipconfig /flushdns` (проверено 16.12: браузер держал кэш заглушек МГТС — сайт не открывался, хотя DNS уже был исправлен).**

### 10.5. Вариант без AdGuard: живучий DNS на dnsmasq (проверено 15.12.2026)

Если блокировщик не нужен (или отложен на потом), резольвером роутера остаётся dnsmasq. Главное — отвязать его список серверов от туннеля: по умолчанию dnsmasq берёт DNS-серверы из конфига туннеля (`/tmp/resolv.conf.d/resolv.conf.auto`), и при смерти туннеля все запросы уходят в никуда. Живучая конфигурация:

```bash
sh /root/scripts/dns-survival.sh on
sh /root/scripts/dns-survival.sh check
```

- `noresolv='1'` запрещает dnsmasq читать системный список — DNS больше не зависит от туннеля.
- `192.168.1.1` — DNS терминала провайдера: отвечает, пока жив канал. Внешний порт 53 у ряда провайдеров фильтруется (у МГТС `nslookup … 77.88.8.8` не проходит — Яндекс-DNS как апстрим на таком канале не годится).
- dnsmasq кэширует ответы: первый запрос медленный, остальные мгновенные.
- Цена: провайдер видит все DNS-запросы. Шифрованный вариант — DoH-upstream в AdGuard Home — отдельная настройка.

Вернуть AdGuard позже: выполните шаги 10.2–10.4 целиком (10.1 пропускайте, если пакет уже стоит).

Грабли шага 10:
- **Сеть осталась без DNS (на ПК «Серверы по умолчанию недоступны», nslookup — Address: 127.0.0.1)** — мастер не завершён, сервис упал, или прервано между 10.2 и 10.3. Откат: `sh /root/scripts/dns-aguard.sh off` (вернёт порт 53 dnsmasq'у и остановит AdGuard; затем `ipconfig /renew` на клиентах). Нюанс: dnsmasq при port=0 не рекламирует DNS в DHCP, поэтому уже выданные аренды остаются без DNS до конца срока аренды (12 ч) — после отката обновите их: `ipconfig /renew` на Windows (или переподключите сеть на устройстве).
- **Мастер ругается, что порт 53 занят** — dnsmasq ещё держит порт: пропущен шаг 10.2.
- **AdGuard запущен, но панель :3000 недоступна и DNS не отвечает** — при занятом порте 53 AdGuard не «ругается», а умирает в crash loop (проверено 15.12.2026: веб биндится на 0.0.0.0:3000 и UDP 53, на TCP 53 — «address already in use» → fatal, процесс гибнет целиком, серия падений). Диагностика: `logread | grep -i adguard | tail` — видна серия падений; лечение — шаг 10.2 и запуск AdGuard заново.
- **`udhcpc: no lease, failing` в logread при каждом рестарте dnsmasq** — шум-артефакт, не дефект: адрес на WAN сохраняется, DHCP работает. Игнорировать.
- AdGuard не пересекается с RU-direct: блокировка DNS и маршрутизация независимы.
- В фиде есть luci-app-adguardhome — не устанавливайте: панель самого AdGuard Home покрывает всё, а локализации у того приложения нет.

### 10.6. Целостность DNS-ответов и шифрованный апстрим (проверено 15.12.2026)

DNS-ответы по умолчанию передаются открытым текстом и криптографически не защищены: узел на пути между клиентом и резольвером может перехватить запрос и вернуть изменённый ответ — с подставным адресом или вовсе без ответа. Результат выглядит как «сайт не открывается, хотя туннель жив»: браузер получает от апстрима адрес, отличный от того, что возвращает публичный резольвер, и соединение уходит не туда.

**Проверка (2 минуты):**

```bash
# на роутере — ответ публичного резольвера через туннель (запись X0):
nslookup <домен> 1.1.1.1
```

```powershell
# на ПК, VPN-клиент выключен:
ipconfig /flushdns
nslookup <домен> 192.168.0.1
```

Сравнить адреса. Совпали — DNS не при чём, смотрите маршрут и соединение (`ip route get <адрес>` на роутере). Различаются — не спешите с выводом: разные резольверы могут легитимно отдавать разные адреса одного CDN. Признак изменённого ответа — адрес, на котором сайт не открывается вовсе, тогда как через публичный резольвер (X0) он работает: в этом случае клиенты сети получают не тот адрес.

**Решение** — шифрованный апстрим из шага 10.3 (DoH): канал резольвера защищён, ответы доходят неизменными, а при недоступности основного апстрима каскад падает на резервный провайдерский — DNS сети не умирает. После применения повторите `nslookup <домен> 192.168.0.1` — адрес должен совпасть с X0. Для dnsmasq-варианта (10.5) шифрованного пути нет — там остаётся открытый апстрим со всеми его ограничениями.

## Шаг 11. Samba — сетевая папка с USB на ПК и телефонах

Диск роутера виден в проводнике Windows и на Android как обычная папка: бросили файл с ПК — он сразу доступен DLNA-серверу и Transmission.

### 11.1. Установка и права

```bash
sh /root/scripts/install.sh samba
sh /root/scripts/samba-setup.sh
```

chmod 777 нужен, чтобы запись без логина работала в корень диска; новые файлы и папки получат нормальные маски (0664/0775). Оба действия делает скрипт (идемпотентно).

### 11.2. Шара

Шара `storage` уже настроена скриптом в 11.1. Другое имя: `sh /root/scripts/samba-setup.sh имя-шары` (идемпотентно — дубля не создаст). То же самое есть в LuCI: Сервисы → Network Shares.

### 11.3. Доступ

- Windows: проводник → `\\192.168.0.1\storage`. Автообнаружение может не сработать (wsdd2 не ставили) — вбейте путь руками.
- Android: файловый менеджер с поддержкой SMB → 192.168.0.1, шара storage, вход гостем.
- Монтировать эту папку как рабочую для монтажа 4K в Premiere не стоит — качайте на ПК локально; для хранения и просмотра — идеально.

## Шаг 12. SFTP — нормальный доступ к файлам с ПК

```bash
sh /root/scripts/install.sh sftp
```

Всё: Dropbear сам подхватит /usr/libexec/sftp-server. В WinSCP выбирайте протокол SFTP, хост 192.168.0.1, root. Прежний обход `scp -O` продолжает работать, но больше не обязателен.

## Шаг 13. vnstat — учёт трафика по интерфейсам

В 25.12.6 два пакета: vnstat (1.18, старый) и vnstat2 (2.13, современный). Ставим vnstat2 — он конфликтует со старым vnstat, ставить нужно только его. Init-скрипт называется vnstat (внутри — vnstatd 2.x), интерфейсы задаются через UCI.

```bash
sh /root/scripts/install.sh vnstat
sh /root/scripts/vnstat-setup.sh
```

Скрипт добавляет интерфейсы eth1/awg/br-lan и включает сервис (идемпотентно).

Просмотр: `vnstat` (сводка), `vnstat -d` (по дням), `vnstat -i eth1` / `vnstat -i awg` / `vnstat -i br-lan`. В LuCI: Статистика → vnStat.
Интерпретация: eth1 — весь интернет-трафик; awg — сколько уходит через туннель; br-lan — локальный обмен (DLNA, Samba).

## Шаг 14. Tailscale — домашняя сеть в кармане

Удалённый доступ с телефона или ноутбука к вашей сети из любой точки мира. Работает за двойным NAT и CGNAT без пробросов портов — свои релеи Tailscale.

### 14.1. Установка и вход

```bash
sh /root/scripts/install.sh tailscale
sh /root/scripts/tailscale-setup.sh up
```

Скрипт создаст зону файрвола (14.3) и запустит `tailscale up --advertise-routes=192.168.0.0/24 --accept-dns=false`; в выводе появится ссылка входа.

В выводе появится ссылка вида https://login.tailscale.com/a/… — откройте её на ПК и войдите (Google/Microsoft/GitHub). Роутер появится в консоли https://login.tailscale.com/admin/machines.

**--accept-dns=false обязателен** — скрипт задаёт его сам: без него Tailscale попытается перехватить DNS роутера и конфликтует с AdGuard Home (шаг 10).

### 14.2. Одобрить маршрут — самая частая грабля

В консоли admin/machines найдите роутер → «…» → Edit route settings → включите использование subnet routes (192.168.0.0/24) → Save. Без одобрения маршруты на телефоне не появятся — это не баг роутера.

### 14.3. Файрвол: пропустить tailscale-трафик в LAN

Зону и forwarding уже создал `tailscale-setup.sh up` (подкоманда firewall); блок ниже — справочно:

```bash
uci add firewall zone
uci set firewall.@zone[-1].name='tailscale'
uci set firewall.@zone[-1].input='ACCEPT'
uci set firewall.@zone[-1].output='ACCEPT'
uci set firewall.@zone[-1].forward='ACCEPT'
uci set firewall.@zone[-1].masq='1'
uci add_list firewall.@zone[-1].device='tailscale0'
uci add firewall forwarding
uci set firewall.@forwarding[-1].src='tailscale'
uci set firewall.@forwarding[-1].dest='lan'
uci commit firewall
/etc/init.d/firewall restart
```

### 14.4. Проверка

На телефоне поставьте приложение Tailscale, войдите тем же аккаунтом, включите — откройте http://192.168.0.1:9091 (Transmission) в мобильном браузере.

Грабли шага 14:
- `tailscale up` жалуется на отсутствие TUN: `apk add kmod-tun` и перезагрузка роутера.
- Tailscale и AmneziaWG независимы: трафик с телефона идёт через сеть Tailscale, туннель awg и RU-direct его не касаются.
- По умолчанию интернет с телефона ходит напрямую, а не через ваш дом; если захотите «весь интернет через дом» — опция `--advertise-exit-node` плюс настройка на клиенте.

## Шаг 15. Веб-сервер: nginx + PHP-FPM + MariaDB (свой сайт на роутере)

Лёгкий стек для частного сайта: nginx на порту 8080 (80/443 заняты uhttpd/LuCI), PHP 8.4 через php8-fpm (FastCGI-сокет), база MariaDB 11.8 с каталогом данных на USB. MariaDB — форк MySQL: по протоколу и API совместим, клиенты `mysql`/`mysqldump` и PHP-модули mysqli/pdo-mysql работают без переделок. Сайт наружу не открываем: доступ из LAN и через Tailscale (шаг 14). Внутренняя память роутера мала (~128 МБ свободно) — сама установка займёт ~50 МБ, это нормально, но база и файлы сайта — только на USB.

### 15.0. Проверки перед установкой

```bash
free -m
apk search -v nginx | head -5
apk search -v php8 | grep -E "mod-ctype|mod-filter|mod-dom|mod-simplexml|mod-session|mod-iconv|mod-opcache|mod-gd"
```

- `free -m` — запомните `available`: после установки сравните. Ориентир: MariaDB держит в памяти ~100–250 МБ (буферы), php-fpm ~20–40 МБ, nginx ~5–10 МБ.
- Отдельного пакета `nginx` в фиде нет — ставится полная сборка `nginx-full` (она уже в команде установки ниже), lighttpd не нужен.
- Если из третьей команды не нашёлся какой-то модуль — apk в install.sh web откажется ставиться целиком: вычеркните имя из набора в /root/scripts/install.sh (раздел web).

### 15.1. Установка

```bash
sh /root/scripts/install.sh web
```

Скрипт ставит весь набор (включая `mariadb-server`, который подтянет `mariadb-server-base` — init-скрипт и пользователь `mariadb` — и клиентскую библиотеку; `mariadb-server-extra` содержит `mariabackup`) и печатает свободную память до установки. Если apk отказался («unable to select packages») — одно из имён не нашлось в фиде: проверьте `apk search -v <имя>` (см. 15.0).

Отдельного пакета `nginx` в фиде нет (проверено поиском 14.12) — используется полная сборка `nginx-full` (nginx-full-1.30.7-r1): в ней уже есть всё нужное, включая mime.types и fastcgi_params.

### 15.2. PHP-FPM: сокет, пользователь, часовой пояс — webstack-setup.sh

```bash
sh /root/scripts/webstack-setup.sh all
```

Скрипт найдёт конфиги (пути зависят от сборки) и внесёт все исправления прежнего ручного варианта, печатая найденные пути и результаты проверок:

- `listen` в www.conf → unix-сокет `/run/php8-fpm.sock`. Важный нюанс: сам сокет создаёт мастер-процесс FPM от root, а владелец задаётся опциями `listen.owner`/`listen.group` — по умолчанию root:root, и воркеры nginx (nobody) к такому сокету не подключатся (502); скрипт ставит `nobody:nogroup`. Если nogroup отсутствует и FPM ругается «cannot get gid for group nogroup» — замените строку на `listen.mode = 0666`.
- пользователь пула: пользователя `nginx` пакетами OpenWrt не создаётся — встроенный `nobody` (группа `nogroup`).
- php.ini: `doc_root` закомментирован (для FPM путь берётся из SCRIPT_FILENAME — иначе «No input file specified.»), часовой пояс `Europe/Moscow`, лимиты загрузок 512M.
- opcache отключён (`/etc/php8/20_opcache.ini`): в этой ARM-сборке он роняет воркеры FPM сигфолтом на первом выполнении PHP; в CLI тот же PHP работает (`php-cli -v`) — падает только FPM.
- модули PHP грузятся не из php.ini, а из `/etc/php8/*.ini` (список: `php-cli --ini`); CLI-бинарь называется `php-cli`, имени `php8` не существует.
- после рестарта скрипт печатает `ls -l /run/php8-fpm.sock` — владелец должен смениться на nobody:nogroup.

### 15.3. nginx: конфиг на 8080, корень сайта на USB — то же в webstack-setup.sh

Уже в составе `webstack-setup.sh all`: nginx переводится на 8080 (80/443 заняты uhttpd/LuCI), UCI-генератор выключается (`uci_enable=false` — иначе он попытается поднять свой сервер на 80 и nginx не стартует), конфиг пишется в /etc/nginx/nginx.conf (корень сайта `/mnt/sda1/www`, логи в /var/log/nginx, `client_max_body_size 512m`), при отсутствии в сборке `fastcgi_params` скрипт создаёт его сам. Затем `nginx -t` (ожидание «syntax is ok» и «test is successful»), enable, restart и проверка — в выводе будет LISTEN на 0.0.0.0:8080.

### 15.4. MariaDB: каталог данных на USB — то же в webstack-setup.sh

Уже в составе `webstack-setup.sh all`: каталог данных переносится на USB (`/mnt/sda1/mariadb`, chown под пользователя mariadb), datadir вписывается в `/etc/mysql/conf.d/50-server.cnf` (конфиги пакета: `my.cnf` — только заголовок и `!includedir`; `60-galera.cnf` не мешает — всё закомментировано), сервис включается (`mysqld.general.enabled='1'` — без опции init-скрипт молча не стартует; опция `init '1'` — при первом старте сам создаёт системные таблицы и делает chown). Первый старт занимает 10–30 секунд; скрипт проверяет прослушивание 3306, а если init не инициализировал базу — сам запускает `mariadb-install-db --user=mariadb --datadir=/mnt/sda1/mariadb` и рестартует. Warning'и при первом старте («--innodb-file-per-table is deprecated», «Could not open mysql.plugin table») — безвредны: второй возникает во время инсталляции, до создания системных таблиц.

### 15.5. Безопасность MariaDB и база под сайт — webstack-setup.sh

```bash
sh /root/scripts/webstack-setup.sh secure
sh /root/scripts/webstack-setup.sh db
```

`secure` делает «безопасную установку» (эквивалент ответов `mysql_secure_installation`, проверено на живом роутере, MariaDB 11.8): анонимы удалены, root только локально (ходит через unix-сокет без пароля), test-база удалена. `db` создаст базу `web` (utf8mb4_unicode_ci) и пользователя `web`@`localhost` — пароль скрипт спросит интерактивно, в файлах не хранится. Пользователь `web` получает права только на свою базу — скрипты, ошибочно подключённые с чужими правами, получат «Access denied», это норма.

### 15.6. Проверка связки

```bash
echo '<?php phpinfo(); ?>' > /mnt/sda1/www/index.php
```

В браузере откройте http://192.168.0.1:8080/ — должна открыться страница phpinfo; в ней ищите секции mysqli и pdo_mysql.

Тест базы уже создан скриптом (`webstack-setup.sh db` записал dbtest.php). Откройте http://192.168.0.1:8080/dbtest.php — ожидание «mysqli OK: …». После проверки удалите: `rm /mnt/sda1/www/dbtest.php`.

Если ответ «FAIL: No such file or directory» — MariaDB слушает только unix-сокет: возьмите путь из `grep -n "socket" /etc/mysql/conf.d/*.cnf` и укажите его шестым аргументом mysqli: `new mysqli(null, "web", "ПАРОЛЬ", "web", null, "/путь/сокета.sock")`. Либо сообщите — включим TCP-прослушивание в конфиге.

### 15.7. Доступ и остановка

- Сайт: http://192.168.0.1:8080/ из LAN; с телефона через Tailscale — тот же адрес (subnet route уже одобрен, шаг 14.2).
- 8080 и 3306 наружу не пробрасывать.
- Вернуть память, если сайт не нужен прямо сейчас: `/etc/init.d/nginx stop` (+`disable`), `/etc/init.d/php8-fpm stop`, `/etc/init.d/mariadb stop`.
- Если MariaDB покажется тяжёлой, а база маленькая — альтернатива без отдельного сервиса: `apk add php8-mod-pdo-sqlite` и SQLite-файл рядом с сайтом.

### Грабли шага 15

- **nginx не стартует: «bind() to 0.0.0.0:80 failed»** — UCI-генератор ещё активен или в конфиге остался listen 80: `uci show nginx` (uci_enable должен быть false) и `grep -rn "listen 80" /etc/nginx`.
- **«cannot get uid for user 'nginx'» при старте php-fpm** — пользователя nginx в OpenWrt не создаётся: в www.conf и nginx.conf задан `nobody` (группа `nogroup`), это штатный встроенный пользователь (исправлено 14.12).
- **502 Bad Gateway** — php-fpm не запущен или путь сокета не совпал: `ls -l /run/php8-fpm.sock` и сравните с `fastcgi_pass`; если сокет принадлежит root:root — в www.conf не заданы `listen.owner`/`listen.group`, добавьте их (шаг 15.2) и перезапустите php-fpm.
- **«Access denied» в dbtest** — неверный пароль пользователя web или нет грантов: повторите GRANT-блок; пользователь должен быть `web`@`localhost`.
- **MariaDB не поднимается после перезагрузки** — проверьте, смонтирован ли USB: `df -h /mnt/sda1`. Если носитель подтягивается позже сервиса — сообщите, добавлю задержку в init-скрипт.
- **Память кончилась** — `free -m` до/после; снизьте worker_processes nginx до 1 и не ставьте лишние php-модули.
- **apk отказался устанавливать («unable to select packages»)** — одно из имён не нашлось в фиде: проверьте `apk search -v <имя>` и вычеркните его из команды.
- **«getgrnam(\"nobody\") failed» при `nginx -t`** — в OpenWrt в /etc/group нет группы nobody (есть nogroup), а строка `user nobody;` ищет группу с тем же именем. Правильная строка: `user nobody nogroup;`.
- **«Command failed: Not found» при `/etc/init.d/nginx restart`** — причуда procd: несмотря на ошибку, демон может подняться. Проверяйте фактический запуск: `netstat -tlnp | grep 8080`.
- **502 Bad Gateway, а в /var/log/php8-fpm.log «child … exited on signal 11 (SIGSEGV)»** — включённый opcache роняет воркеры FPM на первом выполнении PHP (секция opcache в phpinfo читает SHM, который в FPM-контексте не инициализируется на этой ARM-сборке). Лечение: закомментировать `zend_extension` в `/etc/php8/20_opcache.ini` (шаг 15.2) и перезапустить php-fpm. Диагностический ключ: в CLI тот же PHP работает (`php-cli -v`, `php-cli /mnt/sda1/www/index.php`) — падает только FPM.
- **«No input file specified.» от FPM при рабочем статическом контенте** — в php.ini задан doc_root, не совпадающий с корнем nginx. Для FPM doc_root должен быть закомментирован (шаг 15.2): путь берётся из SCRIPT_FILENAME.
- **CLI-бинарь называется `php-cli`** (имени `php8` не существует): `php-cli -v` покажет версию и opcache, `php-cli --ini` — какие ini-файлы грузятся.

## Диагностика: грабли, на которые реально наступили

Быстрая сводка всех проверок одним вызовом: `sh /root/scripts/status.sh` — система, USB, связность, маршруты, туннель, DNS (с детектором заглушек МГТС), сервисы, порты, cron.

- **«No Such file or directory» при scp** — не та папка или многострочная команда в PowerShell. Все команды на ПК — одной строкой.
- **`/usr/libexec/sftp-server: not found`** — Dropbear без SFTP; `scp -O`.
- **apk не находит зависимости** — WAN не поднят: подключите WAN, проверьте `ping 8.8.8.8`, затем `apk update` и повторите установку.
- **fw4 отказывается рестартовать («The rendered ruleset contains errors»)** — в `/etc/nftables.d/` не место чужим таблицам; в исправленной версии скрипта таблица живёт в `/etc/ru-direct.nft`. Старый битый файл из nftables.d скрипт удаляет сам при apply.
- **«ОШИБКА: WAN не поднят/не найден» при apply** — netifd занял default в main своим awg-маршрутом. Скрипт v6 делает fallback: шлюз и интерфейс берутся из `ifstatus wan` (поля `nexthop` и `l3_device` — поля `gateway` там нет!). Либо настройте fail-open (метрика 10 выше) — тогда non-VPN default всегда виден.
- **RU-трафик уходит в туннель** — таблица 100 содержит `dev awg` (наследие ранней версии скрипта): `ip route replace default via <шлюз> dev eth1 table 100`, затем `apply` свежим скриптом.
- **В `awg show awg` два пира: один с `allowed ips: (none)` и `0 B received`, второй рабочий** — повторный импорт конфига в LuCI добавил секцию пира, а не заменил её. Запустите `sh /root/scripts/awg-mgr.sh single`: свежий скрипт оставит пир с живым хендшейком (старый вариант оставлял первый попавшийся и мог убить рабочий туннель).
- **После `apply-conf` туннель не поднялся, а в `uci show network.awg` параметры обфускации не изменились** — опции записаны без префикса `awg_` (или наоборот): пакет 25.12.6 читает `awg_jc`/`awg_s3`/`awg_i1`… Проверьте `uci show network.awg | grep -E 'jc|s1|h1'`; `awg-mgr.sh apply-conf` v1.1 определяет префикс по `/lib/netifd/proto/amneziawg.sh` автоматически.
- **Интерфейсы AWG поднялись, а в `ip rule` нет правила туннеля** — не включена галочка **Route Allowed IPs** у пира: `uci set network.@amneziawg_awg[0].route_allowed_ips='1'`, commit, `ifdown awg && ifup awg`.
- **`ifdown awg` и сразу `ip route get` показывает старый путь** — ifdown асинхронен, делайте `sleep 5` перед проверкой.
- **Нужен быстрый fail-open без ifdown** — удалите default туннеля: `ip route del default dev awg`; проверьте `ip route get 140.82.121.4` (ожидаю `via 192.168.1.1 dev eth1`). Восстановление: `ifup awg` — маршрут вернётся, но при мёртвом туннеле он снова станет чёрной дырой: перед этим проверьте свежий хендшейк в `awg show awg`.
- **Хендшейка нет, RX ≈ 0, TX растёт** — параметры обфускации (Jc/Jmin/Jmax/S1/S2/H1–H4) не совпадают с серверными.
- **curl: not found** — его нет в базе: `apk add curl`.
- **«Transmission not enabled» в логе при работающем демоне** — в `/etc/config/transmission` есть лишняя пустая секция (обычно после повторного `uci add`): init-скрипт обрабатывает все секции по очереди и ругается на пустые. Должна быть ровно одна секция: проверьте `uci show transmission`, дубликат удалите (`uci delete transmission.<id>`, затем `uci commit transmission`).
- **Демон работает от root, а не от transmission** (в `ps w` колонка владельца — root) — в секции не заполнены user/group; скрипт не найдёт uid и предупредит, а качание пойдёт через VPN. Проверка: `uci show transmission | grep -E "user|group"`.
- **«Error: Unable to save resume file: No such file or directory» в веб-морде, торренты на 0%** — в config_dir нет подкаталогов `resume`/`torrents`/`blocklists` (init-скрипт создаёт их только если сам создаёт config_dir) либо носитель отмонтировался. Проверьте `df -h /mnt/sda1`, создайте каталоги (`mkdir -p /mnt/sda1/torrents/transmission/resume /mnt/sda1/torrents/transmission/torrents /mnt/sda1/torrents/transmission/blocklists`), затем `chown -R transmission:transmission /mnt/sda1/torrents`, `/etc/init.d/transmission restart` и снова Start в веб-морде.
- **Веб-морда Transmission (`http://192.168.0.1:9091/transmission/web/`) не открывается, соединение висит до таймаута** — демон работает и слушает 9091 (`netstat -tlnp | grep 9091`), файрвол пропускает (`tcp dport 9091 accept`), но ответы демона LAN-клиентам не доходят: метка торрентов 0x2000 уводит их в таблицу 260, где был только `default via <шлюз> dev eth1`, и ответ уходил в WAN. Лечение: обновлённый `ru-direct.sh` (v10) добавляет в таблицу 260 `192.168.0.0/24 dev br-lan` и `100.64.0.0/10 dev tailscale0`; применить `/etc/ru-direct.sh apply`. Проверка: `ip route get <IP_ПК> mark 8192` должен показать `dev br-lan`, затем `curl -I http://192.168.0.1:9091/transmission/web/` → HTTP 200. Заодно убрать старую ручную таблицу-дубль, если осталась: `nft delete table inet torrent`.
- **Скорость низкая, хотя путь прямой** — счётчики таблицы `torrentdirect` учитывают только исходящий трафик демона (ACK, запросы, отдача): при скачивании 4 ГБ там будет лишь ~300 МБ — это норма, а не «потеря». Скорость качания диктует сворм: Inspector → Peers (сколько сидов и с какими каналами). Контрольный тест — заведомо популярная раздача с большим числом сидов.
- **Сворм большой (сотни/тысячи сидов), а скорость всё равно средняя** — это норма: суммарный аплинк сидов делится между всеми личерами. Роутерный рычаг — больше одновременных подключений: `uci set transmission.@transmission[0].peer_limit_per_torrent='150'`, `uci set transmission.@transmission[0].peer_limit_global='500'`, `uci commit transmission`, `/etc/init.d/transmission restart`. Дополнительный контроль — та же раздача в клиенте на ПК: если и там столько же, скорость даёт сворм, а не схема.
- **DLNA-сервер не виден на ТВ** — демон не запущен (enabled='1' в `/etc/config/minidlna`, затем `/etc/init.d/minidlna restart`) или ТВ подключён к гостевой сети. Проверка: `netstat -lnp | grep 8200`, `logread | grep minidlna`.
- **На ТВ файл не проигрывается** — DLNA не транскодирует: нужен кодек, который умеет сам телевизор (HEVC 4K есть не у всех моделей).
- **После AdGuard Home сеть без DNS** — мастер не завершён или сервис упал: откат — `sh /root/scripts/dns-aguard.sh off`.
- **Windows не открывает \\192.168.0.1\storage** — автообнаружение может не показывать роутер: вбейте путь руками. Запись не идёт — проверьте `chmod 777 /mnt/sda1` и guest_ok='yes'.
- **С телефона через Tailscale домашние адреса не открываются** — subnet route не одобрен в админ-консоли (шаг 14.2); после одобрения подождите ~30 секунд.
- **cron не срабатывает** — проверьте файл: `cat /etc/crontabs/root`; применить изменения: `/etc/init.d/cron restart`.
- **На ПК «Серверы по умолчанию недоступны», nslookup — Address: 127.0.0.1, сайты «не найдены» (DNS_PROBE_FINISHED_NXDOMAIN), при этом роутер формально жив** — у компьютера нет ни одного настроенного DNS-сервера, и Windows стучится в 127.0.0.1, где никто не отвечает. Главный виновник обычно на роутере: dnsmasq с отключённой DNS-частью (port=0, шаг 10.2) не рекламирует DNS-сервер в DHCP (опция 6), аренда приходит без DNS (проверка: `ipconfig /renew` — есть ли строка «DNS-серверы»). ya.ru может открываться из кэша браузера или через DoH — не принимайте это за рабочий DNS. Лечение: устранить причину на роутере (шаг 10: завершить мастер или вернуть порт — «Грабли шага 10»), затем `ipconfig /renew`; быстрый обход — статический DNS на адаптере: `netsh interface ip set dns "Ethernet" static 192.168.1.1 primary` (DNS терминала провайдера). Отдельный редкий случай — DNS адаптера перезаписан клиентом VPN на самом ПК: проверка `Get-DnsClientServerAddress` и `Get-Service *amnezia*`; если клиент AmneziaVPN на ПК не нужен — `Stop-Service AmneziaVPN-service`, `Set-Service AmneziaVPN-service -StartupType Disabled` — туннель уже делает роутер, двойной не нужен.
- **Сайт не открывается через роутер, но открывается через локальный VPN-клиент с той же конфигурацией** — несовпадение DNS-ответов: роутер резолвит через провайдерский DNS (внешний :53 на канале фильтруется — см. 10.5), и для некоторых доменов его ответ отличается от публичного резольвера. Проверка — сравнение ответов (`nslookup <домен> 1.1.1.1` на роутере против `nslookup <домен> 192.168.0.1` на ПК), решение — шифрованный апстрим (см. 10.6).

## Аварийное восстановление

У Flint 2 штатный U-Boot Web Recovery: зажмите reset, отпустите после шести синих миганий (LED станет белым постоянно), задайте ПК адрес `192.168.1.2/24`, откройте `http://192.168.1.1`. Через него можно прошить любую подходящую прошивку, включая возврат на заводскую GL.iNet (которая уязвима к декабрьской дыре в закрытом драйвере mt_wifi — потому и переходим на OpenWrt с mt76).

## После настройки

1. Сделайте резервную копию рабочей конфигурации: `sysupgrade -b /tmp/backup.tar.gz` и скачайте на ПК (`scp -O root@192.168.0.1:/tmp/backup.tar.gz .`). Это точка восстановления со всей работающей схемой.
2. Проверьте с клиента: российские сайты — быстро и напрямую; зарубежный whatismyip — IP сервера AWG.
3. Раз в месяц-другой обновляйте список RU-подсетей.
