#!/bin/sh
# ============================================================
# dns-survival.sh — живучий DNS на dnsmasq, вариант без AdGuard Home
# (шаг 10.5 инструкции; проверено 15.12.2026)
# v1.0, 16.12.2026. Каноническое место: /root/scripts/dns-survival.sh
#
# on     — dnsmasq сам резольвер: noresolv=1 (апстримы больше не берутся из
#          конфига туннеля) + сервер 192.168.1.1 (DNS терминала провайдера)
# off    — вернуть автодетект апстримов (удалить noresolv и server)
# check  — настройки и живой nslookup
#
# Смысл: по умолчанию dnsmasq читает DNS из /tmp/resolv.conf.d/resolv.conf.auto,
# куда netifd кладёт DNS туннеля awg — при смерти туннеля все запросы уходят в никуда.
# noresolv=1 отвязывает DNS от туннеля: канал жив — DNS жив.
# Цена: провайдер видит все DNS-запросы (шифрованный путь — только DoH в AGH, шаг 10.3).
# Нюанс МГТС: внешний порт 53 фильтруется — сторонние DNS (77.88.8.8 и т.п.) как
# апстрим НЕ годятся, работает только DNS терминала 192.168.1.1.
# ============================================================

cmd_on() {
    uci set dhcp.@dnsmasq[0].noresolv=1
    uci -q delete dhcp.@dnsmasq[0].server
    uci add_list dhcp.@dnsmasq[0].server=192.168.1.1
    uci commit dhcp
    /etc/init.d/dnsmasq restart
    echo "== dnsmasq теперь резольвер сам: noresolv=1, апстрим 192.168.1.1."
    echo "   DNS больше не зависит от туннеля awg. Первый запрос медленный (кэш пустой),"
    echo "   остальные мгновенные. Проверка:"
    nslookup ya.ru 127.0.0.1 2>&1 | tail -n 4
}

cmd_off() {
    uci -q delete dhcp.@dnsmasq[0].noresolv
    uci -q delete dhcp.@dnsmasq[0].server
    uci commit dhcp
    /etc/init.d/dnsmasq restart
    echo "== Автодетект апстримов возвращён (dnsmasq берёт DNS из netifd, включая туннель)."
}

cmd_check() {
    echo "-- noresolv: $(uci -q get dhcp.@dnsmasq[0].noresolv || echo 'нет (автодетект)')"
    echo "-- server:   $(uci -q get dhcp.@dnsmasq[0].server || echo 'нет')"
    echo "-- живой nslookup ya.ru:"
    nslookup ya.ru 127.0.0.1 2>&1 | tail -n 4
}

case "$1" in
    on)    cmd_on ;;
    off)   cmd_off ;;
    check) cmd_check ;;
    *) echo "Использование: $0 on | off | check" ;;
esac
