#!/bin/sh
# ============================================================
# status.sh — полная проверка здоровья роутера (Flint 2 / OpenWrt 25.12.6)
# v1.0, 16.12.2026. Каноническое место: /root/scripts/status.sh
# Запуск: sh status.sh   (аргументов нет)
#
# Собирает в одном месте всё, что в инструкции проверялось по отдельности:
# система, USB, маршруты и правила RU-direct/торрентов, туннель AWG, DNS
# (включая детектор заглушек МГТС), сервисы, порты, cron.
# Пинг — грубый индикатор: ICMP к 1.1.1.1 рет-лимитится Cloudflare и
# деприоритизируется — потери в пинге не равны потерям TCP (урок 16.12.2026).
# ============================================================

line() { echo; echo "========== $* =========="; }

line "Система"
uptime
free -m | head -n 3

line "USB-носитель"
df -h /mnt/sda1 2>/dev/null || echo "НЕ СМОНТИРОВАН — проверьте /etc/config/fstab и USB"

line "Связь"
ping -c1 -W2 192.168.1.1 >/dev/null 2>&1 && echo "ZTE-терминал (192.168.1.1): ок" || echo "ZTE-терминал: НЕ ОТВЕЧАЕТ"
ping -c2 -W2 77.88.8.8  >/dev/null 2>&1 && echo "RU напрямую (77.88.8.8):   ок" || echo "RU напрямую: НЕТ ОТВЕТА"
ping -c2 -W3 8.8.8.8    >/dev/null 2>&1 && echo "Зарубежье через туннель:  ок" || echo "Зарубежье: НЕТ ОТВЕТА (туннель?)"
echo "(потери пинга ≠ потери TCP: для браузинга смотрите фактическое открытие сайтов)"

line "Маршруты и правила"
ip route show default
echo "-- ip rule (ожидание: fwmark 0x10000 -> 100 prio 29999; fwmark 0x2000 -> 260 prio 50):"
ip rule | grep fwmark || echo "правил нет — /etc/ru-direct.sh apply"
echo "-- RU (77.88.8.8 mark 65536) — ожидание via ... dev eth1:"
ip route get 77.88.8.8 mark 65536 2>/dev/null | head -n1
echo "-- Не-RU (8.8.8.8) — ожидание dev awg:"
ip route get 8.8.8.8 2>/dev/null | head -n1
echo "-- таблица 260 (торренты: default через WAN + локальные сети br-lan/tailscale0):"
ip route show table 260 2>/dev/null || echo "пусто"

line "Туннель AmneziaWG"
awg show awg 2>/dev/null | tail -n 8 || echo "интерфейс не поднят — awg-mgr.sh on (или check)"
echo "-- счётчики nft (растут = маркировка работает):"
nft list chain inet rudirect prerouting 2>/dev/null | grep counter | head -n 2
nft list chain inet torrentdirect out 2>/dev/null | grep counter | head -n 2

line "DNS"
echo "-- dnsmasq: port=$(uci -q get dhcp.@dnsmasq[0].port)  noresolv=$(uci -q get dhcp.@dnsmasq[0].noresolv)  dhcp_option=$(uci -q get dhcp.lan.dhcp_option)"
echo "-- живой запрос ya.ru через роутер:"
nslookup ya.ru 127.0.0.1 2>&1 | tail -n 4
echo "-- проверка подмен МГТС (chatgpt.com):"
CHG=$(nslookup chatgpt.com 127.0.0.1 2>/dev/null | grep -i '^Address')
case "$CHG" in
    *8.6.112.*|*8.47.69.*|*2a06:98c1:312*)
        echo "!! ПОДМЕНА МГТС: в ответе заглушки ($CHG). DoH-апстрим не сработал —"
        echo "   см. шаг 10.3/10.6: upstream https://9.9.9.9/dns-query + direct-route," ;;
    "") echo "нет ответа — DNS мёртв" ;;
    *)  echo "чисто ($CHG)" ;;
esac
echo "-- маршрут 9.9.9.9 (DoH должен идти мимо туннеля):"
ip route get 9.9.9.9 2>/dev/null | head -n1

line "Сервисы"
for s in uhttpd nginx php8-fpm mysqld transmission minidlna samba4 tailscale adguardhome cron vnstat; do
    if [ -f "/etc/init.d/$s" ]; then
        if /etc/init.d/$s enabled 2>/dev/null; then EN=включён; else EN=выключен; fi
        # у части init-скриптов (php8-fpm) нет команды status — печатают usage
        ST=$(/etc/init.d/$s status 2>/dev/null | head -n1)
        case "$ST" in *"Syntax:"*|*"Available commands"*|"") ST="?" ;; esac
        printf "  %-12s %s (%s)\n" "$s" "$EN" "$ST"
    fi
done

line "Порты"
netstat -tlnp 2>/dev/null | grep -E ':(53|3000|8080|3306|9091|8200)[[:space:]]' || echo "ничего из 53/3000/8080/3306/9091/8200 не слушается"

line "Cron"
cat /etc/crontabs/root 2>/dev/null || echo "пусто"

echo
echo "Готово. Полные подробности — в инструкции (docs/flint2-openwrt-setup.md), раздел «Диагностика»."
