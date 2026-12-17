#!/bin/sh
# ============================================================
# samba-setup.sh — шаг 11 инструкции: сетевая папка с USB
# v1.0, 16.12.2026. Каноническое место: /root/scripts/samba-setup.sh
#
# Использование: sh samba-setup.sh [имя-шары]  (по умолчанию storage)
# Гость без пароля: запись в корень диска требует chmod 777 /mnt/sda1 —
# новые файлы и папки получат нормальные маски (0664/0775).
# Требует: sh install.sh samba и смонтированный USB.
# Доступ: \\192.168.0.1\storage (Windows) или SMB 192.168.0.1, guest (Android).
# Автообнаружение может не сработать (wsdd2 не ставили) — путь вбить руками.
# Для монтажа 4K в Premiere эту папку использовать НЕ стоит — только хранение/просмотр.
# ============================================================

die() { echo "ОШИБКА: $*"; exit 1; }

SHARE="${1:-storage}"

[ -d /mnt/sda1 ] || die "USB не смонтирован — сначала: transmission-setup.sh mount"
[ -f /etc/init.d/samba4 ] || die "пакет не установлен: sh install.sh samba"

chmod 777 /mnt/sda1

# идемпотентность: не дублировать шару с тем же именем при повторном запуске
if uci -q show samba4 2>/dev/null | grep -q "name='$SHARE'"; then
    echo "Шара '$SHARE' уже настроена — обновляю только сервис."
else
    uci -q get samba4.@samba[0] >/dev/null || uci add samba4 samba
    uci set samba4.@samba[0].disabled=0
    uci set samba4.@samba[0].description='Flint 2 storage'
    uci add samba4 sambashare
    uci set samba4.@sambashare[-1].name="$SHARE"
    uci set samba4.@sambashare[-1].path=/mnt/sda1
    uci set samba4.@sambashare[-1].read_only=no
    uci set samba4.@sambashare[-1].guest_ok=yes
    uci set samba4.@sambashare[-1].create_mask=0664
    uci set samba4.@sambashare[-1].dir_mask=0775
    uci commit samba4
fi
/etc/init.d/samba4 enable
/etc/init.d/samba4 restart

sleep 3
echo "== Шара готова: \\\\192.168.0.1\\$SHARE (гость, запись разрешена)."
echo "   Если Windows её не видит — вбейте путь руками в проводнике."
