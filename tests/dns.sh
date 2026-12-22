#!/bin/sh
set -eu
test -f /.dockerenv
cd /tmp
trap 'cat /tmp/agh.log /tmp/dns.log 2>/dev/null | tail -25' EXIT
sed "s/@HASH@/disabled/" /config/adguard.yaml.in > prod.yaml
AdGuardHome --check-config -w /tmp -c /tmp/prod.yaml
# Offline upstream. Keep all routing, filtering and loopback settings intact.
sed -e 's|https://9.9.9.9/dns-query|127.0.0.1:5533|' -e '/1.1.1.1\/dns-query/d' -e '/^filters:/,/^user_rules:/{ /^user_rules:/!d; }' /config/adguard.yaml.in > lab.yaml
dnsmasq -k -C /dev/null -p 5533 --no-resolv --no-hosts --bind-interfaces -i lo \
 --address=/direct.test/192.0.2.1 --address=/vpn.test/192.0.2.2 \
 --address=/vpn.test/2001:db8::2 --address=/proxy.test/192.0.2.3 \
 --address=/flint-block.test/192.0.2.4 --address=/uncached.test/192.0.2.5 &
nft -f /src/base.nft
PYTHONPATH=/ python3 - <<'PY'
from build_routes import compile_lists,Path,names
for name in names:
    Path(name+'.txt').write_text(name+'.test\n')
compile_lists(Path('.'),Path('.'))
PY
nft -f lists.nft
AdGuardHome --no-check-update -w /tmp -c /tmp/lab.yaml >agh.log 2>&1 &
pid=$!
printf 'no-resolv\nserver=127.0.0.1#5353\n' >> flint.conf
dnsmasq -k --log-facility=- -C /tmp/flint.conf -p 1053 --bind-interfaces -i lo --no-hosts >dns.log 2>&1 &
sleep 1
query(){ dig +time=2 +tries=1 +short @127.0.0.1 -p 1053 "$@"; }
for x in direct:1 vpn:2 proxy:3; do
 n=${x%:*}; ip="192.0.2.${x#*:}"
 test "$(query "$n.test")" = "$ip"
 nft list set inet flint "${n}_dns4" | grep -F "$ip"
done
test "$(query vpn.test AAAA)" = "2001:db8::2"
nft list set inet flint vpn_dns6 | grep -F '2001:db8::2'
test "$(query flint-block.test)" = "0.0.0.0"
kill "$pid"
wait "$pid" || true
if query uncached.test | grep -F '192.0.2.5'; then exit 1; fi
trap - EXIT
echo DNS-PASS
