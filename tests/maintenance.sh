#!/bin/sh
set -eu
test -f /.dockerenv
mkdir -p /etc/flint /etc/crontabs /mnt/flint /tmp/mock /etc/config /etc/init.d
export PATH=/tmp/mock:$PATH
cp /src/*.sh /etc/flint/
cd /etc/flint
printf '#!/bin/sh\ntest -e /tmp/ready\n' > usb-watch
printf '#!/bin/sh\nexit 0\n' > /etc/init.d/cron
printf '#!/bin/sh\ntar -czf - -C / etc/config\n' >/tmp/mock/sysupgrade
chmod +x usb-watch /etc/init.d/cron /tmp/mock/sysupgrade
if ./backup.sh; then exit 1; fi
test ! -d /mnt/flint/.flint-backups
touch /tmp/ready /etc/config/network /etc/config/dhcp /etc/config/wireless
echo '5 1 * * * /bin/true' >/etc/crontabs/root
./cron-setup.sh enable
./cron-setup.sh enable
test "$(wc -l </etc/crontabs/root)" -eq 2
./cron-setup.sh disable
test "$(cat /etc/crontabs/root)" = '5 1 * * * /bin/true'
for n in 1 2 3 4 5; do
    printf '#!/bin/sh\necho flint-2025010%s-010101\n' "$n" >/tmp/mock/date
    chmod +x /tmp/mock/date
    ./backup.sh
done
test "$(ls -1 /mnt/flint/.flint-backups | wc -l)" -eq 4
test ! -e /mnt/flint/.flint-backups/flint-20250101-010101
mv /etc/config/dhcp /tmp/missing
echo 'echo flint-20250106-010101' > /tmp/mock/date
if ./backup.sh; then exit 1; fi
test "$(ls -1 /mnt/flint/.flint-backups | wc -l)" -eq 4
echo MAINTENANCE-PASS
