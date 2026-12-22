#!/bin/sh
# Adapted from 9bced95. Run interactively on clean OpenWrt over Ethernet.
set -eu
export LC_ALL=C
[ -t 0 ] && [ ! -e /etc/glversion ] || exit 1
[ "$(cat /tmp/sysinfo/board_name)" = glinet,gl-mt6000 ] || exit 1
[ -z "$(uci changes wireless)" ] || exit 1
for id in radio0 radio1; do
    band=$(uci get "wireless.$id.band")
    [ "$(uci get "wireless.default_$id.device")" = "$id" ] || exit 1
    [ "$(uci get "wireless.default_$id.mode")" = ap ] || exit 1
    case "$band" in 2g) low=$id;; 5g) high=$id;; *) exit 1;; esac
done
[ -n "${low:-}" ] && [ -n "${high:-}" ] || exit 1
tty=$(stty -g)
dirty=0
cleanup(){
    stty "$tty"
    if [ "$dirty" = 1 ]; then uci revert wireless; fi
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP
ask(){
    printf 'SSID %s: ' "$1"
    IFS= read -r ssid
    [ "${#ssid}" -ge 1 ] && [ "${#ssid}" -le 32 ] || exit 1
    printf 'WPA2 passphrase (8-63 bytes): '
    stty -echo
    IFS= read -r pass
    printf '\nRepeat: '
    IFS= read -r again
    stty "$tty"
    printf '\n'
    [ "$pass" = "$again" ] && [ "${#pass}" -ge 8 ] && [ "${#pass}" -le 63 ] || exit 1
    case "$ssid$pass" in *"'"*|*'\'*) echo 'Quote or backslash unsupported' >&2; exit 1;; esac
}
ask 2.4GHz
a=$ssid; b=$pass
ask 5GHz
printf 'Apply both SSIDs to LAN and restart Wi-Fi? Type APPLY: '
read -r ok
[ "$ok" = APPLY ] || exit 1
configure(){
    dirty=1
    uci batch <<END
set wireless.$1.disabled='0'
set wireless.default_$1.disabled='0'
set wireless.default_$1.network='lan'
set wireless.default_$1.ssid='$2'
set wireless.default_$1.encryption='psk2'
set wireless.default_$1.key='$3'
END
}
configure "$low" "$a" "$b"
configure "$high" "$ssid" "$pass"
uci commit wireless
dirty=0
wifi reload
