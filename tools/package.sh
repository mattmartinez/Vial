#!/bin/bash
# Builds the release archive for this system. Run it on both Macs and on ARM Linux first, and put their archives in dist.
# On Arch Linux, it then writes the checksums, pins the recipes to those exact bytes, and builds the package. Copy PKGBUILD and
# .SRCINFO from dist/arch into the AUR repository, and dist/vial-vm.rb into the Homebrew tap.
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

case $system-$(uname -m) in
# The runtime that comes with Blood 0.0.25 needs glibc 2.42, which leaves out Debian 13. When a build names another
# processor, Blood compiles the runtime itself. Haswell comes closest to Blood's default, x86-64-v3. Drop this once Blood
# has the fix: https://github.com/anomalyco/blood/issues/7041
linux-x86_64) export BLOOD_CPU=haswell ;;
# By default, Blood builds for Armv8.2. A Raspberry Pi 4 has an older processor.
linux-aarch64) export BLOOD_CPU=generic ;;
esac
tools/build.sh
mkdir -p dist
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
mkdir -p "$stage/$name/panel"
cp -R LICENSE skills vial "$stage/$name/"
cp panel/*.txt panel/*.woff2 panel/*.webp panel/*.svg "$stage/$name/panel/"

if [ "$system" = macos ]; then
	cp vial-agent.tar vial-machine "$stage/$name/"
	cp -R panel/Vial.app "$stage/$name/panel/"
	/usr/bin/tar --no-mac-metadata --no-xattrs --uid 0 --gid 0 --uname '' --gname '' \
		-C "$stage" -czf "dist/$name.tar.gz" "$name"
	exit
fi

glibc=$(readelf --version-info vial vial-agent vial-panel | grep -oP 'GLIBC_\K[0-9.]+' | sort -V | tail -1)
if [ "$(printf '%s\n' "$glibc" 2.36 | sort -V | tail -1)" != 2.36 ]; then
	echo "This build needs glibc $glibc, but README.md promises 2.36." >&2
	exit 1
fi
cp vial-agent vial-panel packaging/dev.mattmartinez.Vial.desktop "$stage/$name/"
tar --sort=name --mtime="@${SOURCE_DATE_EPOCH:-0}" --owner=0 --group=0 --numeric-owner \
	-C "$stage" -czf "dist/$name.tar.gz" "$name"
cd dist
sha256sum "vial-v$version"-*.tar.gz > SHA256SUMS.txt
# Puts the version and the checksum of each archive into a recipe.
fill() {
	local edits=(-e "s/@VERSION@/$version/g") sum file
	while read -r sum file; do
		file=${file#"vial-v$version-"}
		edits+=(-e "s/@${file%.tar.gz}@/$sum/")
	done < SHA256SUMS.txt
	sed "${edits[@]}" "$1"
}
fill ../packaging/homebrew/vial-vm.rb.in > vial-vm.rb
for other in macos-arm64 macos-x86_64 linux-aarch64 linux-x86_64; do
	[ -e "vial-v$version-$other.tar.gz" ] || echo "SHA256SUMS.txt and the recipes lack $other. Build that archive on its own system, put it in dist, and run this again." >&2
done
command -v makepkg >/dev/null || { echo "No makepkg here, so there is no Arch package."; exit; }
mkdir -p arch
fill ../packaging/arch/PKGBUILD.in > arch/PKGBUILD
export SRCDEST="$PWD"
cd arch
makepkg --cleanbuild --force --clean
makepkg --printsrcinfo > .SRCINFO
