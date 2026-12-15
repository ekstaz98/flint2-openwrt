# GL.iNet GL-MT6000 (Flint 2): OpenWrt 25.12.6 + AmneziaWG

*Версия инструкции: 7.2 (обновлено 15.12.2026, поздний вечер: туннель переведён на перевыпущенную конфигурацию после смены адреса сервера Amnezia; выяснено, что route_allowed_ips — опция секции пира, сет на интерфейсе игнорируется; добавлены перевыпуск конфигурации как штатная реакция на мёртвый endpoint, ловушка повторного импорта (Route Allowed IPs и ::/0 сбрасываются), быстрый fail-open без ifdown и примечание о сплит-туннелинге клиента AmneziaVPN на ПК; добавлен раздел 5.5 — управление AWG (ifup/ifdown, кнопки LuCI) и замена конфигурации через SSH. В поздний вечер 15.12: подтверждены DNS-подмены МГТС (для заблокированных доменов провайдерский DNS отдаёт заглушки — chatgpt.com как пример), 10.3 переписан под DoH-каскад и добавлен 10.6; встроенный «Тест upstream серверов» AGH даёт ложные сбои обоим серверам — решает живая проверка nslookup, а не тест. Ранее 15.12 вечером: шаг 10 «AdGuard Home» выверен на живом роутере — уточнены реальный путь конфига и названия полей панели, рекомендован режим апстримов «Параллельные запросы», добавлены предупреждение о блокировке сохранения мёртвым апстримом и примечание о crash-loop AdGuard при занятом порте 53. Ещё ранее исправлен шаг 10.2 — он оставлял роутер без DNS до завершения мастера, а без опции 6 в DHCP клиенты оставались вовсе без DNS и Windows молча стучалась в 127.0.0.1; теперь шаг безопасен для прерывания, добавлена команда dhcp_option и проверка аренды; добавлен раздел 10.5 — живучий DNS без AGH). Полностью собранная и выверенная на реальном роутере конфигурация; переноса настроек со старого роутера не требуется. Разделы «Диагностика» содержат конкретные грабли, на которые реально наступили.*

## Файлы комплекта

| Файл | Что это |
|---|---|
| `openwrt-25.12.6-mediatek-filogic-glinet_gl-mt6000-squashfs-sysupgrade.bin` | Свежий стабильный OpenWrt 25.12.6 (18.10.2026) для Flint 2 |
| `kmod-amneziawg_v25.12.6_aarch64_cortex-a53_mediatek_filogic.apk` | Модуль ядра AmneziaWG |
| `amneziawg-tools_v25.12.6_aarch64_cortex-a53_mediatek_filogic.apk` | Утилиты `awg`/`awg-go` |
| `luci-proto-amneziawg_v25.12.6_aarch64_cortex-a53_mediatek_filogic.apk` | Поддержка протокола в веб-интерфейсе LuCI |
| `luci-i18n-amneziawg-ru_v25.12.6_aarch64_cortex-a53_mediatek_filogic.apk` | Русский язык для интерфейса AmneziaWG |
| `ru-ipv4-cidr.txt` | 8 534 российских IPv4-подсети (CIDR), слитые без пересечений (ScaniteX, 10.12.2026) |
| `ru-direct.sh` | Скрипт split tunnel: маркирует RU-трафик, направляет в обход туннеля; с v7 весь трафик демона Transmission идёт напрямую, мимо VPN (v8: то же самое плюс файл исключений `extra-cidr.txt` — зарубежные подсети с прямым путём; 8 478 байт, SHA-256 `cd74cf82ebb92de8b9161ae37d1ca167399a902f4fcd43a2ceb00ebbe490e226`) |
| `extra-cidr.txt` | 104 IPv4-подсети вне RU с прямым путём (Беларусь: ScaniteX + ipdeny, слито без пересечений, 15.12.2026; включает 87.232.64.0/21 — hoster.by/pcbridge.by), 1 620 байт, SHA-256 `8472695c3897da14bc0ca0add05cb434e409a2819f0dca84581099ed5a332c13` |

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

## Шаг 3. Базовая настройка

- **Смена подсети LAN (роутер стоит за ZTE-терминалом МТС, сеть 192.168.1.x):** LuCI → Network → Interfaces → `lan` → IPv4 address `192.168.0.1`, маска `255.255.255.0` → Save & Apply. Либо через SSH:

```bash
uci set network.lan.ipaddr='192.168.0.1'
uci set network.lan.netmask='255.255.255.0'
uci commit network
/etc/init.d/network restart
```

После этого роутер доступен на `http://192.168.0.1`.

- **WAN:** Network → Interfaces → `wan` → тип подключения (для МТС-оптики через ZTE — DHCP). После подключения WAN на роутере появится адрес из сети ZTE (например 192.168.1.7/16), шлюз 192.168.1.1.

### Wi-Fi (оба диапазона)

Важно: после прошивки **включены только устройства (`radio0`/`radio1`), а сами интерфейсы (`default_radio0`/`default_radio1`) идут с `disabled='1'`** — без включения секций SSID в эфир не появится, хотя радио будут «up». Включать нужно и то, и другое.

По SSH:

```bash
# 2,4 ГГц
uci set wireless.radio0.disabled='0'
uci set wireless.radio0.channel='6'
uci set wireless.radio0.htmode='HE20'
uci set wireless.default_radio0.disabled='0'
uci set wireless.default_radio0.ssid='Netgear-2G'
uci set wireless.default_radio0.encryption='psk2'
uci set wireless.default_radio0.key='ПАРОЛЬ_минимум_8_символов'
uci set wireless.default_radio0.network='lan'

# 5 ГГц
uci set wireless.radio1.disabled='0'
uci set wireless.radio1.channel='36'
uci set wireless.radio1.htmode='HE80'
uci set wireless.default_radio1.disabled='0'
uci set wireless.default_radio1.ssid='Netgear-5G'
uci set wireless.default_radio1.encryption='psk2'
uci set wireless.default_radio1.key='ПАРОЛЬ'
uci set wireless.default_radio1.network='lan'

uci commit wireless
wifi reload
```

Проверка: `wifi status` — у обоих радио `"up": true` и **непустой** массив `"interfaces"` с `ifname` (`phy0-ap0` / `phy1-ap0` — в OpenWrt 25.x имя интерфейса теперь в этом формате, не `wlan0`/`wlan1`).

Пояснения:
- `psk2` — совместимый WPA2. Если вся техника современная, лучше `sae-mixed` (WPA2/WPA3 одновременно). Уязвимость закрытого драйвера mt_wifi из заводских прошивок GL.iNet (декабрь 2026, обход WPA2/WPA3) в OpenWrt с открытым драйвером mt76 не воспроизводится.
- `HE20` на 2,4 ГГц — осознанный выбор (HE40 в многоквартирном доме чаще вредит). Flint 2 — Wi-Fi 6.
- Канал 5 ГГц — не-DFS (36/40/44/48 или 149–165): без паузы радар-ожидания при загрузке. `auto` может выбрать DFS-канал — будет минутная пауза.
- LuCI-путь: Network → Wireless → Edit → General (SSID), Wireless Security (ключ), Advanced (HT-режим, канал).

