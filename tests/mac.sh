#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/config" "$tmp/etc/config"
cp flintctl "$tmp/"
cp config/home.example "$tmp/config/"
cd "$tmp"
./flintctl init
if ./flintctl init; then exit 1; fi
sed 's/^END=149$/END=150/' config/home.example > private/home
export HOME="$tmp" PATH="$tmp:$PATH" COPYFILE_DISABLE=1
cat > ssh <<'MOCK'
#!/bin/bash
case "$*" in
  *sysupgrade*) test ! -f "$HOME/fail" || exit 42; tar -czf - -C "$HOME" etc;;
  *flint-plan*) cat;;
  *) exit 1;;
esac
MOCK
chmod +x ssh
./flintctl plan | grep -q "limit='101'"
./flintctl stage 192.168.1.1 | grep -q "ipaddr='10.50.0.1'"
touch etc/config/{network,wireless,dhcp}
d=$(./flintctl backup | tail -1)
./flintctl verify 10.50.0.1 "$d"
echo invalid >>"$d/config.tar.gz"
if ./flintctl verify 10.50.0.1 "$d" 2>/dev/null; then exit 1; fi
mv etc/config/network etc/missing
if ./flintctl backup; then exit 1; fi
touch fail
if ./flintctl backup; then exit 1; fi
if ./flintctl backup 192.168.2.88; then exit 1; fi
echo LAN=10.40.0.1 >> private/home
if ./flintctl plan; then exit 1; fi
echo LAN=192.168.12.102 >> private/home
if ./flintctl plan; then exit 1; fi
echo LAN=192.168.12.1 >> private/home
./flintctl plan | grep -q 192.168.12.1
echo PASS
