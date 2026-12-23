set -eu
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
cd "$d"
cp /etc/flint/flint.conf /etc/flint/lists.nft .
sed -e "s|/etc/flint/|$d/|g;s|/tmp/flint-panel|$d/job|g;s|/usr/libexec/flint-panel|$d/helper|g" /usr/share/rpcd/ucode/flint |sed '/^return { flint:/,$d' > test.uc
cat >> test.uc <<'TEST'
let original=readlists();
let args={revision:original.revision};
for(let k in groups) args[k]=join('\n', original.entries[k]);
args.direct+='\nnew.test\n192.0.2.128/25';
let result=change(args,true);
print(result,'\n');
if(!result.ok) die('apply');
if(change(args,true).error!='STALE') die('revision');
if(index(readlists().entries.direct,'new.test')<0) die('missing');
print('ROUNDTRIP_OK\n');
TEST
cat > helper <<'HELPER'
#!/bin/sh
set -eu
dnsmasq --test --conf-file="$PWD/job/dns"
nft -c -f job/nft
cp job/nft lists.nft
cp job/dns flint.conf
HELPER
chmod +x helper
ucode test.uc