- Сначала задайте пароль root и только потом выпускайте роутер наружу.

## Шаг 4. Установка AmneziaWG

В OpenWrt 24.10+ вместо opkg используется менеджер пакетов **apk**. Всё выполняется в **PowerShell** на Windows (ssh и scp встроены). Команды для ПК — **однострочные**: переносы `\` из Linux-инструкций в PowerShell не работают.

### 4.1. Залейте пакеты на роутер

```powershell
cd $HOME\Downloads
ls *.apk
```

Затем загрузите на роутер **одной строкой** (IP — тот, что сейчас у роутера: `192.168.1.1` до смены LAN, `192.168.0.1` после):

```powershell
scp -O kmod-amneziawg_v25.12.6_aarch64_cortex-a53_mediatek_filogic.apk amneziawg-tools_v25.12.6_aarch64_cortex-a53_mediatek_filogic.apk luci-proto-amneziawg_v25.12.6_aarch64_cortex-a53_mediatek_filogic.apk luci-i18n-amneziawg-ru_v25.12.6_aarch64_cortex-a53_mediatek_filogic.apk root@192.168.0.1:/tmp/
```

Подсказки на случай проблем:
- Ошибка «No Such file or directory» — вы не в той папке или опечатка в имени. Проверьте `ls *.apk`.
- `ash: /usr/libexec/sftp-server: not found` — нормально: свежий scp по умолчанию идёт по протоколу SFTP, а Dropbear его не имеет. Решение — флаг `-O` (старый scp-протокол), он уже в команде выше.
- При первом подключении вопрос о fingerprint — ответьте `yes`.

### 4.2. Установка пакетов на роутере

Важно: **`apk add` требует рабочий WAN** — без сети он не сможет подтянуть зависимости (`kmod-crypto-lib-chacha20poly1305`, `kmod-crypto-lib-curve25519`, `kmod-udptunnel4/6`, `ip`, `resolveip`). Сначала подключите WAN и проверьте:

```bash
ping -c 2 8.8.8.8
```

Затем одной строкой (apk сам разрешит зависимости):

```bash
apk add --allow-untrusted /tmp/kmod-amneziawg_v25.12.6_aarch64_cortex-a53_mediatek_filogic.apk /tmp/amneziawg-tools_v25.12.6_aarch64_cortex-a53_mediatek_filogic.apk /tmp/luci-proto-amneziawg_v25.12.6_aarch64_cortex-a53_mediatek_filogic.apk /tmp/luci-i18n-amneziawg-ru_v25.12.6_aarch64_cortex-a53_mediatek_filogic.apk
```

```bash
reboot
```

Модуль ядра AmneziaWG подхватится при старте. Кстати, `curl` в базовой системе нет — если понадобится, ставится `apk add curl`.

## Шаг 5. Настройка туннеля AmneziaWG

Лучший путь — не заполнять поля руками, а **загрузить конфигурационный файл** клиента: LuCI импортирует ключи, адрес, peer, endpoint и параметры обфускации одним действием. Ручной ввод оставлен как запасной вариант.

### 5.1. Получите конфигурационный файл клиента

Файл `.conf` выдаёт приложение AmneziaVPN (Мои ключи → AmneziaWG → сохранить конфигурацию) или сам AWG-сервер. Формат — расширенный WireGuard:

```ini
[Interface]
PrivateKey = <приватный ключ клиента>
Address = 10.0.0.2/32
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
Endpoint = <АДРЕС_AWG-СЕРВЕРА>:<ПОРТ>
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

- Private key клиента; IP Addresses из конфига сервера (например 10.0.0.2/32); Listen Port — `random`; Bring up on boot — включено.
- Peer: публичный ключ сервера, `Allowed IPs` = `0.0.0.0/0`, `Endpoint` = `адрес:порт`, Persistent Keep Alive 25, галочка **Route Allowed IPs** включена, No Host Routes — снят.
- Обфускационные параметры сервера (`Jc`, `Jmin`, `Jmax`, `S1`, `S2`, `H1`–`H4`) впишите в поля интерфейса вручную: должны совпадать байт в байт, иначе туннель молча не поднимется.

### 5.4. Зона фаервола и проверка

Интерфейс `awg` включите в зону **wan** (LuCI → Network → Firewall → зона wan → Covered networks → +awg; либо):

```bash
uci add_list firewall.@zone[1].network='awg'
uci commit firewall
service firewall restart
```

Проверка: `awg show` — интерфейс, пира, свежий `latest handshake` (секунды) и ненулевой `transfer received`. Счётчики RX первое время отстают от TX (это keepalive); «молчаливая» несовместимость обфускации выглядит как RX, стремящийся к нулю.

Если хендшейка нет, а `ping -c 3 <адрес endpoint>` даёт 100% потерь — сервер недоступен целиком (это не обфускация): перевыпустите конфигурацию в Premium-кабинете и загрузите новую. Amnezia время от времени меняет адреса серверов — публичный ключ может остаться прежним, а endpoint смениться. Endpoint в примерах выше (<АДРЕС_AWG-СЕРВЕРА>:<ПОРТ>) — как раз от перевыпуска 15.12.2026.

### 5.5. Включение/выключение AWG и замена конфигурации через SSH

**SSH:**

```bash
ifdown awg    # выкл: fail-open штатный, интернет остаётся через WAN-резерв (метрика 10)
ifup awg      # вкл
sleep 15 && awg show awg | tail -8
ip route get 140.82.121.4
```

Ожидание: свежий `latest handshake` + `dev awg`. Если хендшейка нет, а маршрут вернулся — чёрная дыра: `ip route del default dev awg` (вернётся при следующем живом `ifup awg`). Проверка после `ifdown` — через 5 секунд (ifdown асинхронен).

**Панель LuCI:** Network → Interfaces → строка `awg` — кнопки **Restart** (переподнять), **Stop** (опустить), **Start** (поднять). На вкладке General Settings флажок **Bring up on boot** — автозапуск туннеля при загрузке роутера.

**Замена конфигурации через SSH.** «Импорта файла» через SSH нет — Load configuration в LuCI работает только в вебе. Через SSH правят uci-секции напрямую. Перед правкой посмотрите фактические имена опций (стандартные для протокола amneziawg — fork wireguard):

```bash
uci show network.awg | grep -vE 'private_key|preshared_key'
uci show network.@amneziawg_awg[0]
```

Первый вывод отфильтрован — в секции интерфейса приватный ключ, в чат его не вставлять.

Сменился только endpoint (после перевыпуска — частый случай):

```bash
uci set network.@amneziawg_awg[0].endpoint_host='<АДРЕС_AWG-СЕРВЕРА>'
uci set network.@amneziawg_awg[0].endpoint_port='6184'
uci commit network && ifup awg
sleep 15 && awg show awg | tail -8
```

Полная замена (новые ключи/адрес). Соответствие полей `.conf` и uci:

