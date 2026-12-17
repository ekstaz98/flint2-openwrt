#!/bin/sh
# ============================================================
# vnstat-setup.sh — шаг 13 инструкции: учёт трафика по интерфейсам
# v1.0, 16.12.2026. Каноническое место: /root/scripts/vnstat-setup.sh
#
# В 25.12.6 два пакета: vnstat (1.18, старый) и vnstat2 (2.13, современный).
# Ставить только vnstat2 — он конфликтует со старым (install.sh vnstat).
# Интерфейсы: eth1 — весь интернет; awg — сколько уходит через туннель;
# br-lan — локальный обмен (DLNA, Samba).
# Просмотр: vnstat | vnstat -d | vnstat -i eth1; в LuCI: Статистика → vnStat.
# ============================================================

die() { echo "ОШИБКА: $*"; exit 1; }
[ -f /etc/init.d/vnstat ] || die "пакет не установлен: sh install.sh vnstat"

uci -q get vnstat.@vnstat[0] >/dev/null || uci add vnstat vnstat

for ifc in eth1 awg br-lan; do
    CUR=$(uci -q get vnstat.@vnstat[0].interface 2>/dev/null)
    case " $CUR " in
        *" $ifc "*) ;;
        *) uci add_list vnstat.@vnstat[0].interface="$ifc" ;;
    esac
done
uci commit vnstat
/etc/init.d/vnstat enable
/etc/init.d/vnstat restart

sleep 2
echo "== vnstat2 запущен, интерфейсы: $(uci -q get vnstat.@vnstat[0].interface | tr ' ' ',')"
echo "   Статистика накопится за первые дни; сразу после установки счётчики пустые."
