#!/bin/sh
# ============================================================
# setup-wifi.sh — шаг 3 инструкции: Wi-Fi Flint 2 (Wi-Fi 6, оба диапазона)
# v1.0, 16.12.2026. Каноническое место: /root/scripts/setup-wifi.sh
#
# ВАЖНО: после прошивки радиос (radio0/radio1) включены, но секции SSID
# (default_radio0/1) идут с disabled='1' — в эфире сети НЕ появится, пока обе
# галочки не сняты. Скрипт включает и то, и другое.
#
# Запуск: sh setup-wifi.sh  — интерактивно спросит SSID и пароли
# (параметры можно передать: sh setup-wifi.sh "SSID2G" "ПАРОЛЬ" "SSID5G" "ПАРОЛЬ")
# ============================================================

die() { echo "ОШИБКА: $*"; exit 1; }

if [ -n "$4" ]; then
    S24="$1"; P24="$2"; S5="$3"; P5="$4"
else
    printf "SSID 2,4 ГГц [Netgear-2G]: "; read S24
    printf "Пароль 2,4 ГГц (мин. 8 симв.): "; read P24
    printf "SSID 5 ГГц    [Netgear-5G]: "; read S5
    printf "Пароль 5 ГГц: "; read P5
fi
S24="${S24:-Netgear-2G}"; S5="${S5:-Netgear-5G}"
for p in "$P24" "$P5"; do
    [ -n "$p" ] || die "пароль пустой"
    [ ${#p} -ge 8 ] || die "пароль короче 8 символов: '$p'"
done

# 2,4 ГГц: HE20 — осознанный выбор (HE40 в многоквартирном доме чаще вредит)
uci set wireless.radio0.disabled=0
uci set wireless.radio0.channel=6
uci set wireless.radio0.htmode=HE20
uci set wireless.default_radio0.disabled=0
uci set wireless.default_radio0.ssid="$S24"
uci set wireless.default_radio0.encryption=psk2
uci set wireless.default_radio0.key="$P24"
uci set wireless.default_radio0.network=lan

# 5 ГГц: не-DFS канал 36 — без минутной паузы радар-ожидания при загрузке
uci set wireless.radio1.disabled=0
uci set wireless.radio1.channel=36
uci set wireless.radio1.htmode=HE80
uci set wireless.default_radio1.disabled=0
uci set wireless.default_radio1.ssid="$S5"
uci set wireless.default_radio1.encryption=psk2
uci set wireless.default_radio1.key="$P5"
uci set wireless.default_radio1.network=lan

uci commit wireless
wifi reload
sleep 8

echo "== wifi status (ожидание: up true у обоих радио и непустой ifname):"
wifi status | grep -E '"up"|ifname'
echo "   Ожидаемые имена: phy0-ap0 (2,4) и phy1-ap0 (5) — в OpenWrt 25.x формат не wlan0/wlan1."
echo
echo "Примечание: psk2 — совместимый WPA2. Для современной техники можно sae-mixed"
echo "(WPA2/WPA3 одновременно): поменяйте encryption в LuCI → Network → Wireless."
