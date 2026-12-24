#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
blood pkg fetch
blood build vial.main --release -o ./vial
if [ "$(uname -s)" = Darwin ]; then
	mkdir -p panel/Vial.app/Contents/MacOS
	cp panel/Info.plist panel/Vial.app/Contents/Info.plist
	xcrun swiftc -O -swift-version 5 panel/mac.swift -o panel/Vial.app/Contents/MacOS/Vial
	codesign --force --sign - panel/Vial.app
	BLOOD_CC="$PWD/tools/pack-objects.sh" blood build agent.main --release --target "$(uname -m | sed s/arm64/aarch64/)-unknown-linux-gnu" -o ./vial-agent.tar
else
	blood build agent.main --release -o ./vial-agent
	blood build serum.main --release -o ./vial-panel
fi
