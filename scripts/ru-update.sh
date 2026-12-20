#!/bin/sh
# ============================================================
# ru-update.sh — шаг 9.1 инструкции: обновление RU-списка ScaniteX
# v1.1, 20.12.2026: загрузка через wget (есть в базовой системе) с откатом
#   на curl, если он установлен — раньше скрипт требовал curl, которого в
#   базовом OpenWrt нет, и молча падал по cron.
# v1.0, 16.12.2026. Каноническое место: /etc/ru-update.sh (вызывается по cron)
#
# Скачивает свежий список (~11 180 префиксов), проверяет количество,
# меняет /etc/ru-ipv4-cidr.txt и перезаливает nft через ru-direct.sh apply.
# При сбое применения сам откатывается к прежнему списку.
# Расписание ставит: cron-setup.sh (понедельник 04:30).
# Исключения (/etc/extra-cidr.txt) не трогает — их не придётся вписывать заново.
# ============================================================

URL='https://scanitex.com/ru/resources/ip-ranges/ru/download/cidr'
if command -v curl >/dev/null 2>&1; then
    curl -fsSL --max-time 60 "$URL" -o /tmp/ru-raw.txt
else
    wget -q -T 60 -O /tmp/ru-raw.txt "$URL"
fi || { echo "$(date) — ОШИБКА: не удалось скачать RU-список (сеть/WAN?)"; exit 1; }
[ -s /tmp/ru-raw.txt ] || { echo "$(date) — ОШИБКА: скачан пустой файл"; exit 1; }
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
