#!/bin/sh
# ============================================================
# backup.sh — шаг 9.2 инструкции: бэкап конфига на USB
# v1.0, 16.12.2026. Каноническое место: /etc/backup.sh (вызывается по cron)
#
# В архив попадает /etc (настройки и список пакетов) — свежий архив на USB
# = быстрая точка восстановления. Хранятся последние 4 копии.
# Расписание ставит: cron-setup.sh (воскресенье 03:00).
# ============================================================

mkdir -p /mnt/sda1/backup || { echo "$(date) — ОШИБКА: /mnt/sda1 недоступен"; exit 1; }
if sysupgrade -b /mnt/sda1/backup/flint2-$(date +%F).tar.gz; then
    cd /mnt/sda1/backup && ls -t flint2-*.tar.gz 2>/dev/null | tail -n +5 | xargs -r rm -f
    echo "$(date) — бэкап готов"
else
    echo "$(date) — ОШИБКА: sysupgrade -b не прошёл"
    exit 1
fi
