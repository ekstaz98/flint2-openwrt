#!/bin/sh
# ============================================================
# RU-direct v8 для OpenWrt 24.10+/25.x
# v8: файл исключений $EXTRA (/etc/extra-cidr.txt) — зарубежные подсети с прямым
#     путём (например, Беларусь); строки мержатся в тот же nft-набор.
# v7: весь трафик демона Transmission (если установлен) идёт напрямую, мимо VPN:
#     nft помечает пакеты по uid демона (+connmark), ip rule уводит метку в таблицу 100 (WAN)
# Российские IPv4-подсети идут напрямую (через WAN/ONT МТС),
# весь остальной трафик — в туннель AmneziaWG.
#
# Список подсетей: /etc/ru-ipv4-cidr.txt (одна CIDR-сеть в строке)
# nft-таблица:     /etc/ru-direct.nft (ОТДЕЛЬНАЯ таблица, грузится скриптом;
#                  в /etc/nftables.d класть нельзя — fw4 её не примет)
#
# Команды (по SSH на роутере):
#   /etc/ru-direct.sh apply    - установить правила
#   /etc/ru-direct.sh remove   - убрать всё, вернуть полный туннель
#   /etc/ru-direct.sh check    - проверить, куда уходит трафик
# ============================================================

LIST=/etc/ru-ipv4-cidr.txt
EXTRA=/etc/extra-cidr.txt   # исключения: зарубежные подсети с прямым путём (может отсутствовать)
NFTFILE=/etc/ru-direct.nft
TBL=100
MARK=65536          # = 0x10000; Podkop использует 0x100000, не конфликтует
PRIO=29999          # до правила wg/awg (30000), чтобы поймать RU-трафик первым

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
    # трафик демона Transmission — напрямую (по uid + conntrack), если демон установлен
    TUID=$(id -u transmission 2>/dev/null)
    SKUID_RULES=""
    if [ -n "$TUID" ]; then
        SKUID_RULES="        meta skuid $TUID ct mark set $MARK counter
        meta skuid $TUID meta mark set $MARK counter"
        echo "Transmission найден (uid $TUID): весь его трафик пойдёт напрямую, мимо VPN"
    else
        [ -x /usr/bin/transmission-daemon ] && echo "ВНИМАНИЕ: transmission-daemon установлен, но пользователь 'transmission' не найден — его трафик пойдёт через VPN (проверьте /etc/passwd)"
    fi
    cat > "$NFTFILE" <<EOF
# RU-direct: трафик к российским IPv4 помечается меткой $MARK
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
$SKUID_RULES
        ip daddr @ru_v4 meta mark set $MARK counter
    }
}
EOF
    # самопроверка синтаксиса до применения
    if ! nft -c -f "$NFTFILE" >/dev/null 2>&1; then
        echo "ОШИБКА: nft не принял файл — правила не применены"
        return 1
    fi
    # пересоздать таблицу
    nft delete table inet rudirect 2>/dev/null
    nft -f "$NFTFILE" || return 1
    # на случай, если раньше файл лежал в nftables.d и ломал fw4
    rm -f /etc/nftables.d/ru-direct.nft
    return 0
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
    echo "--- счётчики nft ---"
    nft list chain inet rudirect prerouting 2>/dev/null || echo "набор rudirect не найден — запустите apply"
    nft list chain inet rudirect output 2>/dev/null | grep skuid || echo "правил Transmission нет (демон не установлен или нужен свежий apply)"
    [ -s "$EXTRA" ] && echo "Исключения: подключён файл $EXTRA"
    ;;
  remove)
    nft delete table inet rudirect 2>/dev/null
    ip rule del fwmark $MARK table $TBL 2>/dev/null
    ip route del table $TBL 2>/dev/null
    rm -f "$NFTFILE" /etc/hotplug.d/iface/99-ru-direct
    [ -f /etc/init.d/ru-direct ] && { /etc/init.d/ru-direct disable; rm -f /etc/init.d/ru-direct; }
    echo "Правила RU-direct удалены."
    ;;
  *)
    echo "Использование: $0 apply | remove | check"
    ;;
esac
