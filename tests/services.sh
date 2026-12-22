#!/bin/sh
set -eu
test -f /.dockerenv
mkdir -p /etc/flint /www-flint /mnt/flint/Storage
cp -r /src/config /tmp/
mkdir /tmp/private
cp /tmp/config/home.example /tmp/private/home
cp /src/services.py /tmp/
cp /src/router/index.html /www-flint/
cp /src/router/usb-watch /etc/flint/
cd /tmp
python3 - <<'PY'
from services import *
dest=Path('/etc/flint')
render(dest)
assert '445, 8080 } accept' not in (dest/'input.nft').read_text()
cfg=json.loads(Path('config/services.json').read_text())
cfg.update(usb_uuid='12345678-1234-1234-1234-123456789abc',tailscale_ip='100.88.1.1',trusted_devices=['100.88.1.2'])
for bad in [dict(trusted_devices=[]),dict(trusted_devices=['10.50.0.1']),dict(usb_uuid='/dev/sda1')]:
    Path('config/services.json').write_text(json.dumps(dict(cfg,**bad)))
    try: render(dest)
    except ValueError: continue
    raise AssertionError(bad)
Path('config/services.json').write_text(json.dumps(cfg))
render(dest)
PY
cd /etc/flint
if ./usb-watch check; then exit 1; fi
ip link add br-lan type dummy
ip addr add 10.50.0.1/24 dev br-lan
ip link set br-lan up
ip link add tailscale0 type dummy
ip addr add 100.88.1.1/32 dev tailscale0
ip link set tailscale0 up
nft add table inet fw4
for spec in input:input forward:ts-forward; do
  chain=${spec%:*}
  nft "add chain inet fw4 $chain { type filter hook $chain priority 0; policy accept; }"
  sed "s/^/add rule inet fw4 $chain /" "${spec#*:}.nft" | nft -f -
done
for f in nginx.conf nginx-tail.conf; do nginx -t -c "$PWD/$f"; nginx -c "$PWD/$f"; done
for ip in 10.50.0.1 100.88.1.1; do curl -fsS http://$ip:8080 | grep -q 'Flint 2'; done
useradd -M -s /usr/sbin/nologin flintnas
chown flintnas /mnt/flint/Storage
chmod 700 /mnt/flint/Storage
pass=$(cat /proc/sys/kernel/random/uuid)
printf '%s\n%s\n' "$pass" "$pass" | smbpasswd -s -a flintnas
testparm -s smb.conf >/dev/null
smbd -s /etc/flint/smb.conf -D
sleep 1
if smbclient //10.50.0.1/Storage -N -U guest -c ls; then exit 1; fi
export PASSWD="$pass"
echo 'Flint' > /tmp/check-file
smbclient //10.50.0.1/Storage -U flintnas --client-protection=encrypt -c 'put /tmp/check-file check'
smbclient //100.88.1.1/Storage -U flintnas --client-protection=encrypt -c 'get check /tmp/readback'
cmp /tmp/check-file /tmp/readback
echo SERVICES-PASS
