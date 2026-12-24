#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
blood build --release -o ./vial
if [ "$(uname -s)" = Darwin ]; then
	xcrun swiftc -O -swift-version 5 panel/mac.swift -o panel/VialPanel
fi
