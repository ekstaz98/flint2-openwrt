#!/bin/bash
# No network or root privileges. Rewrite absolute device paths in a sandbox.
set -eu
cd "$(dirname "$0")/.."
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
mkdir -p "$t"/{config,private,router,bin,etc/init.d,tmp}
cp flintctl "$t/"
cp config/{home.example,adguard.yaml.in} "$t/config/"
sed "s|/etc/|$t/etc/|g;s|/tmp/|$t/tmp/|g" router/install-dns > "$t/router/install-dns"
cd "$t"
export PATH="$t/bin:$PATH"
sed 's/^END=149$/END=150/' config/home.example > private/home
printf '$2b$12$%053d\n' 0 > private/adguard.hash
touch etc/dnsmasq.conf
cat > bin/ssh <<'MOCK'
#!/bin/bash
set -eu
cmd=${!#}
case "$cmd" in *'Unexpected release'*) sh -c "$cmd";; *) exit 1;; esac
MOCK
cat > bin/mock <<'MOCK'
#!/bin/sh
set -eu
case "${0##*/}" in
 ubus) echo '{}';;
 jsonfilter) echo 25.12.7;;
 dnsmasq) case "$1" in --version) echo ' nftset ';; restart) echo restart >> events;; esac;;
 uci)
    case "$*" in
      'show dhcp') echo 'dhcp.main=dnsmasq';;
      '-q get adguardhome.config.work_dir') echo "$PWD/etc/adguardhome/work";;
      *get*server*) cat server 2>/dev/null || :;;
      *get*noresolv*) cat nr 2>/dev/null || :;;
      *delete*server*) rm -f server;;
      *delete*noresolv*) rm -f nr;;
      add_list*) echo '127.0.0.1#5353' > server;;
      set*noresolv*) echo 1 > nr;;
    esac;;
 apk)
    if [ "$1" = add ]; then
      grep -q 'password: .*\$2b' etc/adguardhome/adguardhome.yaml
      mkdir -p etc/adguardhome/work/data/filters
      echo sample > etc/adguardhome/work/data/filters/1.txt
      echo install >> events
    fi;;
 nslookup)
    if [ "$2" = 127.0.0.1 ] && [ -f broken ]; then exit 1; fi
    case "$1" in doubleclick.net) echo 'Address: 0.0.0.0';; *) echo 'Name: test';; esac;;
 netstat)
    echo 'udp 0.0.0.0:67 LISTEN'
    if [ -f events ]; then echo 'tcp 127.0.0.1:3000 LISTEN'; fi;;
esac
MOCK
chmod +x bin/mock bin/ssh
for a in ubus jsonfilter dnsmasq uci apk nslookup netstat AdGuardHome chown sleep; do ln -s mock "bin/$a"; done
for a in dnsmasq adguardhome; do ln -s "$t/bin/mock" "etc/init.d/$a"; done
echo custom > server
if ./flintctl dns install; then exit 1; fi
test ! -e events
rm server
touch broken
if ./flintctl dns install; then exit 1; fi
test ! -e nr && test ! -e server || exit 1
test "$(grep -c restart events)" = 2
rm broken
./flintctl dns install
./flintctl dns install
test "$(cat nr)" = 1
test "$(cat server)" = '127.0.0.1#5353'
test "$(grep -c restart events)" = 3
test "$(grep -c install events)" = 1
echo INSTALL-DNS-PASS
