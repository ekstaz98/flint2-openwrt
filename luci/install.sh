set -eu
test "$(ubus call system board | jsonfilter -e '@.release.version')" = 25.12.7
for f in /etc/init.d/flint /etc/init.d/flint-vina /etc/flint/flint.conf /etc/flint/lists.nft /usr/share/rpcd/ucode/luci; do
    test -s "$f" || { echo "Missing $f"; exit 1; }
done
nft list chain inet flint enforce | grep -q fl-proxy
dir=$(mktemp -d /tmp/flint-ui.XXXXXX)
trap 'rm -rf "$dir"' EXIT
cd "$dir"
tar -xf -
sh -n panel.sh
ucode -c -o /dev/null flint.uc
for file in acl.json menu.json; do jsonfilter -i "$file" -e '@' >/dev/null; done
mkdir -p /www/luci-static/resources/view/flint
put(){
    if [ -f "$2" ]; then cp -p "$2" "$1.old"; else touch "$1.fresh"; fi
    cp "$1" "$2.new"
    chmod "$3" "$2.new"
    mv "$2.new" "$2"
}
files(){
    "$1" panel.sh /usr/libexec/flint-panel 755
    "$1" flint.uc /usr/share/rpcd/ucode/flint 644
    "$1" acl.json /usr/share/rpcd/acl.d/luci-app-flint.json 644
    "$1" control.js /www/luci-static/resources/view/flint/control.js 644
    "$1" menu.json /usr/share/luci/menu.d/luci-app-flint.json 644
}
restore(){
    if [ -e "$1.old" ]; then cp -p "$1.old" "$2"; elif [ -e "$1.fresh" ]; then rm -f "$2"; fi
}
reload(){
    rm -f /tmp/luci-indexcache.*.json
    /etc/init.d/rpcd reload
    sleep 2
}
rollback(){
    trap - EXIT
    set +e
    files restore
    reload
    rm -rf "$dir"
    exit 1
}
trap rollback EXIT
files put
reload
ubus call flint status | jsonfilter -e '@.paths.vpn.dev' | grep -qx fl-awg
ubus call flint lists | jsonfilter -e '@.revision' | grep -q flint.conf
trap 'rm -rf "$dir"' EXIT
echo FLINT_LUCI_OK
