#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
cp -R config router flintctl build_routes.py "$t/"
cd "$t"
export PATH="$t:$PATH"
./flintctl init
sed 's/^END=149$/END=150/' config/home.example > private/home
mkdir tools
cat > tools/build-engines <<'MOCK'
#!/bin/sh
touch "$1/awg" "$1/amneziawg-go" "$1/SHA256SUMS"
MOCK
cat > ssh <<'MOCK'
#!/bin/bash
set -eu
case "$*" in *'Unexpected board'*'Unexpected release'*'sha256sum -c'*'ENGINES_OK'*) ;; *) exit 1;; esac
mkdir check
tar -xf - -C check
python3 - <<'PY'
import json, pathlib
p=pathlib.Path('check')
assert sorted(i.name for i in p.iterdir())==['SHA256SUMS','amneziawg-go','awg','sing-box.json','xray.json']
for f in p.glob('*.json'):
    assert '127.0.0.1' in f.read_text()
    assert 'tun' in json.dumps(json.loads(f.read_text())['inbounds'])
PY
MOCK
chmod +x ssh tools/build-engines
./flintctl engines install
echo ENGINE-ARCHIVE-PASS
