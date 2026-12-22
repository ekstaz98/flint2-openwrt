#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
cp -R config router services.py flintctl "$t/"
cd "$t"
export PATH="$t:$PATH"
./flintctl init
sed 's/^END=149$/END=150/' config/home.example > private/home
cat > ssh <<'MOCK'
#!/bin/bash
set -eu
case "$*" in *'Unexpected board'*'Unexpected release'*'services-install'*) ;; *) exit 1;; esac
mkdir unpacked
tar -xf - -C unpacked
test "$(ls unpacked | wc -l)" -eq 10
grep -q 'listen 10.50.0.1:8080;' unpacked/nginx.conf
grep -q 'iifname "tailscale0" drop' unpacked/input.nft
grep -q 'oifname "tailscale0" drop' unpacked/ts-forward.nft
test -s unpacked/flint-stats
test ! -s unpacked/adguard.hash
MOCK
chmod +x ssh
./flintctl services install
./flintctl services init
sed 's/"usb_uuid": ""/"usb_uuid": "11111111-1111-1111-1111-111111111111"/' config/services.json > private/services.json
mv unpacked first
if ./flintctl services install; then exit 1; fi
test ! -e unpacked
echo SERVICES-INSTALL-PASS
