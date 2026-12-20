#!/bin/sh
# ============================================================
# transmission-setup.sh — шаг 7 инструкции: торренты на роутере
# v1.0, 16.12.2026. Каноническое место: /root/scripts/transmission-setup.sh
#
# mount    — USB-носитель: монтирование + автозагрузка (fstab) + дерево каталогов
# config   — конфигурация демона (/etc/config/transmission) + права + автозапуск
# firewall — открытие 51413 TCP/UDP на wan (для отдачи, seeding; шаг 7.5)
# all      — mount + config (firewall — отдельным вызовом)
#
# Скачивать можно только на USB — во внутреннюю память (128 МБ) писать нельзя.
# Демон работает от пользователя transmission: ru-direct.sh v9 сам находит его
# uid и уводит весь его трафик напрямую, мимо VPN (fwmark 0x2000 -> таблица 260).
# ВАЖНО: галочка Enabled в Global settings = опция uci enabled='1' — без неё
# демон молча не стартует («Transmission not enabled»).
# ============================================================

die() { echo "ОШИБКА: $*"; exit 1; }

CONF_DIR=/mnt/sda1/torrents/transmission
DL_DIR=/mnt/sda1/torrents/downloads
INCOM_DIR=/mnt/sda1/torrents/incomplete

cmd_mount() {
    if mountpoint -q /mnt/sda1 2>/dev/null || grep -qs ' /mnt/sda1 ' /proc/mounts; then
        echo "== /mnt/sda1 уже смонтирован: $(df -h /mnt/sda1 | tail -n1)"
    else
        [ -e /dev/sda1 ] || die "/dev/sda1 нет — модули USB не встали (sh install.sh torrents) и вставьте носитель"
        printf "Раздел /dev/sda1 будет ОТФОРМАТИРОВАН (mkfs.ext4) — всё на нём сотрётся. Продолжить? (yes/no): "
        read ans
        [ "$ans" = "yes" ] || die "отменено пользователем"
        mkfs.ext4 /dev/sda1 || die "mkfs.ext4 не прошёл"
        mkdir -p /mnt/sda1
        mount /dev/sda1 /mnt/sda1 || die "mount не прошёл"
    fi
    mkdir -p $CONF_DIR/resume $CONF_DIR/torrents $CONF_DIR/blocklists "$DL_DIR" "$INCOM_DIR"
    echo "== Каталоги созданы (resume/torrents/blocklists обязательны: без них демон"
    echo "   выдаёт 'Unable to save resume file')."
    # автозагрузка через fstab (idempotent)
    if ! uci -q show fstab 2>/dev/null | grep -q '/mnt/sda1'; then
        block detect 2>/dev/null | uci import fstab
        uci set fstab.@mount[-1].enabled=1
        uci set fstab.@mount[-1].target=/mnt/sda1
        uci commit fstab
        echo "== Автозагрузка прописана в fstab."
    else
        echo "== fstab уже содержит /mnt/sda1 — пропускаю."
    fi
    df -h /mnt/sda1 | tail -n1
}

cmd_config() {
    [ -d /mnt/sda1 ] || die "/mnt/sda1 нет — сначала: sh $0 mount"
    uci -q get transmission.@transmission[0] >/dev/null || uci add transmission transmission
    uci set transmission.@transmission[0].enabled=1
    uci set transmission.@transmission[0].config_dir=$CONF_DIR
    uci set transmission.@transmission[0].user=transmission
    uci set transmission.@transmission[0].group=transmission
    uci set transmission.@transmission[0].download_dir=$DL_DIR
    uci set transmission.@transmission[0].incomplete_dir=$INCOM_DIR
    uci set transmission.@transmission[0].incomplete_dir_enabled=true
    uci set transmission.@transmission[0].rpc_enabled=true
    uci set transmission.@transmission[0].rpc_port=9091
    uci set transmission.@transmission[0].rpc_whitelist_enabled=false
    uci set transmission.@transmission[0].rpc_whitelist='127.0.0.1,192.168.0.*'
    uci set transmission.@transmission[0].rpc_host_whitelist='127.0.0.1,192.168.0.*'
    uci set transmission.@transmission[0].peer_port=51413
    uci commit transmission
    # папки созданы скриптом (не init-скриптом) — права назначаем сами
    chown -R transmission:transmission /mnt/sda1/torrents
    /etc/init.d/transmission enable
    /etc/init.d/transmission restart
    sleep 3
    echo "== Демон запущен. Веб-морда: http://192.168.0.1:9091"
    echo "   Проверка прямого пути: после apply ru-direct.sh v9 счётчик растёт в"
    echo "   'nft list chain inet torrentdirect out' во время качания."
}

cmd_firewall() {
    if uci -q show firewall | grep -q "name='transmission-peer'"; then
        echo "Правило transmission-peer уже есть — пропускаю."
    else
        uci add firewall rule
        uci set firewall.@rule[-1].name=transmission-peer
        uci set firewall.@rule[-1].src=wan
        uci set firewall.@rule[-1].proto='tcp udp'
        uci set firewall.@rule[-1].dest_port=51413
        uci set firewall.@rule[-1].target=ACCEPT
        uci commit firewall
        /etc/init.d/firewall restart
        echo "== Порт 51413 открыт на wan."
    fi
    echo "   Напоминание (шаг 7.5): проброс работает только при публичном IP у ZTE."
    echo "   На ZTE: привязка DHCP 192.168.1.7 за MAC WAN-порта Flint 2 +"
    echo "   переадресация порта 51413 (TCP/UDP) -> 192.168.1.7. RPC 9091 наружу НЕ пробрасывать."
}

case "$1" in
    mount)    cmd_mount ;;
    config)   cmd_config ;;
    firewall) cmd_firewall ;;
    all)      cmd_mount && cmd_config ;;
    *) echo "Использование: $0 mount | config | firewall | all" ;;
esac