| Поле `.conf` | uci |
|---|---|
| PrivateKey | `network.awg.private_key` |
| Address | `network.awg.addresses` (список) |
| Jc/Jmin/Jmax/S1/S2/H1–H4 | `network.awg.jc`, `jmin`, `jmax`, `s1`, `s2`, `h1`–`h4` |
| PublicKey | `network.@amneziawg_awg[0].public_key` |
| PresharedKey | `network.@amneziawg_awg[0].preshared_key` |
| AllowedIPs | `network.@amneziawg_awg[0].allowed_ips` |
| Endpoint | `network.@amneziawg_awg[0].endpoint_host` + `endpoint_port` |
| PersistentKeepalive | `network.@amneziawg_awg[0].persistent_keepalive` |
| DNS | игнорировать — DNS решает dnsmasq/AdGuard |

```bash
uci set network.awg.private_key='<PrivateKey>'
uci set network.awg.addresses='<Address>'
uci set network.@amneziawg_awg[0].public_key='<PublicKey>'
uci set network.@amneziawg_awg[0].endpoint_host='<Endpoint IP>'
uci set network.@amneziawg_awg[0].endpoint_port='<Порт>'
uci del_list network.@amneziawg_awg[0].allowed_ips='::/0'
uci set network.@amneziawg_awg[0].route_allowed_ips='1'
uci set network.@amneziawg_awg[0].persistent_keepalive='25'
uci commit network && ifup awg
sleep 15 && awg show awg | tail -8
```

- Если в новом конфиге нет PresharedKey — удалите старый: `uci delete network.@amneziawg_awg[0].preshared_key`.
- Если в новом конфиге НЕТ обфускации (обычный WireGuard) — удалите старые параметры: `uci delete network.awg.jc` и так же `jmin`/`jmax`/`s1`/`s2`/`h1`–`h4`; несовпадение даст нулевой RX (см. «Диагностика»).
- Ловушка: `uci set` с неверным именем опции создаёт неиспользуемую опцию без ошибки — сверяйте `uci show` до и после.

## Шаг 6. Split tunnel: российский трафик напрямую (без VPN)

Механика: nft-таблица `inet rudirect` (свой файл, НЕ в /etc/nftables.d!) помечает пакеты к российским IPv4 меткой `0x10000` в prerouting и output; правило policy-routing `fwmark 0x10000 → таблица 100` (default через WAN) с приоритетом 29999 перехватывает RU-трафик раньше main-таблицы, куда netifd кладёт default туннеля. Зарубежный трафик идёт через main → `dev awg`.

**Критично знать:** nftables/fw4 включает файлы из `/etc/nftables.d/` ВНУТРИ своей таблицы `inet fw4` — отдельная `table inet rudirect { ... }` там вызывает «unexpected table» и fw4 отказывается перезапускаться. Поэтому таблица живёт в `/etc/ru-direct.nft` и загружается скриптом через `nft -f`. Скрипт перед применением делает самопроверку `nft -c -f` и откатывается, если файл кривой.

Установка (PowerShell на ПК):

```powershell
scp -O ru-ipv4-cidr.txt ru-direct.sh root@192.168.0.1:/etc/
```

На роутере:

```bash
chmod +x /etc/ru-direct.sh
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
uci set network.wan.metric='10'
uci commit network
ifdown wan && ifup wan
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

Список обновляется при изменении RIPE-таблиц: скачайте свежий CIDR (https://scanitex.com/ru/resources/ip-ranges/ru), залейте в `/etc/ru-ipv4-cidr.txt` и повторите `/etc/ru-direct.sh apply`.

### Исключения: зарубежные подсети с прямым путём (ru-direct v8)

RU-список покрывает только российские подсети — всё остальное идёт в туннель, и некоторые хостинги (например, белорусские hoster.by) не отвечают на IP выхода VPN: сайт открывается с мобильного интернета и не открывается в сети роутера (таймаут). Пример: pcbridge.by → 87.232.64.19, Минск, Beltelecom/Hosterby.

С v8 скрипт поддерживает файл исключений `/etc/extra-cidr.txt`: его CIDR попадают в тот же nft-набор `ru_v4` и идут напрямую через WAN. Обновление RU-списка (ru-update.sh) исключения не трогает — их не придётся вписывать заново. Готовый белорусский список — 104 префикса (ScaniteX + ipdeny, слито без пересечений; 87.232.64.19 покрывается 87.232.64.0/21).

Установка (PowerShell на ПК — файлы из этой папки, затем по SSH на роутере):

```powershell
scp -O ru-direct.sh extra-cidr.txt root@192.168.0.1:/etc/
```

```bash
chmod +x /etc/ru-direct.sh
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

Удалить всё: `/etc/ru-direct.sh remove`.

Ограничения:
- список IPv4; российские IPv6 не покрываются (при желании список есть на том же ресурсе);
- DNS: если DNS-серверы российские — их трафик напрямую; запросы к внешним DNS уходят в туннель;
- альтернатива без IP-списков — Podkop (sing-box): маршрутизация по доменам, поддержка WG/AWG, внешние CIDR-списки с автозагрузкой.

## Шаг 7. Transmission: торренты на роутере, напрямую мимо VPN

Flint 2 (1 ГБ RAM) тянет transmission-daemon без труда. Скачивать можно только на USB-носитель — во внутреннюю память (128 МБ) писать нельзя. Схема: весь трафик демона идёт через WAN напрямую, туннель AmneziaWG для торрентов не используется.

### 7.1. Пакеты (SSH, нужен WAN)

```bash
apk update
apk add block-mount kmod-usb-storage kmod-usb-storage-uas kmod-fs-ext4 e2fsprogs transmission-daemon transmission-web transmission-remote luci-app-transmission
```

- В стабильных репозиториях 25.12.x демон называется просто `transmission-daemon` (проверено по индексу репозитория: transmission-daemon-4.1.3-r1); варианты `-openssl`/`-mbedtls` встречаются только в snapshot-сборках. Если имя не находится: `apk search transmission`.
- Если демон не стартует с ошибкой `jail: failed to load libpreload-seccomp.so` — доустановите `apk add procd-ujail procd-seccomp`.

### 7.2. USB-носитель

Вставьте флешку/диск в USB 3.0 порт, затем:

```bash
ls /dev/sda*                  # если ничего нет — модули не встали, см. 7.1
mkfs.ext4 /dev/sda1           # ВНИМАНИЕ: сотрёт ВСЁ на разделе!
mkdir -p /mnt/sda1
mount /dev/sda1 /mnt/sda1
mkdir -p /mnt/sda1/torrents/transmission/resume /mnt/sda1/torrents/transmission/torrents /mnt/sda1/torrents/transmission/blocklists /mnt/sda1/torrents/downloads /mnt/sda1/torrents/incomplete
```

Подкаталоги `resume`/`torrents`/`blocklists` внутри config_dir обязательны: init-скрипт создаёт их только когда сам создаёт config_dir; если папка уже была создана ранее, их нет — и демон выдаёт «Unable to save resume file: No such file or directory».

Автомонтирование после перезагрузки (LuCI → System → Mount Points, либо):

```bash
block detect | uci import fstab
uci set fstab.@mount[-1].enabled='1'
uci set fstab.@mount[-1].target='/mnt/sda1'
uci commit fstab
```

### 7.3. Настройка (LuCI или SSH)

