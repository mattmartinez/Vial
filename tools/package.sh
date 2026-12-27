#!/bin/bash
# Builds the release archive for this system. Run it on both Macs first and put their archives in dist.
# On Arch Linux, it then writes the checksums, pins the recipe to those exact bytes, and builds the package.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 022
version=$(sed -n 's/^    version: "\(.*\)"/\1/p' package.blood)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
for f in agent/package.blood machine/package.blood serum/package.blood panel/Info.plist main.blood README.md; do
	grep -qF "$version" "$f" || { echo "$f does not mention version $version" >&2; exit 1; }
done
system=linux
if [ "$(uname -s)" = Darwin ]; then system=macos; fi
name=vial-v$version-$system-$(uname -m)

tools/build.sh
mkdir -p dist
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
mkdir -p "$stage/$name/panel"
cp LICENSE vial "$stage/$name/"
cp panel/*.txt panel/*.woff2 panel/*.webp panel/*.svg "$stage/$name/panel/"

if [ "$system" = macos ]; then
	cp vial-agent.tar vial-machine "$stage/$name/"
	cp -R panel/Vial.app "$stage/$name/panel/"
	/usr/bin/tar --no-mac-metadata --no-xattrs --uid 0 --gid 0 --uname '' --gname '' \
		-C "$stage" -czf "dist/$name.tar.gz" "$name"
	exit
fi

cp vial-agent vial-panel packaging/dev.mattmartinez.Vial.desktop "$stage/$name/"
tar --sort=name --mtime="@${SOURCE_DATE_EPOCH:-0}" --owner=0 --group=0 --numeric-owner \
	-C "$stage" -czf "dist/$name.tar.gz" "$name"
cd dist
sha256sum "vial-v$version"-*.tar.gz > SHA256SUMS.txt
for mac in macos-arm64 macos-x86_64; do
	[ -e "vial-v$version-$mac.tar.gz" ] || echo "SHA256SUMS.txt lacks $mac. Build that archive on a Mac, put it in dist, and run this again." >&2
done
command -v makepkg >/dev/null || { echo "No makepkg here, so there is no Arch package."; exit; }
mkdir -p arch
sed -e "s/@VERSION@/$version/" -e "s/@SHA256@/$(sha256sum "$name.tar.gz" | cut -d' ' -f1)/" \
	../packaging/arch/PKGBUILD.in > arch/PKGBUILD
export SRCDEST="$PWD"
cd arch
makepkg --cleanbuild --force --clean
