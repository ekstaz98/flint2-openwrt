#!/bin/sh
# ============================================================
# cron-setup.sh — шаг 9.3 инструкции: расписание обновлений и бэкапов
# v1.0, 16.12.2026. Каноническое место: /root/scripts/cron-setup.sh
#
# RU-список — понедельник 04:30 (ru-update.sh), бэкап — воскресенье 03:00 (backup.sh).
# Идемпотентно: повторный запуск не создаст дубликаты строк.
# То же самое видно в LuCI: Система → Задачи по расписанию.
# Требует: ru-update.sh и backup.sh уже в /etc (ставит tools/install.ps1).
# ============================================================

mkdir -p /etc/crontabs
[ -f /etc/crontabs/root ] || touch /etc/crontabs/root

add() {
    grep -qF "$1" /etc/crontabs/root 2>/dev/null || echo "$1" >> /etc/crontabs/root
}
add "30 4 * * 1 /etc/ru-update.sh"
add "0 3 * * 0 /etc/backup.sh"

/etc/init.d/cron restart
echo "== Текущий crontab:"
cat /etc/crontabs/root
echo "   Если строки не сработали — проверьте: logread | grep cron"