Обязательно включите **Enabled** в разделе Global settings — без галочки демон не стартует, в логе будет «Transmission not enabled». Это наименее очевидная галочка, потому что она выглядит просто одной из настроек, а не переключателем сервиса.

**Вариант LuCI:** Services → Transmission → Enabled ✓, Config file directory `/mnt/sda1/torrents/transmission`, Run daemon as user/group `transmission` (подставляются по умолчанию), Download directory `/mnt/sda1/torrents/downloads`, Incomplete directory enabled ✓ с путём `/mnt/sda1/torrents/incomplete`. Save & Apply.

**Вариант SSH — полный эквивалент** (LuCI-страница — лишь оболочка над `/etc/config/transmission`):

```bash
uci set transmission.@transmission[0].enabled='1'
uci set transmission.@transmission[0].config_dir='/mnt/sda1/torrents/transmission'
uci set transmission.@transmission[0].user='transmission'
uci set transmission.@transmission[0].group='transmission'
uci set transmission.@transmission[0].download_dir='/mnt/sda1/torrents/downloads'
uci set transmission.@transmission[0].incomplete_dir='/mnt/sda1/torrents/incomplete'
uci set transmission.@transmission[0].incomplete_dir_enabled='true'
uci set transmission.@transmission[0].rpc_enabled='true'
uci set transmission.@transmission[0].rpc_port='9091'
uci set transmission.@transmission[0].rpc_whitelist_enabled='false'
uci set transmission.@transmission[0].peer_port='51413'
uci commit transmission
```

- Если `uci show transmission` пуст — сначала `uci add transmission transmission`.
- Boolean-опции этого пакета в UCI пишутся словами `true`/`false`: init-скрипт вставляет их значения в settings.json как есть, а `enabled` читается через config_get_bool.
- Init-скрипт назначает права папкам только если папки ещё не существуют. Если папки уже созданы от root (как в шаге 7.2) — права нужно назначить вручную:

```bash
chown -R transmission:transmission /mnt/sda1/torrents
```

Автозапуск и рестарт:

```bash
/etc/init.d/transmission enable
/etc/init.d/transmission restart
```

Веб-интерфейс: `http://192.168.0.1:9091` — туда добавляются `.torrent`-файлы и magnet-ссылки. Для Rutracker нужен аккаунт (регистрация), сами `.torrent`-файлы скачиваются в браузере.

### 7.4. Напрямую, мимо VPN

Демон на OpenWrt работает от пользователя `transmission`. Скрипт ru-direct.sh v7 при apply находит этот uid и помечает весь его трафик (nft: `meta skuid` + conntrack для стабильности соединений), а существующее правило `ip rule` уже направляет метку в таблицу 100 → WAN. Итог: трекер, DHT и все пиры — включая зарубежных — идут напрямую, туннель не используется.

Обновите скрипт до v7 с ПК и примените:

```powershell
scp -O ru-direct.sh root@192.168.0.1:/etc/ru-direct.sh
```

```bash
/etc/ru-direct.sh apply
/etc/ru-direct.sh check
```

Ожидаемый результат:

- при apply — строка «Transmission найден (uid 224): весь его трафик пойдёт напрямую, мимо VPN» (число может отличаться — скрипт определяет uid сам);
- в конце вывода check — строка про правила `meta skuid` (это и есть подтверждение прямого пути);
- во время качания счётчик этих правил растёт — наглядное подтверждение, что пир-трафик идёт через WAN напрямую:

```bash
nft list chain inet rudirect output | grep skuid
```

Как быстро определить, куда идёт качание — два замера с интервалом 30–60 секунд во время активной загрузки:

1. `awg show awg` — смотрите строку `transfer`, повторите через минуту. Если RX вырос на сотни МБ — качание идёт ЧЕРЕЗ туннель (шаг 7.4 не применён или uid не совпал). Если RX стоит на месте — путь прямой.
2. `nft list chain inet rudirect output | grep skuid` — счётчики (bytes/packets) заметно растут между замерами: рост = помеченный (прямой) трафик демона.
3. Точечно для конкретного пира: `ip route get <IP_пира> mark 65536` — ожидание `via 192.168.1.1 dev eth1`. Без `mark` ответ покажет awg — это норма, метка ставится только трафику демона.

- Если Transmission установлен позже последнего apply — просто повторите `/etc/ru-direct.sh apply`.
- Трекер Rutracker (`bt.t-ru.org`) российский — он и так ходил бы напрямую по списку RU-подсетей; правило v7 расширяет это на весь трафик демона.
- Заметка: при прямом качании пиры видят ваш реальный IP (адрес из сети ZTE). Входящие соединения ограничены двойным NAT ZTE — для скачивания это не критично, отдача (seeding) будет реже.

## Шаг 8. DLNA-сервер (minidlna): медиатека с USB на ТВ

Ставим minidlna (ReadyMedia) 1.3.3 — лёгкий DLNA/UPnP-сервер: раздаёт файлы как есть, без транскодирования, поэтому играет только то, что умеет сам ТВ (H.264 1080p WEB-DL понимают практически все). Трафик только внутри LAN — туннель AmneziaWG и скрипт RU-direct его не касаются.

### 8.1. Пакеты (SSH, нужен WAN)

```bash
apk update
apk add minidlna luci-app-minidlna
```

Если пакет не найден: `apk search minidlna`. После установки в LuCI появится раздел Services → miniDLNA — можно настраивать и там, имена опций те же.

### 8.2. Настройка через SSH

Фильмы уже лежат в `/mnt/sda1/torrents/downloads` (файлы от transmission — 644/755, пользователь minidlna прочитает их). Для вручную скопированного материала заведите отдельный каталог: `mkdir -p /mnt/sda1/media`.

```bash
uci set minidlna.config.enabled='1'
uci set minidlna.config.friendly_name='Flint2 DLNA'
uci set minidlna.config.db_dir='/mnt/sda1/minidlna'
uci del_list minidlna.config.media_dir='/mnt'
uci add_list minidlna.config.media_dir='/mnt/sda1/torrents/downloads'
uci add_list minidlna.config.media_dir='/mnt/sda1/media'
uci commit minidlna
/etc/init.d/minidlna enable
/etc/init.d/minidlna restart
```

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
uci add firewall rule
uci set firewall.@rule[-1].name='transmission-peer'
uci set firewall.@rule[-1].src='wan'
uci set firewall.@rule[-1].proto='tcp udp'
uci set firewall.@rule[-1].dest_port='51413'
uci set firewall.@rule[-1].target='ACCEPT'
uci commit firewall
/etc/init.d/firewall restart
```

4) **Проверка**: порт-чекер (check-host.net или 2ip.ru) с ПК — порт 51413 должен быть «открыт»; на роутере `netstat -tn | grep 51413` — появятся ESTABLISHED-соединения. В веб-морде Transmission у пиров в статусе будет видно входящие подключения.

RPC 9091 наружу не пробрасываем никогда. Туннель AWG и RU-direct на этот проброс не влияют.

## Шаг 9. Автоматизация: обновление RU-списка и бэкап по расписанию

У ScaniteX есть прямой файл со списком: https://scanitex.com/ru/resources/ip-ranges/ru/download/cidr — по строке на префикс, ~11 180 префиксов, чистый формат (проверено) — парсить страницу не нужно.

### 9.1. Скрипт обновления RU-списка (/etc/ru-update.sh)

```bash
cat > /etc/ru-update.sh << 'EOF'
#!/bin/sh
# Обновление RU-списка ScaniteX и перезаливка в nft (RU-direct)
curl -sS --max-time 60 'https://scanitex.com/ru/resources/ip-ranges/ru/download/cidr' -o /tmp/ru-raw.txt || exit 1
grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}/[0-9]{1,2}' /tmp/ru-raw.txt | sort -u > /tmp/ru-new.txt
rm -f /tmp/ru-raw.txt
COUNT=$(wc -l < /tmp/ru-new.txt)
[ "$COUNT" -gt 7000 ] || { echo "$(date) — подозрительно мало префиксов ($COUNT), не обновляю"; exit 1; }
if cmp -s /tmp/ru-new.txt /etc/ru-ipv4-cidr.txt; then
    echo "$(date) — список не изменился"
    rm -f /tmp/ru-new.txt
    exit 0
