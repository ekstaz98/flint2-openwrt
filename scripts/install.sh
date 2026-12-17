#!/bin/sh
# ============================================================
# install.sh — установка наборов пакетов OpenWrt (Flint 2, 25.12.6)
# v1.0, 16.12.2026. Каноническое место: /root/scripts/install.sh
#
# Требует рабочий WAN (кроме набора awg — пакеты ставятся из локальных /tmp/*.apk,
# но зависимости всё равно качаются из фида, так что WAN нужен всегда).
#
# Запуск: sh install.sh          — меню
#         sh install.sh <набор>  — без меню:
#         awg | torrents | dlna | samba | sftp | vnstat | tailscale | adguard | web | all
# ============================================================

die() { echo "ОШИБКА: $*"; exit 1; }

do_set() {
    case "$1" in
      awg)
        for f in /tmp/kmod-amneziawg_*.apk /tmp/amneziawg-tools_*.apk \
                 /tmp/luci-proto-amneziawg_*.apk /tmp/luci-i18n-amneziawg-ru_*.apk; do
            [ -f "$f" ] || die "нет $f — загрузите apk из репозитория на ПК (tools/install.ps1)"
        done
        apk add --allow-untrusted /tmp/kmod-amneziawg_*.apk /tmp/amneziawg-tools_*.apk \
                /tmp/luci-proto-amneziawg_*.apk /tmp/luci-i18n-amneziawg-ru_*.apk \
            && echo "Готово. Перезагрузите роутер: reboot (модуль ядра подхватится при старте)" ;;
      torrents)
        apk update >/dev/null 2>&1 || echo "ВНИМАНИЕ: apk update не прошёл — проверьте WAN (ping 8.8.8.8)"
        apk add block-mount kmod-usb-storage kmod-usb-storage-uas kmod-fs-ext4 e2fsprogs \
                transmission-daemon transmission-web transmission-remote luci-app-transmission
        echo "Если демон не стартует с 'jail: failed to load libpreload-seccomp.so' —"
        echo "доустановите: apk add procd-ujail procd-seccomp" ;;
      dlna)
        apk update >/dev/null 2>&1 || echo "ВНИМАНИЕ: apk update не прошёл — проверьте WAN"
        apk add minidlna luci-app-minidlna ;;
      samba)
        apk update >/dev/null 2>&1 || echo "ВНИМАНИЕ: apk update не прошёл — проверьте WAN"
        apk add samba4-server luci-app-samba4 luci-i18n-samba4-ru ;;
      sftp)
        apk update >/dev/null 2>&1 || echo "ВНИМАНИЕ: apk update не прошёл — проверьте WAN"
        apk add openssh-sftp-server
        echo "SFTP готов: Dropbear сам подхватит /usr/libexec/sftp-server" ;;
      vnstat)
        apk update >/dev/null 2>&1 || echo "ВНИМАНИЕ: apk update не прошёл — проверьте WAN"
        apk add vnstat2 luci-app-vnstat2 luci-i18n-vnstat2-ru ;;
      tailscale)
        apk update >/dev/null 2>&1 || echo "ВНИМАНИЕ: apk update не прошёл — проверьте WAN"
        apk add tailscale
        echo "Далее: sh /root/scripts/tailscale-setup.sh (зоны файрвола + tailscale up)" ;;
      adguard)
        apk update >/dev/null 2>&1 || echo "ВНИМАНИЕ: apk update не прошёл — проверьте WAN"
        apk add adguardhome
        echo "Далее: sh /root/scripts/dns-aguard.sh on (освободить порт 53),"
        echo "затем мастер http://192.168.0.1:3000, затем dns-aguard.sh dhcp-option и direct-route" ;;
      web)
        apk update >/dev/null 2>&1 || echo "ВНИМАНИЕ: apk update не прошёл — проверьте WAN"
        echo "== Память до установки (free -m):"
        free -m | head -n 3
        apk add nginx-full php8 php8-cli php8-fpm php8-mod-mysqli php8-mod-pdo php8-mod-pdo-mysql \
                php8-mod-curl php8-mod-mbstring php8-mod-gd php8-mod-ctype php8-mod-filter \
                php8-mod-dom php8-mod-simplexml php8-mod-session php8-mod-iconv php8-mod-opcache \
                mariadb-server mariadb-server-extra mariadb-client
        echo "Далее: sh /root/scripts/webstack-setup.sh (конфиги nginx/php/mariadb)"
        echo "Если apk отказался (unable to select packages) — проверьте имена: apk search -v <имя>" ;;
      all)
        for s in torrents dlna samba sftp vnstat tailscale adguard web; do
            echo; echo "=== Набор: $s ==="
            do_set "$s" || echo "(набор $s не установился — смотрите вывод выше)"
        done ;;
      *) return 1 ;;
    esac
}

if [ -n "$1" ]; then
    do_set "$1" || die "неизвестный набор: $1 (доступны: awg torrents dlna samba sftp vnstat tailscale adguard web all)"
    exit 0
fi

while :; do
cat <<'MENU'

=== Установка пакетов (OpenWrt 25.12.6, Flint 2) ===
 1) awg        — AmneziaWG (из локальных /tmp/*.apk)
 2) torrents   — Transmission + USB-драйверы
 3) dlna       — miniDLNA
 4) samba      — Samba4 + LuCI
 5) sftp       — openssh-sftp-server
 6) vnstat     — учёт трафика (vnstat2)
 7) tailscale  — Tailscale
 8) adguard    — AdGuard Home
 9) web        — nginx + PHP8 + MariaDB (веб-стек)
 a) all        — всё, кроме awg, по одному
 q) выход
MENU
printf "Выбор: "
read c
case "$c" in
  1) do_set awg ;;
  2) do_set torrents ;;
  3) do_set dlna ;;
  4) do_set samba ;;
  5) do_set sftp ;;
  6) do_set vnstat ;;
  7) do_set tailscale ;;
  8) do_set adguard ;;
  9) do_set web ;;
  a|A) do_set all ;;
  q|Q|"") break ;;
  *) echo "Нет такого пункта: $c" ;;
esac
done
