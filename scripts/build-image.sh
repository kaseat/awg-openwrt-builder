#!/usr/bin/env bash
# Build only stock-layout sysupgrade images, with no site files.
set -euo pipefail
case "${1:-}" in
  ax3000t) profile=xiaomi_mi-router-ax3000t; ext=bin ;;
  ax6000-stock) profile=xiaomi_redmi-router-ax6000-stock; ext=bin ;;
  bpi-r3) profile=bananapi_bpi-r3; ext=itb ;;
  *) echo "Usage: $0 {ax3000t|ax6000-stock|bpi-r3} APK_DIRECTORY" >&2; exit 2 ;;
esac
release=25.12.7
kernel='6.12.122~d8fec27422a1f85c9ef6749beff86102-r1'
base="https://downloads.openwrt.org/releases/$release/targets/mediatek/filogic"
ib="openwrt-imagebuilder-$release-mediatek-filogic.Linux-x86_64"
sha=b858d8c0d7d9dce0dd36c462de5c8663729348df3b1e9fb64fe76ce4bda7d632
apks=$(realpath "${2:?Missing APK directory}")
dist="$PWD/dist"
mkdir "$dist"
work=$(mktemp -d "${RUNNER_TEMP:-/tmp}/filogic.XXXXXXXX")
cd "$work"
curl -fsSL --retry 4 -o builder.tar.zst "$base/$ib.tar.zst"
echo "$sha  builder.tar.zst" | sha256sum -c -
tar -I zstd -xf builder.tar.zst
cd "$ib"
shopt -s nullglob
for pkg in amneziawg-tools kmod-amneziawg luci-proto-amneziawg; do
  files=("$apks/$pkg"-*.apk)
  [[ ${#files[@]} == 1 ]] || { echo "Expected exactly one $pkg"; exit 1; }
  meta=$(staging_dir/host/bin/apk adbdump "${files[0]}")
  name=$(awk '$1=="name:" {print $2; exit}' <<< "$meta")
  version=$(awk '$1=="version:" {print $2; exit}' <<< "$meta")
  test "$name" = "$pkg"
  case "$pkg" in
    kmod-amneziawg)
      grep -Fq "kernel=$kernel" <<< "$meta"
      [[ "$version" == 6.12.122.3.1.* ]] ;;
    *) [[ "$version" == 3.1.* ]] ;;
  esac
  cp "${files[0]}" "packages/$pkg-$version.apk"
  echo "Verified $pkg $version"
done
required='dnsmasq-full luci luci-ssl luci-app-firewall luci-app-package-manager ca-certificates curl coreutils-sha256sum amneziawg-tools kmod-amneziawg luci-proto-amneziawg'
args=(PROFILE="$profile" PACKAGES="-dnsmasq $required" EXTRA_IMAGE_NAME=awg31)
make image "${args[@]}"
out=bin/targets/mediatek/filogic
images=("$out"/*awg31*-"$profile"-squashfs-sysupgrade."$ext")
[[ ${#images[@]} == 1 ]] || { ls -lh "$out"; exit 1; }
image=${images[0]}
test -s "$image"
manifest="$dist/installed-packages.manifest"
make manifest "${args[@]}" > "$manifest"
for pkg in $required; do
  grep -E "^$pkg[[:space:]]" "$manifest"
done
if grep -E '^dnsmasq[[:space:]]' "$manifest"; then exit 1; fi
cp "$image" "$dist/"
cd "$dist"
sha256sum "$(basename "$image")" installed-packages.manifest > SHA256SUMS
sha256sum -c SHA256SUMS
cat SHA256SUMS