fi
cp /etc/ru-ipv4-cidr.txt /tmp/ru-old.txt
cp /tmp/ru-new.txt /etc/ru-ipv4-cidr.txt
if /etc/ru-direct.sh apply; then
    echo "$(date) — RU-список обновлён: $COUNT префиксов"
else
    cp /tmp/ru-old.txt /etc/ru-ipv4-cidr.txt
    /etc/ru-direct.sh apply
    echo "$(date) — новая версия не применилась, откат к прежнему списку"
fi
rm -f /tmp/ru-new.txt /tmp/ru-old.txt
EOF
chmod 755 /etc/ru-update.sh
sh -n /etc/ru-update.sh
/etc/ru-update.sh
```

Первый запуск заменит список с 8 534 агрегированных префиксов на 11 180 «сырых» — нормально: apply пересоберёт nft-набор. При сбое применeния скрипт сам откатывается к прежнему списку.

### 9.2. Скрипт бэкапа конфига (/etc/backup.sh)

```bash
cat > /etc/backup.sh << 'EOF'
#!/bin/sh
mkdir -p /mnt/sda1/backup
sysupgrade -b /mnt/sda1/backup/flint2-$(date +%F).tar.gz
cd /mnt/sda1/backup && ls -t flint2-*.tar.gz 2>/dev/null | tail -n +5 | xargs -r rm -f
echo "$(date) — бэкап готов"
EOF
chmod 755 /etc/backup.sh
sh -n /etc/backup.sh
/etc/backup.sh
```

В бэкап попадает /etc (включая настройки и список пакетов) — свежий архив на USB = быстрая точка восстановления. Хранятся последние 4 копии.

### 9.3. Планировщик (cron)

```bash
cat >> /etc/crontabs/root << 'EOF'
30 4 * * 1 /etc/ru-update.sh
0 3 * * 0 /etc/backup.sh
EOF
/etc/init.d/cron restart
cat /etc/crontabs/root
```

RU-список — понедельник 04:30, бэкап — воскресенье 03:00. То же самое видно и в LuCI: Система → Задачи по расписанию.

## Шаг 10. AdGuard Home — блокировка рекламы на уровне DNS всей сети

Бесплатная open-source программа (подписки нет, к Amnezia Premium отношения не имеет): DNS-запросы всех домашних устройств проходят через неё, реклама и трекеры отрезаются до выхода в интернет.

### 10.1. Установка

```bash
apk update
apk add adguardhome
/etc/init.d/adguardhome enable
/etc/init.d/adguardhome start
```

Бинарник /usr/bin/AdGuardHome, конфиг /etc/adguardhome/adguardhome.yaml (проверено 15.12.2026; путь задаёт UCI-опция config_file в /etc/config/adguardhome), рабочая папка /var/lib/adguardhome.

### 10.2. Освободить порт 53 — ДО мастера настройки

dnsmasq держит порт 53, из-за этого AdGuard не сможет к нему привязаться:

```bash
uci set dhcp.@dnsmasq[0].port='0'
uci commit dhcp
/etc/init.d/dnsmasq restart
```

**Важно (исправлено 15.12):** с этого момента и до завершения шага 10.3 на роутере нет ни одного DNS-резолвера, а dnsmasq с отключённой DNS-частью **перестаёт рекламировать DNS-сервер в DHCP** (опция 6) — новые аренды приходят клиентам без DNS, и Windows на пустом списке стучится в 127.0.0.1, где никто не отвечает («Серверы по умолчанию недоступны», nslookup — Address: 127.0.0.1). Поэтому:
- выполняйте шаги 10.2 и 10.3 **одним заходом**, не прерываясь;
- если пришлось прерваться — верните DNS командой из «Граблей шага 10» ниже (и обновите аренду `ipconfig /renew` — до неё выданные аренды остаются без DNS).

### 10.3. Мастер настройки

Откройте http://192.168.0.1:3000 :
- **Панель управления**: слушать «Все интерфейсы», порт 3000.
- **DNS-сервер**: слушать «Все интерфейсы», порт 53.
- Придумайте логин и пароль панели.
- Поле называется **«Адреса серверов»** (в разделе «Upstream DNS-серверы»; в панели называется не «Верхние DNS», проверено 15.12.2026). Конфигурация с защитой от DNS-подмен провайдера (выверена на живом роутере 15.12.2026, механика — в 10.6):
  - **«Адреса серверов»**: только `https://1.1.1.1/dns-query` — DoH. Запросы к 1.1.1.1 идут через туннель awg (зарубежный IP → main-таблица) и зашифрованы — провайдер не может подменить ответы для заблокированных доменов.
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
uci add_list dhcp.lan.dhcp_option='6,192.168.0.1'
uci commit dhcp
/etc/init.d/dnsmasq restart
```

### 10.4. Проверка

```bash
netstat -lnp | grep :53     # строки с AdGuardHome
```
С ПК: `nslookup ya.ru 192.168.0.1` — ответ приходит; в панели наполняется журнал запросов. Если nslookup перед ответом выдаёт пару «DNS request timed out» — это косметика самого nslookup: реальную задержку проверьте в PowerShell `Measure-Command { Resolve-DnsName ya.ru -Server 192.168.0.1 -Type A }` (проверено 15.12.2026: 31 мс при «таймаутах» nslookup). **Обязательная проверка DHCP:** в PowerShell `ipconfig /renew`, затем `ipconfig /all` — должна быть строка «DNS-серверы: 192.168.0.1» (у простого `/renew` строки DNS нет); если её нет — не выполнена команда dhcp_option из шага 10.3. Реклама пропадёт в телефонах и ТВ — эффект заметите сразу.

### 10.5. Вариант без AdGuard: живучий DNS на dnsmasq (проверено 15.12.2026)

Если блокировщик не нужен (или отложен на потом), резольвером роутера остаётся dnsmasq. Главное — отвязать его список серверов от туннеля: по умолчанию dnsmasq берёт DNS-серверы из конфига туннеля (`/tmp/resolv.conf.d/resolv.conf.auto`), и при смерти туннеля все запросы уходят в никуда. Живучая конфигурация:

```bash
uci set dhcp.@dnsmasq[0].noresolv='1'
uci delete dhcp.@dnsmasq[0].server
uci add_list dhcp.@dnsmasq[0].server='192.168.1.1'
uci commit dhcp
/etc/init.d/dnsmasq restart
```

- `noresolv='1'` запрещает dnsmasq читать системный список — DNS больше не зависит от туннеля.
- `192.168.1.1` — DNS терминала провайдера: отвечает, пока жив канал. Внешний порт 53 у ряда провайдеров фильтруется (у МГТС `nslookup … 77.88.8.8` не проходит — Яндекс-DNS как апстрим на таком канале не годится).
- dnsmasq кэширует ответы: первый запрос медленный, остальные мгновенные.
- Цена: провайдер видит все DNS-запросы. Шифрованный вариант — DoH-upstream в AdGuard Home — отдельная настройка.

Вернуть AdGuard позже: выполните шаги 10.2–10.4 целиком (10.1 пропускайте, если пакет уже стоит).

Грабли шага 10:
- **Сеть осталась без DNS (на ПК «Серверы по умолчанию недоступны», nslookup — Address: 127.0.0.1)** — мастер не завершён, сервис упал, или прервано между 10.2 и 10.3. Откат: `uci set dhcp.@dnsmasq[0].port='53'; uci commit dhcp; /etc/init.d/dnsmasq restart; /etc/init.d/adguardhome stop`. Нюанс: dnsmasq при port=0 не рекламирует DNS в DHCP, поэтому уже выданные аренды остаются без DNS до конца срока аренды (12 ч) — после отката обновите их: `ipconfig /renew` на Windows (или переподключите сеть на устройстве).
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
apk update
apk add samba4-server luci-app-samba4 luci-i18n-samba4-ru
chmod 777 /mnt/sda1
```

