#!/bin/bash
# Test the production helper against disposable files and mocked services.
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp"/{root,job,bin,fw}
sed -e "s|/etc/flint|$tmp/root|g;s|/tmp/flint-panel|$tmp/job|g;s|/etc/init.d/|$tmp/bin/|g;s|/usr/share/nftables.d/chain-pre/forward|$tmp/fw|g" luci/panel.sh > "$tmp/panel"
cd "$tmp"
export PATH="$tmp/bin:$PATH"
cat > bin/mock <<'MOCK'
#!/bin/sh
case "${0##*/}" in
  nslookup) test ! -f broken && echo 'Name: test';;
  nft) case "$1" in list) cat ../fw/*.nft 2>/dev/null || :;; -f) if [ "$2" = - ]; then cat > rule; fi;; esac;;
  flint|flint-vina) echo "$1" >> operations;;
  fw4) test ! -f badfw;;
esac
MOCK
chmod +x bin/mock
for n in flint flint-vina dnsmasq nslookup nft fw4 firewall; do ln -s mock "bin/$n"; done
echo old > root/flint.conf
echo old > root/lists.nft
echo new > job/dns
echo new > job/nft
touch root/broken
if sh panel apply; then exit 1; fi
grep -qx old root/flint.conf
grep -qx old root/lists.nft
rm root/broken
sh panel apply
grep -qx new root/flint.conf
grep -qx new root/lists.nft
sh panel vpn lock
grep -q 0xf101 fw/08-flint-lock-vpn.nft
sh panel proxy lock
grep -q 0xf104 fw/08-flint-lock-proxy.nft
touch root/badfw
if sh panel vpn unlock; then exit 1; fi
test -e fw/08-flint-lock-vpn.nft
rm root/badfw
sh panel vpn unlock
test ! -e fw/08-flint-lock-vpn.nft
test -e fw/08-flint-lock-proxy.nft
sh panel proxy restart
grep -q 'proxy counter drop' root/rule
grep -qx start root/operations
if sh panel invalid start; then exit 1; fi
echo PANEL-PASS
