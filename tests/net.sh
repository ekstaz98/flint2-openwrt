#!/bin/sh
# Disposable offline container only.
set -eu
test -f /.dockerenv
test ! -e /etc/flint
mkdir -p /etc/flint/private /tmp/bin
cp /src/* /etc/flint/
cd /etc/flint
export PATH="/tmp/bin:$PATH"
cat > /tmp/bin/curl <<'MOCK'
#!/bin/sh
echo "${FAKE_IP:-192.0.2.10}"
MOCK
chmod +x /tmp/bin/curl
for n in amnezia sing-box proxy xray; do echo 192.0.2.10 > "private/$n.ip"; done
cat > lists.nft <<'NFT'
flush set inet flint vpn4
add element inet flint vpn4 { 203.0.113.2 }
flush set inet flint vpn6
add element inet flint vpn6 { 2001:db8:1::2 }
flush set inet flint proxy4
add element inet flint proxy4 { 203.0.113.3 }
NFT
nft add table inet fw4
nft 'add chain inet fw4 forward { type filter hook forward priority 0; policy accept; }'
sed 's/^iifname/add rule inet fw4 forward iifname/' forward.nft | nft -f -
./flint-route init
./flint-route init
nft add element inet flint direct_dns4 '{ 203.0.113.1, 203.0.113.2, 203.0.113.3 }'
for d in fl-awg fl-sing fl-proxy fl-xray wan0; do
  ip link add "$d" type dummy
  ip link set "$d" up
done
ip addr add 10.42.0.1/24 dev fl-awg
ip link add client type veth peer name br-lan
ip link set client up
ip link set br-lan up
ip addr add 10.50.0.100/24 dev client
ip -6 addr add 2001:db8::100/64 dev client nodad
mac=$(cat /sys/class/net/br-lan/address)
ip neigh replace 10.50.0.1 lladdr "$mac" nud permanent dev client
ip -6 neigh replace 2001:db8::1 lladdr "$mac" nud permanent dev client
ip route add 203.0.113.0/24 via 10.50.0.1 dev client
ip -6 route add 2001:db8:1::/64 via 2001:db8::1 dev client
for f in -4 -6; do
  ip "$f" rule add pref 5100 iif br-lan lookup 5100
  ip "$f" route add default dev wan0 table 5100
done
nft 'add chain inet flint counts { type filter hook forward priority 10; policy accept; }'
for d in fl-awg fl-sing fl-proxy fl-xray wan0; do
  nft add rule inet flint counts oifname "$d" counter
done
send(){
  python3 - "$1" <<'PY'
import socket,sys
a=sys.argv[1]
s=socket.socket(socket.AF_INET6 if ':' in a else socket.AF_INET,socket.SOCK_DGRAM)
s.sendto(b'lab',(a,443))
PY
}
check(){
  result=$(nft list chain inet flint counts | awk '/oifname/{print $5}' | xargs)
  echo "$result expected $*"
  test "$result" = "$*"
}
send 203.0.113.1
send 203.0.113.2
send 203.0.113.3
send 2001:db8:1::2
check 0 0 0 0 1
./flint-route switch amnezia
./flint-route switch amnezia
send 203.0.113.2
./flint-route proxy on
send 203.0.113.3
check 1 0 1 0 1
./flint-route switch sing-box
send 203.0.113.2
send 2001:db8:1::2
check 1 2 1 0 1
if FAKE_IP=192.0.2.99 ./flint-route switch xray; then exit 1; fi
send 203.0.113.2
check 1 3 1 0 1
./flint-route switch xray
send 203.0.113.2
ip link delete fl-xray
send 203.0.113.2
ip -4 rule del pref 4103
send 203.0.113.2
./flint-route switch off
send 203.0.113.2
send 203.0.113.3
check 1 3 2 1 1
./flint-route proxy off
send 203.0.113.3
send 203.0.113.1
check 1 3 2 1 2
nft add element inet flint vpn_dns4 '{ 203.0.113.4 }'
./flint-route init
send 203.0.113.4
check 1 3 2 1 2
# Force a main-table lookup to test forward guard independently of an RPDB blackhole.
ip link set br-lan name br-vpn 2>/dev/null || {
  ip link set br-lan down
  ip link set br-lan name br-vpn
  ip link set br-vpn up
}
ip -4 rule add pref 5099 iif br-vpn lookup 5100
send 203.0.113.1
check 1 3 2 1 2
./flint-route switch sing-box
send 203.0.113.1
check 1 4 2 1 2
nft delete table inet flint
nft add rule inet fw4 forward counter
send 203.0.113.1
nft list chain inet fw4 forward | grep -q 'counter packets 0'
echo PASS