chmod 777 нужен, чтобы запись без логина работала в корень диска; новые файлы и папки получат нормальные маски (0664/0775).

### 11.2. Шара через SSH

```bash
uci set samba4.@samba[0].disabled='0'
uci set samba4.@samba[0].description='Flint 2 storage'
uci add samba4 sambashare
uci set samba4.@sambashare[-1].name='storage'
uci set samba4.@sambashare[-1].path='/mnt/sda1'
uci set samba4.@sambashare[-1].read_only='no'
uci set samba4.@sambashare[-1].guest_ok='yes'
uci set samba4.@sambashare[-1].create_mask='0664'
uci set samba4.@sambashare[-1].dir_mask='0775'
uci commit samba4
/etc/init.d/samba4 enable
/etc/init.d/samba4 restart
```

То же самое есть в LuCI: Сервисы → Network Shares.

### 11.3. Доступ

- Windows: проводник → `\\192.168.0.1\storage`. Автообнаружение может не сработать (wsdd2 не ставили) — вбейте путь руками.
- Android: файловый менеджер с поддержкой SMB → 192.168.0.1, шара storage, вход гостем.
- Монтировать эту папку как рабочую для монтажа 4K в Premiere не стоит — качайте на ПК локально; для хранения и просмотра — идеально.

## Шаг 12. SFTP — нормальный доступ к файлам с ПК

```bash
apk update
apk add openssh-sftp-server
```

Всё: Dropbear сам подхватит /usr/libexec/sftp-server. В WinSCP выбирайте протокол SFTP, хост 192.168.0.1, root. Прежний обход `scp -O` продолжает работать, но больше не обязателен.

## Шаг 13. vnstat — учёт трафика по интерфейсам

В 25.12.6 два пакета: vnstat (1.18, старый) и vnstat2 (2.13, современный). Ставим vnstat2 — он конфликтует со старым vnstat, ставить нужно только его. Init-скрипт называется vnstat (внутри — vnstatd 2.x), интерфейсы задаются через UCI.

```bash
apk update
apk add vnstat2 luci-app-vnstat2 luci-i18n-vnstat2-ru
uci add_list vnstat.@vnstat[0].interface='eth1'
uci add_list vnstat.@vnstat[0].interface='awg'
uci add_list vnstat.@vnstat[0].interface='br-lan'
uci commit vnstat
/etc/init.d/vnstat enable
/etc/init.d/vnstat restart
```

Просмотр: `vnstat` (сводка), `vnstat -d` (по дням), `vnstat -i eth1` / `vnstat -i awg` / `vnstat -i br-lan`. В LuCI: Статистика → vnStat.
Интерпретация: eth1 — весь интернет-трафик; awg — сколько уходит через туннель; br-lan — локальный обмен (DLNA, Samba).

## Шаг 14. Tailscale — домашняя сеть в кармане

Удалённый доступ с телефона или ноутбука к вашей сети из любой точки мира. Работает за двойным NAT и CGNAT без пробросов портов — свои релеи Tailscale.

### 14.1. Установка и вход

```bash
apk update
apk add tailscale
/etc/init.d/tailscale enable
/etc/init.d/tailscale start
tailscale up --advertise-routes=192.168.0.0/24 --accept-dns=false
```

В выводе появится ссылка вида https://login.tailscale.com/a/… — откройте её на ПК и войдите (Google/Microsoft/GitHub). Роутер появится в консоли https://login.tailscale.com/admin/machines.

**--accept-dns=false обязателен**: без него Tailscale попытается перехватить DNS роутера и конфликтует с AdGuard Home (шаг 10).

### 14.2. Одобрить маршрут — самая частая грабля

В консоли admin/machines найдите роутер → «…» → Edit route settings → включите использование subnet routes (192.168.0.0/24) → Save. Без одобрения маршруты на телефоне не появятся — это не баг роутера.

### 14.3. Файрвол: пропустить tailscale-трафик в LAN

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
- Из третьей команды вычеркните из команды установки ниже те модули, которые не нашлись: apk откажется ставиться, если хоть одно имя неизвестно.

### 15.1. Установка (одной строкой)

```bash
apk add nginx-full php8 php8-cli php8-fpm php8-mod-mysqli php8-mod-pdo php8-mod-pdo-mysql php8-mod-curl php8-mod-mbstring php8-mod-gd php8-mod-ctype php8-mod-filter php8-mod-dom php8-mod-simplexml php8-mod-session php8-mod-iconv php8-mod-opcache mariadb-server mariadb-server-extra mariadb-client
```

`mariadb-server` сам подтянет `mariadb-server-base` (init-скрипт и пользователь `mariadb`) и клиентскую библиотеку. `mariadb-server-extra` содержит `mysql_secure_installation` и `mariabackup` — пригодятся.

Отдельного пакета `nginx` в фиде нет (проверено поиском 14.12) — используется полная сборка `nginx-full` (nginx-full-1.30.7-r1): в ней уже есть всё нужное, включая mime.types и fastcgi_params.

### 15.2. PHP-FPM: сокет, пользователь, часовой пояс

Найдите конфиги (пути зависят от сборки):

```bash
find /etc -name "www.conf" ; find /etc -name "php.ini"
```

В пуле FPM (www.conf) проверьте и при необходимости поправьте:

```bash
grep -nE "^;?(listen|user|group)" /ПУТЬ/www.conf
```

Приведите `listen` к unix-сокету:

