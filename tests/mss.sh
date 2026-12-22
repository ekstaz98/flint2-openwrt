#!/bin/sh
# Disposable offline container only. Real TCP handshakes through router/base.nft:
#   docker run --rm --network none --cap-add NET_ADMIN --cap-add SYS_ADMIN \
#     --sysctl net.ipv4.ip_forward=1 --sysctl net.ipv6.conf.all.forwarding=1 \
#     -v "$PWD/router:/src:ro" -v "$PWD/tests:/tests:ro" flint-offline-lab sh /tests/mss.sh
set -eu
test -f /.dockerenv
grep -q 'fl-awg mtu 1380 ' /src/awg-run
nft -f /src/base.nft
nft add element inet flint vpn4 '{ 10.60.0.0/24 }'
nft add element inet flint vpn6 '{ 2001:db8:60::/64 }'
ip netns add client
ip netns add server
ip link add br-lan type veth peer name eth0 netns client
ip link add fl-awg mtu 1380 type veth peer name eth0 netns server
# Main routes keep MTU 1500, only the marked table uses the tunnel.
ip link add wan0 type dummy
for d in br-lan fl-awg wan0; do ip link set "$d" up; done
ip addr add 10.50.0.1/24 dev br-lan
ip -6 addr add 2001:db8:50::1/64 dev br-lan nodad
ip addr add 10.42.0.2/32 dev fl-awg
for f in -4 -6; do
  ip "$f" route add default dev wan0
  ip "$f" route add default dev fl-awg table 4101
  ip "$f" rule add pref 4101 fwmark 0xf101 table 4101
done
ip -n client addr add 10.50.0.2/24 dev eth0
ip -n client -6 addr add 2001:db8:50::2/64 dev eth0 nodad
ip -n client link set eth0 up
ip -n client route add default via 10.50.0.1
ip -n client -6 route add default via 2001:db8:50::1
ip -n server addr add 10.60.0.2/24 dev eth0
ip -n server -6 addr add 2001:db8:60::2/64 dev eth0 nodad
ip -n server link set eth0 mtu 1500 up
ip -n server route add default dev eth0
# The router needs an address on the tunnel for IPv6 neighbour discovery.
ip -6 addr add 2001:db8:42::2/64 dev fl-awg nodad
ip -n server -6 route add default via 2001:db8:42::2 dev eth0 onlink
cat > /tmp/mss.py <<'PY'
# TCP_MAXSEG is the peer's MSS minus 12 bytes of TCP timestamps, capped by the own limit.
import socket,sys
role,limit=sys.argv[1],int(sys.argv[2])
def sock(v6):
    s=socket.socket(socket.AF_INET6 if v6 else socket.AF_INET)
    if limit: s.setsockopt(socket.IPPROTO_TCP,socket.TCP_MAXSEG,limit)
    return s
mss=lambda s:s.getsockopt(socket.IPPROTO_TCP,socket.TCP_MAXSEG)+12
if role=='server':
    s=sock(True)
    s.setsockopt(socket.IPPROTO_IPV6,socket.IPV6_V6ONLY,0)
    s.bind(('::',int(sys.argv[3])))
    s.listen(5)
    while True:
        c,_=s.accept()
        c.sendall(str(mss(c)).encode())
        c.close()
s=sock(':' in sys.argv[3])
s.settimeout(3)
s.connect((sys.argv[3],int(sys.argv[4])))
print(s.recv(99).decode(),mss(s))
PY
ip netns exec server python3 /tmp/mss.py server 0 99 &
ip netns exec server python3 /tmp/mss.py server 900 98 &
sleep 1
tcp(){ ip netns exec client python3 /tmp/mss.py client "$@" 2>/dev/null; }
# check NAME EXPECTED LIMIT ADDRESS PORT; result is "MSS seen by server, by client".
check(){
  name=$1; want=$2; shift 2
  got=$(tcp "$@") || got=blocked
  echo "$name: $got expected $want"
  test "$got" = "$want"
}
vpn(){ printf 'flush chain inet flint vpn\nadd rule inet flint vpn counter %s\n' "$1" | nft -f -; }
v4=10.60.0.2
v6=2001:db8:60::2
check 'closed at boot v4' blocked 0 $v4 99
check 'closed at boot v6' blocked 0 $v6 99
vpn 'meta mark set 0xf101'
check 'clamp v4' '1340 1340' 0 $v4 99
check 'clamp v6' '1320 1320' 0 $v6 99
check 'small client MSS v4' '1000 1000' 1000 $v4 99
check 'small client MSS v6' '1000 1000' 1000 $v6 99
check 'small server MSS v4' '900 900' 0 $v4 98
check 'small server MSS v6' '900 900' 0 $v6 98
vpn drop
check 'closed again v4' blocked 0 $v4 99
check 'closed again v6' blocked 0 $v6 99
# Control: without the chain the same path is not clamped.
vpn 'meta mark set 0xf101'
nft flush chain inet flint mss
check 'no clamp v4' '1460 1460' 0 $v4 99
check 'no clamp v6' '1440 1440' 0 $v6 99
echo MSS-PASS
