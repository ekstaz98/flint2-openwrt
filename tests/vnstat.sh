#!/bin/sh
# Only run this in the disposable, offline test image.
set -eu
test -f /.dockerenv
mkdir -p /tmp/mock /etc/config
export PATH=/tmp/mock:$PATH
ip link add testwan type dummy
ip link set testwan up
cat > /tmp/mock/ubus <<'MOCK'
#!/bin/sh
echo testwan
MOCK
cat > /tmp/mock/jsonfilter <<'MOCK'
#!/bin/sh
cat
MOCK
cat > /tmp/mock/uci <<'MOCK'
#!/bin/sh
case "$1" in
 changes|commit) exit 0;;
 -q) cat /etc/config/vnstat | xargs;;
 add_list) echo "${2#*=}" >> /etc/config/vnstat;;
 *) exit 1;;
esac
MOCK
cat > /etc/init.d/vnstat <<'MOCK'
#!/bin/sh
set -eu
if [ "$1" = restart ]; then
 vnstatd --initdb
 for iface in $(cat /etc/config/vnstat); do
   vnstat --add --force -i "$iface" >/dev/null || vnstat --dbiflist |grep -q "$iface"
 done
fi
MOCK
chmod +x /tmp/mock/* /etc/init.d/vnstat
touch /etc/config/vnstat
vnstatd --initdb
if /src/flint-stats setup; then exit 1; fi
mkdir -p /etc/flint-history
mv /var/lib/vnstat/vnstat.db /etc/flint-history/
/src/flint-stats setup
/src/flint-stats setup
test "$(wc -l < /etc/config/vnstat)" = 8
/src/flint-stats status
/src/flint-stats report | python3 /traffic.py show wan |grep 'testwan .*WAN'
ip addr add 192.0.2.1/24 dev testwan
printf '\nUpdateInterval 5\nPollInterval 2\n' >>/etc/vnstat.conf
vnstatd --nodaemon --noadd >/tmp/vn.log 2>&1 &
pid=$!
sleep 2
python3 - <<'PY'
import socket
s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM)
s.bind(('192.0.2.1',0))
for _ in range(100):
    s.sendto(b'x'*1024,('192.0.2.2',1234))
PY
sleep 7
kill -TERM "$pid"
wait "$pid" || cat /tmp/vn.log
vnstat --json -i testwan | python3 -c 'import json,sys; d=json.load(sys.stdin)["interfaces"][0]["traffic"]["total"];print(d);assert d["tx"]>0'
for m in show day hour month csv; do /src/flint-stats report | python3 /traffic.py "$m" testwan; done
echo VNSTAT-PASS
