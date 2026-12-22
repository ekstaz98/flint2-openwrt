#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp -R config router scripts rules flintctl services.py sites.py build_routes.py "$tmp/"
cd "$tmp"
./flintctl init
./flintctl sites add DIRECT direct.test
./flintctl sites add VPN test.example 192.0.2.0/24
./flintctl sites move proxy test.example
cp private/sites.json before
if ./flintctl sites add vpn another.test sub.test.example 2>/dev/null; then exit 1; fi
if ./flintctl sites add direct 192.0.2.5 2>/dev/null; then exit 1; fi
cmp before private/sites.json
./flintctl sites remove proxy test.example
./flintctl sites check
./flintctl sites list | grep -q direct.test
./flintctl sites add proxy proxy.test
printf '%s\n' '$2b$12$.....................................................' > private/adguard.hash
d=$(./flintctl dns build | tail -1)
grep -q '^server=127.0.0.1#5353$' "$d/upstream.conf"
grep -q 'direct_dns4' "$d/flint.conf"
grep -q 'proxy_dns6' "$d/flint.conf"
grep -q 'vpn4 { 192.0.2.0/24 }' "$d/lists.nft"
grep -q 'https://9.9.9.9/dns-query' "$d/AdGuardHome.yaml"
if grep -q '@HASH@' "$d/AdGuardHome.yaml"; then exit 1; fi
echo SITES-PASS
