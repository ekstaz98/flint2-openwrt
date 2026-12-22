#!/bin/sh
# Adapted from 9bced95. Never schedule firmware or route changes.
set -eu
umask 077
line='0 3 * * 0 /etc/flint/backup.sh # flint-usb'
case "${1:-show}" in
  show) echo "$line"; exit;;
  enable) test -x /etc/flint/backup.sh; /etc/flint/usb-watch check;;
  disable) ;;
  *) echo 'show|enable|disable' >&2; exit 2;;
esac
mkdir -p /etc/crontabs
file=/etc/crontabs/root
tmp=$(mktemp /etc/crontabs/.flint.XXXXXX)
trap 'rm -f "$tmp"' EXIT
if [ -f "$file" ]; then awk -v line="$line" '$0!=line' "$file" > "$tmp"; fi
if [ "$1" = enable ]; then printf '%s\n' "$line" >> "$tmp"; fi
mv "$tmp" "$file"
if [ "$1" = enable ]; then /etc/init.d/cron enable; fi
/etc/init.d/cron restart
