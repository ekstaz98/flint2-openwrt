#!/bin/sh
# Adapted from 9bced95. Mac, read-only, stable target only.
set -eu
base=https://downloads.openwrt.org
tmp=$(mktemp -d)
trap 'rm -f "$tmp/index" "$tmp/sums"; rmdir "$tmp"' EXIT
fetch(){ curl --proto '=https' --proto-redir '=https' -fsSL --max-time 30 "$1" -o "$2"; }
fetch "$base/" "$tmp/index"
latest=$(grep -Eo 'releases/[0-9]+\.[0-9]+\.[0-9]+/' "$tmp/index" | head -1 | cut -d/ -f2)
[ -n "$latest" ] || { echo 'Check the official stable release manually' >&2; exit 1; }
url="$base/releases/$latest/targets/mediatek/filogic"
image="openwrt-$latest-mediatek-filogic-glinet_gl-mt6000-squashfs-sysupgrade.bin"
fetch "$url/sha256sums" "$tmp/sums"
hash=$(awk -v img="$image" '$2==img || $2=="*"img {print $1}' "$tmp/sums")
printf '%s\n' "$hash" | grep -Eq '^[a-f0-9]{64}$'
printf 'Project target %s\nPublished release %s\n%s/%s\nSHA256 %s\n' "${1:-unknown}" "$latest" "$url" "$image" "$hash"
