#!/bin/sh
# Adapted from 9bced95. Local checks only. No configs or remote lookups.
set -eu
uptime
df -h /overlay
for svc in network firewall dnsmasq adguardhome flint flint-services tailscale vnstat cron; do
    [ -x "/etc/init.d/$svc" ] || continue
    printf '%s ' "$svc"
    /etc/init.d/"$svc" status || :
done
for dev in br-lan br-vpn fl-awg fl-sing fl-xray fl-proxy tailscale0; do
    [ -r "/sys/class/net/$dev/operstate" ] || continue
    printf '%s %s\n' "$dev" "$(cat "/sys/class/net/$dev/operstate")"
done
if [ -x /etc/flint/usb-watch ] && /etc/flint/usb-watch check; then
    df -h /mnt/flint
else
    echo 'USB unavailable or disabled'
fi
if [ -x /etc/flint/flint-route ]; then /etc/flint/flint-route status || :; fi
