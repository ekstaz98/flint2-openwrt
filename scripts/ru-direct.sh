#!/bin/sh
# ============================================================
# RU-direct v9 для OpenWrt 24.10+/25.x (Flint 2)
#
# v9: торренты-мимо-VPN встроены в скрипт. Отдельная nft-таблица
#     torrentdirect помечает ВЕСЬ трафик демона Transmission (по uid) меткой
#     0x2000, ip rule fwmark 0x2000 -> таблица 260 (приоритет 50) уводит его
#     напрямую через WAN. Подтверждено дампами 16.12.2026: трекер, DHT и все
#     пиры (включая зарубежных) идут напрямую.
#     В v7/v8 то же делалось правилами meta skuid внутри таблицы rudirect —
#     теперь выделено в отдельную таблицу (чистое разделение с RU-маркировкой).
# v8: файл исключений $EXTRA (/etc/extra-cidr.txt) — зарубежные подсети с прямым
#     путём (например, Беларусь); строки мержатся в тот же nft-набор.
# v7: восстановление connmark в output (стабильность соединений).
# Российские IPv4-подсети идут напрямую (через WAN/ONT МТС),
# весь остальной трафик — в туннель AmneziaWG.
#
# Список подсетей: /etc/ru-ipv4-cidr.txt (одна CIDR-сеть в строке)
# nft-таблицы:     /etc/ru-direct.nft (rudirect + torrentdirect, грузятся скриптом;
#                  в /etc/nftables.d класть нельзя — fw4 её не примет)
#
# Команды (по SSH на роутере):
#   /etc/ru-direct.sh apply    - установить правила (idempotent)
#   /etc/ru-direct.sh remove   - убрать всё, вернуть полный туннель
#   /etc/ru-direct.sh check    - проверить, куда уходит трафик
#   /etc/ru-direct.sh boot     - восстановить после загрузки (вызывает init/hotplug)
# ============================================================

LIST=/etc/ru-ipv4-cidr.txt
EXTRA=/etc/extra-cidr.txt   # исключения: зарубежные подсети с прямым путём (может отсутствовать)
NFTFILE=/etc/ru-direct.nft
TBL=100
MARK=65536          # 0x10000; Podkop использует 0x100000, не конфликтует
PRIO=29999          # до правила wg/awg (30000), чтобы поймать RU-трафик первым
TMARK=8192          # 0x2000 — метка торрентов
TTBL=260            # таблица прямого пути торрентов
TPRIO=50            # раньше прочих правил — демон ходит напрямую всегда

