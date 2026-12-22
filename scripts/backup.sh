#!/bin/sh
# Adapted from 9bced95. Local USB only, separate from the SMB share.
set -eu
umask 077
cd /mnt/flint
/etc/flint/usb-watch check
[ ! -L .flint-backups ] || exit 1
mkdir -p .flint-backups
chmod 700 .flint-backups
[ "$(stat -c %d .)" = "$(stat -c %d .flint-backups)" ] || exit 1
cd .flint-backups
mkdir .lock || exit 1
tmp=$(mktemp -d ./.pending.XXXXXX) || { rmdir .lock; exit 1; }
cleanup(){
    if [ -d "$tmp" ]; then
        rm -f "$tmp/config.tar.gz" "$tmp/SHA256SUMS"
        rmdir "$tmp"
    fi
    rmdir .lock
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP
stamp=$(date +flint-%Y%m%d-%H%M%S)
[ ! -e "$stamp" ] || exit 1
(
    cd "$tmp"
    sysupgrade -b - > config.tar.gz
    gzip -t config.tar.gz
    tar -tzf config.tar.gz | awk '{sub(/^\.\//,"");a[$0]=1} END{exit !(a["etc/config/network"] && a["etc/config/dhcp"] && a["etc/config/wireless"])}'
    sha256sum config.tar.gz > SHA256SUMS
    sha256sum -c SHA256SUMS
)
/etc/flint/usb-watch check
mv "$tmp" "$stamp"
# Only rotate our own complete timestamped pairs, newest four retained.
n=0
for d in $(printf '%s\n' flint-????????-?????? | grep -E '^flint-[0-9]{8}-[0-9]{6}$' | sort -r); do
    [ ! -L "$d" ] && [ -f "$d/SHA256SUMS" ] && [ -f "$d/config.tar.gz" ] || continue
    n=$((n+1))
    if [ "$n" -gt 4 ]; then
        rm -f "$d/config.tar.gz" "$d/SHA256SUMS"
        rmdir "$d" || :
    fi
done
echo "$stamp"
