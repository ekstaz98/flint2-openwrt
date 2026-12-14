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
