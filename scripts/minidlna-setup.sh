#!/bin/sh
# ============================================================
# minidlna-setup.sh — шаг 8 инструкции: DLNA-сервер (ReadyMedia)
# v1.0, 16.12.2026. Каноническое место: /root/scripts/minidlna-setup.sh
#
# Использование: sh minidlna-setup.sh [путь-к-видео]
# По умолчанию раздаются /mnt/sda1/torrents/downloads (файлы от Transmission)
# и /mnt/sda1/media (вручную скопированный материал — каталог создаётся).
# Требует: sh install.sh dlna и смонтированный USB (transmission-setup.sh mount).
#
# Грабли, на которые наступали:
#  - enabled='1' обязателен — иначе init-скрипт молча не стартует демона;
#  - db_dir на USB (/mnt/sda1/minidlna) — база переживает перезагрузку;
#  - uci del_list media_dir='/mnt' обязателен — иначе сканируется весь носитель
#    (включая недокачанные торренты);
#  - порт 8200 и interface br-lan — дефолт правильный, не очищать interface.
# ============================================================

die() { echo "ОШИБКА: $*"; exit 1; }

MEDIA2="${1:-/mnt/sda1/media}"

[ -d /mnt/sda1 ] || die "USB не смонтирован — сначала: transmission-setup.sh mount"
[ -f /etc/init.d/minidlna ] || die "пакет не установлен: sh install.sh dlna"

mkdir -p "$MEDIA2"
uci -q get minidlna.config >/dev/null || die "секция minidlna.config не найдена — переустановите пакет (sh install.sh dlna)"
uci set minidlna.config.enabled=1
uci set minidlna.config.friendly_name='Flint2 DLNA'
uci set minidlna.config.db_dir=/mnt/sda1/minidlna
uci set minidlna.config.inotify=1
uci -q del_list minidlna.config.media_dir='/mnt'
# идемпотентно: не дублировать каталоги при повторном запуске
add_media_dir() {
    case " $(uci -q get minidlna.config.media_dir) " in
        *" $1 "*) ;;
        *) uci add_list minidlna.config.media_dir="$1" ;;
    esac
}
add_media_dir /mnt/sda1/torrents/downloads
add_media_dir "$MEDIA2"
uci commit minidlna
# db_dir создан скриптом — права вручную
mkdir -p /mnt/sda1/minidlna
chown -R minidlna:minidlna /mnt/sda1/minidlna
/etc/init.d/minidlna enable
/etc/init.d/minidlna restart

sleep 3
echo "== miniDLNA настроен: раздаём $MEDIA2 и /mnt/sda1/torrents/downloads."
echo "   Первый скан занимает минуты (сотни файлов); с inotify='1' новое подхватывается без рестарта."
echo "   Проверка: на ТВ/смартфоне появится «Flint2 DLNA»; тут:"
netstat -lnp 2>/dev/null | grep 8200 || echo "  порт 8200 НЕ слушается — logread | grep minidlna"
echo "   Грабли пустого списка на ТВ: перезапустить minidlna и ПЕРЕЗАЙТИ на ТВ (проверено 15.12)."