```bash
sed -i "s|^listen = .*|listen = /run/php8-fpm.sock|" /ПУТЬ/www.conf
```

Важный нюанс: сам сокет создаёт мастер-процесс FPM от root, а владелец сокета определяется опциями `listen.owner`/`listen.group` — по умолчанию root:root с правами 0660, и воркеры nginx (nobody) к такому сокету подключиться не смогут (502). Добавьте в конец www.conf:

```bash
printf "listen.owner = nobody\nlisten.group = nogroup\n" >> /ПУТЬ/www.conf
```

Проверка после рестарта: `ls -l /run/php8-fpm.sock` — владелец должен смениться на nobody:nogroup. Если nogroup отсутствует и FPM ругается «cannot get gid for group nogroup» — замените строку на `listen.mode = 0666`.

Пользователь пула: пользователь `nginx` пакетами OpenWrt не создаётся — используйте встроенного `nobody` (группа `nogroup`; если строки `group` в файле нет вовсе, sed её не найдёт — это нормально, FPM возьмёт основную группу пользователя):

```bash
sed -i -e "s|^;user = .*|user = nobody|" -e "s|^user = .*|user = nobody|" -e "s|^;group = .*|group = nogroup|" -e "s|^group = .*|group = nogroup|" /ПУТЬ/www.conf
```

В php.ini — три критичных исправления (проверено на живом роутере 14.12) и лимиты загрузок для заливки файлов через сайт:

```bash
# 1) doc_root в дефолтном php.ini = "/www" — для FPM он ломает разрешение скриптов
#    («No input file specified.»): FPM берёт путь из SCRIPT_FILENAME, doc_root должен быть ЗАКОММЕНТИРОВАН:
sed -i 's|^doc_root|;doc_root|' /ПУТЬ/php.ini
# 2) часовой пояс: в OpenWrt php.ini строки date.timezone может не быть вовсе — добавляем, если нет:
grep -n "^date.timezone" /ПУТЬ/php.ini || echo 'date.timezone = "Europe/Moscow"' >> /ПУТЬ/php.ini
# 3) лимиты загрузок:
sed -i 's|^upload_max_filesize = .*|upload_max_filesize = 512M|' /ПУТЬ/php.ini
sed -i 's|^post_max_size = .*|post_max_size = 512M|' /ПУТЬ/php.ini
```

Отключите opcache (критично на этой сборке). Модули PHP грузятся не из php.ini, а из `/etc/php8/*.ini` (список: `php-cli --ini`); в этой сборке opcache роняет воркеры FPM сигфолтом на первом выполнении PHP — секция opcache в phpinfo читает SHM, который в FPM-контексте не инициализируется. На роутере opcache и не нужен:

```bash
sed -i 's|^zend_extension|;zend_extension|' /etc/php8/20_opcache.ini
```

Старт и проверка сокета:

```bash
/etc/init.d/php8-fpm enable
/etc/init.d/php8-fpm restart
ls -l /run/php8-fpm.sock
```

### 15.3. nginx: конфиг на 8080, корень сайта на USB

uhttpd (LuCI) занимает 80/443, поэтому nginx переводим на 8080 и отключаем его UCI-генератор — иначе он попытается поднять свой сервер на 80 и не стартует. Вставьте блок целиком (heredoc с кавычками 'EOF' сохранит `$` как есть):

```bash
uci set nginx.global.uci_enable='false'
uci commit nginx
mkdir -p /var/log/nginx /mnt/sda1/www
cat > /etc/nginx/nginx.conf <<'EOF'
user nobody nogroup;
worker_processes 2;
error_log /var/log/nginx/error.log warn;
events {
  worker_connections 256;
}
http {
  include /etc/nginx/mime.types;
  default_type application/octet-stream;
  sendfile on;
  keepalive_timeout 65;
  access_log /var/log/nginx/access.log;
  client_max_body_size 512m;
  server {
    listen 8080;
    server_name _;
    root /mnt/sda1/www;
    index index.php index.html;
    location / {
      try_files $uri $uri/ /index.php?$query_string;
    }
    location ~ \.php$ {
      include fastcgi_params;
      fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
      fastcgi_pass unix:/run/php8-fpm.sock;
    }
  }
}
EOF
```

Проверки и старт:

```bash
ls /etc/nginx/fastcgi_params    # должен существовать (идёт с пакетом nginx)
nginx -t                         # ожидание: «syntax is ok» и «test is successful»
/etc/init.d/nginx enable
/etc/init.d/nginx restart
netstat -tlnp | grep 8080        # LISTEN на 0.0.0.0:8080
```

Если fastcgi_params не существует — вместо строки `include fastcgi_params;` добавьте в location:

```nginx
fastcgi_param QUERY_STRING $query_string;
fastcgi_param REQUEST_METHOD $request_method;
fastcgi_param CONTENT_TYPE $content_type;
fastcgi_param CONTENT_LENGTH $content_length;
fastcgi_param HTTPS off;
fastcgi_param REDIRECT_STATUS 200;
```

### 15.4. MariaDB: каталог данных на USB

Конфиги пакета: `/etc/mysql/my.cnf` — только заголовок и `!includedir /etc/mysql/conf.d/`; главный — `/etc/mysql/conf.d/50-server.cnf` (в нём закомментированный `# datadir = /srv/mysql`); `60-galera.cnf` — настройки кластера Galera, всё закомментировано и не мешает. Init-скрипт называется `/etc/init.d/mysqld` и читает UCI-файл `/etc/config/mysqld`: по умолчанию `enabled '0'` — без включения сервис не стартует; опция `init '1'` — при первом старте скрипт сам создаёт системные таблицы (mysql_install_db) и сам делает chown под пользователя mariadb.

Каталог на USB, datadir в конфиге, включение сервиса:

```bash
mkdir -p /mnt/sda1/mariadb
chown -R mariadb:mariadb /mnt/sda1/mariadb
sed -i 's|^# datadir.*|datadir               = /mnt/sda1/mariadb|' /etc/mysql/conf.d/50-server.cnf
grep -n datadir /etc/mysql/conf.d/50-server.cnf
uci set mysqld.general.enabled='1'
uci commit mysqld
/etc/init.d/mysqld enable
/etc/init.d/mysqld start
```

Первый старт занимает 10–30 секунд (инициализация системных таблиц). Проверка:

```bash
netstat -tln | grep 3306                       # LISTEN на 127.0.0.1:3306
ps | grep -iE "maria|mysqld" | grep -v grep    # процесс mysqld от пользователя mariadb
logread | grep -iE "mysqld|maria" | tail -10   # «ready for connections», сокет /var/run/mysql/mysql.sock
```

Если init не инициализировал базу:

```bash
mariadb-install-db --user=mariadb --datadir=/mnt/sda1/mariadb && /etc/init.d/mysqld restart
```

Warning'и при первом старте («--innodb-file-per-table is deprecated», «Could not open mysql.plugin table») — безвредны: второй возникает во время инсталляции, до создания системных таблиц.

### 15.5. Безопасность MariaDB и база под сайт

```bash
mysql_secure_installation
```

