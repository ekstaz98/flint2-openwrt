#!/bin/sh
# ============================================================
# dns-aguard.sh — DNS-шаги AdGuard Home (Flint 2, шаг 10 инструкции)
# v1.1, 20.12.2026: on заодно ставит DHCP-опцию 6 (как и обещает инструкция,
#   шаг 10.2) — клиенты не остаются без DNS, пока поднимается AdGuard Home.
# v1.0, 16.12.2026. Каноническое место: /root/scripts/dns-aguard.sh
#
# on            — освободить порт 53 (dnsmasq port=0) + DHCP-опция 6 (192.168.0.1)
# dhcp-option   — опция 6 в DHCP: клиенты получают 192.168.0.1 как DNS
#                 (ПОСЛЕ завершения мастера AGH, шаг 10.3)
# direct-route  — статический маршрут 9.9.9.9 через WAN: DoH-апстрим AGH
#                 перестаёт зависеть от туннеля AmneziaWG (проверено 16.12.2026 —
#                 фикс «chatgpt не открывается при деградации туннеля»)
# off           — откат: порт 53 вернуть dnsmasq, adguardhome остановить
# check         — порты, DHCP-опция, живой nslookup
#
# Уроки 15–16.12:
#  - dnsmasq с port=0 НЕ рекламирует DNS в DHCP — шаги «on» и «dhcp-option»
#    нельзя разносить надолго, клиенты останутся без DNS;
#  - «Тест upstream» панели AGH даёт ложные сбои — критерий живой nslookup;
#  - в «Адреса серверов» только DoH (https://9.9.9.9/dns-query), НЕ 1.1.1.1/8.8.8.8
#    (это адреса проверок туннеля/RU-direct), «Резервные» = 192.168.1.1;
#  - после смены DNS-пути на ПК обязателен ipconfig /flushdns (браузер держит
#    кэш заглушек).
# ============================================================

die() { echo "ОШИБКА: $*"; exit 1; }

cmd_on() {
    uci set dhcp.@dnsmasq[0].port=0
    uci commit dhcp
    /etc/init.d/dnsmasq restart
    echo "== Порт 53 освобождён для AdGuard Home."
    # dnsmasq с port=0 не рекламирует DNS в DHCP — опцию 6 ставим сразу
    cmd_dhcp_option
    echo "   ВНИМАНИЕ: до завершения мастера AGH сеть БЕЗ DNS — не прерывайтесь."
    echo "   Мастер: http://192.168.0.1:3000 (шаг 10.3: порт 53 на всех интерфейсах,"
    echo "   «Адреса серверов» = https://9.9.9.9/dns-query, «Резервные» = 192.168.1.1, таймаут 2 с)."
    echo "   Сразу после мастера: $0 dhcp-option"
}

cmd_dhcp_option() {
    CUR=$(uci -q get dhcp.lan.dhcp_option)
    case " $CUR " in
        *"6,192.168.0.1"*)
            echo "Опция 6 уже есть: $CUR" ;;
        *)
            uci add_list dhcp.lan.dhcp_option='6,192.168.0.1'
            uci commit dhcp
            /etc/init.d/dnsmasq restart
            echo "== Опция 6 добавлена (192.168.0.1 как DNS для клиентов)."
            echo "   На ПК обновите аренду: ipconfig /renew, затем ipconfig /all —"
            echo "   строка «DNS-серверы: 192.168.0.1» обязательна." ;;
    esac
}

cmd_direct_route() {
    if uci -q show network 2>/dev/null | grep -q "9.9.9.9"; then
        echo "Маршрут 9.9.9.9 уже в UCI:"
    else
        GW=$(ifstatus wan 2>/dev/null | sed -n 's/.*"nexthop"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)
        [ -n "$GW" ] || GW=192.168.1.1
        uci add network route
        uci set network.@route[-1].interface=wan
        uci set network.@route[-1].target=9.9.9.9
        uci set network.@route[-1].netmask=255.255.255.255
        uci set network.@route[-1].gateway="$GW"
        uci commit network
        /etc/init.d/network reload
        echo "== Маршрут 9.9.9.9 -> WAN (шлюз $GW) добавлен, переживает перезагрузку."
    fi
    ip route get 9.9.9.9 2>/dev/null | head -n1
    echo "   Проверка на ПК: nslookup chatgpt.com 192.168.0.1 — адрес должен совпасть"
    echo "   с ответом публичного резольвера (не 8.6.112.0 / 8.47.69.0 — это заглушки МГТС)."
}

cmd_off() {
    uci set dhcp.@dnsmasq[0].port=53
    uci commit dhcp
    [ -f /etc/init.d/adguardhome ] && /etc/init.d/adguardhome stop
    /etc/init.d/dnsmasq restart
    echo "== DNS вернулся к dnsmasq (порт 53), adguardhome остановлен."
    echo "   На клиентах уже выданные аренды остаются без DNS — обновите: ipconfig /renew."
}

cmd_check() {
    echo "-- порт 53 и панель AGH:"
    netstat -lnp 2>/dev/null | grep -E ':53[[:space:]]|:3000[[:space:]]' || echo "  ничего не слушается"
    echo "-- dhcp_option: $(uci -q get dhcp.lan.dhcp_option || echo 'нет')"
    echo "-- dnsmasq port: $(uci -q get dhcp.@dnsmasq[0].port)"
    echo "-- живой nslookup ya.ru через роутер:"
    nslookup ya.ru 127.0.0.1 2>&1 | tail -n 4
    echo "-- чатgpt-проверка (заглушки МГТС?):"
    nslookup chatgpt.com 127.0.0.1 2>/dev/null | grep -i address || echo "  нет ответа"
}

case "$1" in
    on)           cmd_on ;;
    dhcp-option)  cmd_dhcp_option ;;
    direct-route) cmd_direct_route ;;
    off)          cmd_off ;;
    check)        cmd_check ;;
    *) echo "Использование: $0 on | dhcp-option | direct-route | off | check" ;;
esac
