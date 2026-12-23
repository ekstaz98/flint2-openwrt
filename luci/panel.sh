#!/bin/sh
# No user-supplied shell fragments. Called by the ACL-protected RPC module.
set -eu
umask 077
cd /etc/flint
job=/tmp/flint-panel
apply_lists(){
    test -s "$job/nft"
    dnsmasq --test --conf-file="$job/dns"
    nft -c -f "$job/nft"
    cp -p flint.conf "$job/old-dns"
    cp -p lists.nft "$job/old-nft"
    dns=0
    cmp -s flint.conf "$job/dns" || dns=1
    rollback(){
        trap - EXIT INT TERM HUP
        set +e
        cp -p "$job/old-nft" lists.nft
        nft -f lists.nft
        if [ "$dns" = 1 ]; then
            cp -p "$job/old-dns" flint.conf
            /etc/init.d/dnsmasq restart
        fi
        rm -f "$job/old-dns" "$job/old-nft" .panel-dns .panel-nft
        exit 1
    }
    trap rollback EXIT
    trap 'exit 1' INT TERM HUP
    cp "$job/nft" .panel-nft
    mv .panel-nft lists.nft
    nft -f lists.nft
    if [ "$dns" = 1 ]; then
        cp "$job/dns" .panel-dns
        chmod 600 .panel-dns
        mv .panel-dns flint.conf
        /etc/init.d/dnsmasq restart
        sleep 1
        /etc/init.d/dnsmasq running
        nslookup openwrt.org 127.0.0.1 | grep -q '^Name:'
    fi
    trap - EXIT INT TERM HUP
    rm -f "$job/old-dns" "$job/old-nft"
}
case "$1" in
    apply) apply_lists; exit;;
    vpn) svc=/etc/init.d/flint; mark=0xf101;;
    proxy) svc=/etc/init.d/flint-vina; mark=0xf104;;
    *) exit 2;;
esac
test -x "$svc"
case "$2" in
    start) "$svc" start;;
    stop|restart)
        "$svc" stop
        nft -f - <<RULE
flush chain inet flint $1
add rule inet flint $1 counter drop
RULE
        if [ "$2" = restart ]; then "$svc" start; fi;;
    lock|unlock)
        f=/usr/share/nftables.d/chain-pre/forward/08-flint-lock-$1.nft
        tag=flint-lock-$1
        if [ "$2" = lock ]; then
            if [ -e "$f" ]; then nft list chain inet fw4 forward | grep -Fq "$tag"; exit; fi
            printf 'iifname { "br-lan", "br-vpn" } meta mark %s counter drop comment "%s"\n' "$mark" "$tag" > "$f.tmp"
            mv "$f.tmp" "$f"
        else
            [ -e "$f" ] || exit 0
            mv "$f" "$f.tmp"
        fi
        if ! fw4 check || ! /etc/init.d/firewall reload; then
            if [ "$2" = lock ]; then rm -f "$f"; else mv "$f.tmp" "$f"; fi
            /etc/init.d/firewall reload
            exit 1
        fi
        rm -f "$f.tmp"
        if [ "$2" = lock ]; then nft list chain inet fw4 forward | grep -Fq "$tag"
        else ! nft list chain inet fw4 forward | grep -Fq "$tag"; fi;;
    *) exit 2;;
esac
