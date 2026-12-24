#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
blood build --release -o ./vial
if [ "$(uname -s)" = Darwin ]; then
	mkdir -p panel/Vial.app/Contents/MacOS
	cp panel/Info.plist panel/Vial.app/Contents/Info.plist
	xcrun swiftc -O -swift-version 5 panel/mac.swift -o panel/Vial.app/Contents/MacOS/Vial
	codesign --force --sign - panel/Vial.app
fi