get_wan() {
    # сначала default-маршрут НЕ через VPN-интерфейсы (awg/wg/tun)
    ROUTE=$(ip -4 route show default 2>/dev/null | grep -Ev 'dev (awg|wg|tun)' | head -n1)
    if [ -n "$ROUTE" ]; then
        GW=$(echo "$ROUTE" | sed -n 's/.* via \([^ ]*\).*/\1/p')
        DEV=$(echo "$ROUTE" | sed -n 's/.* dev \([^ ]*\).*/\1/p')
        [ -n "$DEV" ] || return 1
        return 0
    fi
    # fallback: шлюз и интерфейс WAN из состояния netifd (ifstatus wan);
    # нужно, когда awg занял default в main-таблице
    ST=$(ifstatus wan 2>/dev/null)
    [ -n "$ST" ] || return 1
    GW=$(echo "$ST" | sed -n 's/.*"nexthop"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)
    DEV=$(echo "$ST" | sed -n 's/.*"l3_device"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)
    [ -n "$DEV" ] || DEV=$(echo "$ST" | sed -n 's/.*"device"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)
    [ -n "$GW" ] && [ -n "$DEV" ] || return 1
    return 0
}

do_nft() {
    [ -f "$LIST" ] || { echo "ОШИБКА: нет файла $LIST"; return 1; }
    ELEMS=$(awk 'NR>1{printf ", "} {printf "%s", $0}' "$LIST")
    # исключения: зарубежные подсети с прямым путём (например, Беларусь)
    if [ -s "$EXTRA" ]; then
        EXT_TMP=$(grep -E '^([0-9]{1,3}\.){3}[0-9]{1,3}/[0-9]{1,2}$' "$EXTRA")
        if [ -z "$EXT_TMP" ]; then
            echo "ВНИМАНИЕ: в $EXTRA нет корректных CIDR — исключения НЕ применены"
        else
            echo "Исключения: $(echo "$EXT_TMP" | wc -l) префиксов из $EXTRA"
            ELEMS="$ELEMS, $(echo "$EXT_TMP" | awk 'NR>1{printf ", "}{printf "%s", $0}')"
        fi
    fi
    cat > "$NFTFILE" <<EOF
# RU-direct v9: трафик к российским IPv4 помечается меткой $MARK
table inet rudirect {
    set ru_v4 {
        type ipv4_addr
        flags interval
        elements = { $ELEMS }
    }
    chain prerouting {
        type filter hook prerouting priority -150; policy accept;
        ip daddr @ru_v4 meta mark set $MARK counter
    }
    chain output {
        type filter hook output priority -150; policy accept;
        ct mark & $MARK != 0 meta mark set ct mark counter
        ip daddr @ru_v4 meta mark set $MARK counter
    }
}
EOF
    # торренты мимо VPN: весь трафик демона Transmission (по uid) -> 0x2000
    TUID=$(id -u transmission 2>/dev/null)
    if [ -n "$TUID" ]; then
        cat >> "$NFTFILE" <<EOF
# торренты-мимо-VPN: весь трафик демона Transmission напрямую
table inet torrentdirect {
    chain out {
        type filter hook output priority -140; policy accept;
        meta skuid $TUID ct mark set $TMARK counter
        meta skuid $TUID meta mark set $TMARK counter
    }
}
EOF
        echo "Transmission найден (uid $TUID): весь его трафик пойдёт напрямую, мимо VPN"
    else
        [ -x /usr/bin/transmission-daemon ] && echo "ВНИМАНИЕ: transmission-daemon установлен, но пользователь 'transmission' не найден — торренты пойдут через VPN (проверьте /etc/passwd)"
    fi
    # самопроверка синтаксиса до применения
    if ! nft -c -f "$NFTFILE" >/dev/null 2>&1; then
        echo "ОШИБКА: nft не принял файл — правила не применены"
        return 1
    fi
    # пересоздать таблицы
    nft delete table inet rudirect 2>/dev/null
    nft delete table inet torrentdirect 2>/dev/null
    nft -f "$NFTFILE" || return 1
    # на случай, если раньше файл лежал в nftables.d и ломал fw4
    rm -f /etc/nftables.d/ru-direct.nft
    echo "Если ранее правила торрентов добавлялись вручную — проверьте дубли: nft list tables"
    return 0
}

# Локальные сети в таблицу торрентов: без них ответы демона клиентам LAN/Tailscale
# получают метку 0x2000, ищутся в таблице 260, где есть только default → WAN,
# и уходят не туда: веб-морда :9091 из LAN не открывается (таймаут).
add_ttbl_local() {
    for NET in $(ip -4 route show dev br-lan scope link 2>/dev/null | awk '{print $1}'); do
        ip route replace "$NET" dev br-lan table $TTBL 2>/dev/null
    done
    if ip link show tailscale0 >/dev/null 2>&1; then
        ip route replace 100.64.0.0/10 dev tailscale0 table $TTBL 2>/dev/null
    fi
}

do_rules() {
    get_wan || { echo "ОШИБКА: WAN не найден (default вне VPN отсутствует, ifstatus wan пуст)"; return 1; }
    if [ -n "$GW" ]; then
        ip route replace default via "$GW" dev "$DEV" table $TBL 2>/dev/null
    else
        ip route replace default dev "$DEV" table $TBL 2>/dev/null
    fi
    ip rule del fwmark $MARK table $TBL 2>/dev/null
    ip rule add fwmark $MARK table $TBL priority $PRIO
    # торренты: отдельная таблица прямого пути (если демон установлен)
    TUID=$(id -u transmission 2>/dev/null)
    if [ -n "$TUID" ]; then
        ip rule del fwmark $TMARK table $TTBL 2>/dev/null
        ip rule add fwmark $TMARK table $TTBL priority $TPRIO
        ip route replace default via "$GW" dev "$DEV" table $TTBL 2>/dev/null
        add_ttbl_local
        echo "Торренты напрямую: uid $TUID -> fwmark 0x2000 -> таблица $TTBL (prio $TPRIO) -> WAN"
    fi
    cat > /etc/hotplug.d/iface/99-ru-direct <<'HOTPLUG'
#!/bin/sh
[ "$ACTION" = ifup ] || exit 0
case "$INTERFACE" in
    awg*|wg*|tun*) exit 0 ;;
esac
/etc/ru-direct.sh boot
HOTPLUG
    chmod +x /etc/hotplug.d/iface/99-ru-direct
    cat > /etc/init.d/ru-direct <<'INIT'
#!/bin/sh /etc/rc.common
START=99
USE_PROCD=0
start() { /etc/ru-direct.sh boot; }
stop() { :; }
INIT
    chmod +x /etc/init.d/ru-direct
    /etc/init.d/ru-direct enable
}

case "$1" in
  apply)
    do_nft && do_rules && echo "Готово. Проверка: /etc/ru-direct.sh check"
    ;;
  boot)
    nft list table inet rudirect >/dev/null 2>&1 || { [ -f "$NFTFILE" ] && nft -f "$NFTFILE" >/dev/null 2>&1; }
    get_wan && {
        if [ -n "$GW" ]; then
            ip route replace default via "$GW" dev "$DEV" table $TBL 2>/dev/null
        else
            ip route replace default dev "$DEV" table $TBL 2>/dev/null
        fi
        ip rule del fwmark $MARK table $TBL 2>/dev/null
        ip rule add fwmark $MARK table $TBL priority $PRIO
        TUID=$(id -u transmission 2>/dev/null)
        if [ -n "$TUID" ]; then
            ip rule del fwmark $TMARK table $TTBL 2>/dev/null
            ip rule add fwmark $TMARK table $TTBL priority $TPRIO
            ip route replace default via "$GW" dev "$DEV" table $TTBL 2>/dev/null
            add_ttbl_local
        fi
    }
    ;;
  check)
    echo "--- default-маршруты ---"
    ip route show default 2>/dev/null
    echo "--- ip rule ---"
    ip rule
    echo "--- ip route get 77.88.8.8 mark 65536 (RU, должно быть WAN/ZTE) ---"
    ip route get 77.88.8.8 mark 65536 2>/dev/null || echo "не применилось"
    echo "--- ip route get 8.8.8.8 (не RU, должно быть awg при поднятом туннеле) ---"
    ip route get 8.8.8.8 2>/dev/null || echo "не применилось"
    echo "--- торренты: таблица $TTBL (прямой путь демона) ---"
    ip route show table $TTBL 2>/dev/null || echo "пусто"
    nft list chain inet torrentdirect out 2>/dev/null || echo "правил торрентов нет (демон не установлен или нужен apply)"
    echo "--- счётчики nft (RU) ---"
    nft list chain inet rudirect prerouting 2>/dev/null || echo "набор rudirect не найден — запустите apply"
    echo "--- DNS: прямой маршрут 9.9.9.9 (DoH мимо туннеля) ---"
    DEV_W=$(ip -4 route show default 2>/dev/null | grep -Ev 'dev (awg|wg|tun)' | sed -n 's/.* dev \([^ ]*\).*/\1/p' | head -n1)
    RG=$(ip route get 9.9.9.9 2>/dev/null | head -n1)
    case "$RG" in
        *"dev awg"*|*"dev wg"*) echo "9.9.9.9 идёт через туннель — DNS зависит от VPN. Примените: dns-aguard.sh direct-route" ;;
        *"dev $DEV_W"*) echo "9.9.9.9 напрямую: $RG (DoH живёт и без туннеля)" ;;
        *) echo "$RG" ;;
    esac
    [ -s "$EXTRA" ] && echo "Исключения: подключён файл $EXTRA"
    ;;
  remove)
    nft delete table inet rudirect 2>/dev/null
    nft delete table inet torrentdirect 2>/dev/null
    ip rule del fwmark $MARK table $TBL 2>/dev/null
    ip rule del fwmark $TMARK table $TTBL 2>/dev/null
    ip route del table $TBL 2>/dev/null
    ip route del table $TTBL 2>/dev/null
    rm -f "$NFTFILE" /etc/hotplug.d/iface/99-ru-direct
    [ -f /etc/init.d/ru-direct ] && { /etc/init.d/ru-direct disable; rm -f /etc/init.d/ru-direct; }
    echo "Правила RU-direct и торрентов-мимо-VPN удалены."
    ;;
  *)
    echo "Использование: $0 apply | remove | check | boot"
    ;;
esac