Ответы (проверено на живом роутере, MariaDB 11.8): текущий пароль root — просто Enter (он пустой); «Switch to unix_socket authentication?» — Y (root ходит через unix-сокет, пароль не нужен); «Change the root password?» — n; «Remove anonymous users?» — Y; «Disallow root login remotely?» — Y; «Remove test database and access to it?» — Y; «Reload privilege tables now?» — Y.

Создайте базу и пользователя для сайта одним блоком (пароль замените на свой):

```bash
mysql -u root <<'EOF'
CREATE DATABASE web CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'web'@'localhost' IDENTIFIED BY 'ПАРОЛЬ_web';
GRANT ALL PRIVILEGES ON web.* TO 'web'@'localhost';
FLUSH PRIVILEGES;
EOF
```

Пользователь `web` получает права только на свою базу — скрипты, ошибочно подключённые с чужими правами, получат «Access denied», это норма.

### 15.6. Проверка связки

```bash
echo '<?php phpinfo(); ?>' > /mnt/sda1/www/index.php
```

В браузере откройте http://192.168.0.1:8080/ — должна открыться страница phpinfo; в ней ищите секции mysqli и pdo_mysql.

Тест базы (замените ПАРОЛЬ_web на ваш):

```bash
cat > /mnt/sda1/www/dbtest.php <<'EOF'
<?php
$c = @new mysqli("127.0.0.1", "web", "ПАРОЛЬ_web", "web");
if ($c->connect_error) { die("FAIL: " . $c->connect_error); }
echo "mysqli OK: " . $c->server_info;
$c->close();
EOF
```

Откройте http://192.168.0.1:8080/dbtest.php — ожидание «OK: MariaDB отвечает». После проверки удалите: `rm /mnt/sda1/www/dbtest.php`.

Если ответ «FAIL: No such file or directory» — MariaDB слушает только unix-сокет: возьмите путь из `grep -n "socket" /ПУТЬ/конфига.cnf` и укажите его шестым аргументом mysqli: `new mysqli(null, "web", "ПАРОЛЬ_web", "web", null, "/путь/сокета.sock")`. Либо сообщите — включим TCP-прослушивание в конфиге.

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

- **«No Such file or directory» при scp** — не та папка или многострочная команда в PowerShell. Все команды на ПК — одной строкой.
- **`/usr/libexec/sftp-server: not found`** — Dropbear без SFTP; `scp -O`.
- **apk не находит зависимости** — WAN не поднят: подключите WAN, проверьте `ping 8.8.8.8`, затем `apk update` и повторите установку.
- **fw4 отказывается рестартовать («The rendered ruleset contains errors»)** — в `/etc/nftables.d/` не место чужим таблицам; в исправленной версии скрипта таблица живёт в `/etc/ru-direct.nft`. Старый битый файл из nftables.d скрипт удаляет сам при apply.
- **«ОШИБКА: WAN не поднят/не найден» при apply** — netifd занял default в main своим awg-маршрутом. Скрипт v6 делает fallback: шлюз и интерфейс берутся из `ifstatus wan` (поля `nexthop` и `l3_device` — поля `gateway` там нет!). Либо настройте fail-open (метрика 10 выше) — тогда non-VPN default всегда виден.
- **RU-трафик уходит в туннель** — таблица 100 содержит `dev awg` (наследие ранней версии скрипта): `ip route replace default via <шлюз> dev eth1 table 100`, затем `apply` свежим скриптом.
- **Интерфейсы AWG поднялись, а в `ip rule` нет правила туннеля** — не включена галочка **Route Allowed IPs** у пира: `uci set network.@amneziawg_awg[0].route_allowed_ips='1'`, commit, `ifdown awg && ifup awg`.
- **`ifdown awg` и сразу `ip route get` показывает старый путь** — ifdown асинхронен, делайте `sleep 5` перед проверкой.
- **Нужен быстрый fail-open без ifdown** — удалите default туннеля: `ip route del default dev awg`; проверьте `ip route get 140.82.121.4` (ожидаю `via 192.168.1.1 dev eth1`). Восстановление: `ifup awg` — маршрут вернётся, но при мёртвом туннеле он снова станет чёрной дырой: перед этим проверьте свежий хендшейк в `awg show awg`.
- **Хендшейка нет, RX ≈ 0, TX растёт** — параметры обфускации (Jc/Jmin/Jmax/S1/S2/H1–H4) не совпадают с серверными.
- **curl: not found** — его нет в базе: `apk add curl`.
- **«Transmission not enabled» в логе при работающем демоне** — в `/etc/config/transmission` есть лишняя пустая секция (обычно после повторного `uci add`): init-скрипт обрабатывает все секции по очереди и ругается на пустые. Должна быть ровно одна секция: проверьте `uci show transmission`, дубликат удалите (`uci delete transmission.<id>`, затем `uci commit transmission`).
- **Демон работает от root, а не от transmission** (в `ps w` колонка владельца — root) — в секции не заполнены user/group; скрипт v7 не сможет пометить его трафик, и качание пойдёт через VPN. Проверка: `uci show transmission | grep -E "user|group"`.
- **«Error: Unable to save resume file: No such file or directory» в веб-морде, торренты на 0%** — в config_dir нет подкаталогов `resume`/`torrents`/`blocklists` (init-скрипт создаёт их только если сам создаёт config_dir) либо носитель отмонтировался. Проверьте `df -h /mnt/sda1`, создайте каталоги (`mkdir -p /mnt/sda1/torrents/transmission/resume /mnt/sda1/torrents/transmission/torrents /mnt/sda1/torrents/transmission/blocklists`), затем `chown -R transmission:transmission /mnt/sda1/torrents`, `/etc/init.d/transmission restart` и снова Start в веб-морде.
- **Скорость низкая, хотя путь прямой** — счётчик `meta skuid` учитывает только исходящий трафик демона (ACK, запросы, отдача): при скачивании 4 ГБ там будет лишь ~300 МБ — это норма, а не «потеря». Скорость качания диктует сворм: Inspector → Peers (сколько сидов и с какими каналами). Контрольный тест — заведомо популярная раздача с большим числом сидов.
- **Сворм большой (сотни/тысячи сидов), а скорость всё равно средняя** — это норма: суммарный аплинк сидов делится между всеми личерами. Роутерный рычаг — больше одновременных подключений: `uci set transmission.@transmission[0].peer_limit_per_torrent='150'`, `uci set transmission.@transmission[0].peer_limit_global='500'`, `uci commit transmission`, `/etc/init.d/transmission restart`. Дополнительный контроль — та же раздача в клиенте на ПК: если и там столько же, скорость даёт сворм, а не схема.
- **DLNA-сервер не виден на ТВ** — демон не запущен (enabled='1' в `/etc/config/minidlna`, затем `/etc/init.d/minidlna restart`) или ТВ подключён к гостевой сети. Проверка: `netstat -lnp | grep 8200`, `logread | grep minidlna`.
- **На ТВ файл не проигрывается** — DLNA не транскодирует: нужен кодек, который умеет сам телевизор (HEVC 4K есть не у всех моделей).
- **После AdGuard Home сеть без DNS** — мастер не завершён или сервис упал: откат по шагу 10.2 (вернуть порт 53 dnsmasq'у и остановить adguardhome).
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
