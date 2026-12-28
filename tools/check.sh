#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Git sets these for hooks, and they would point the Bandage clone at this repository.
unset $(git rev-parse --local-env-vars)
export PATH="$HOME/.blood/bin:$PATH"

bandage_rev=7e3e9d32f0625cb66cc597440b51ca2828cf7fa1
bandage=${XDG_CACHE_HOME:-$HOME/.cache}/vial-tools/bandage-$bandage_rev

if [ ! -x "$bandage" ]; then
	echo "==> build Bandage ${bandage_rev:0:7}"
	src=$(mktemp -d)
	trap 'rm -rf -- "$src"' EXIT
	git -C "$src" init -q
	git -C "$src" fetch -q --depth 1 https://github.com/anveld-dev/bandage.git "$bandage_rev"
	git -C "$src" checkout -q FETCH_HEAD
	(cd "$src" && blood pkg fetch && blood build --release -o "$src/bandage")
	mkdir -p "$(dirname "$bandage")"
	install -m 755 "$src/bandage" "$bandage"
fi

echo "==> blood pkg fetch"
blood pkg fetch
echo "==> blood check"
blood check --all-errors
echo "==> blood test"
blood test
echo "==> blood lint"
findings=$(blood --json lint | jq -r '.findings[] | select(.def_name | test("^(vial|agent|machine|objc|serum|share|vm)[.]")) | "\(.def_name): \(.rule): \(.message)"')
if [ -n "$findings" ]; then
	echo "$findings"
	exit 1
fi
echo "==> bandage"
base=${BANDAGE_BASE:-origin/main}
if git rev-parse --verify --quiet "$base^{commit}" >/dev/null; then
	"$bandage" audit --base "$base" --fail-on warn ${GITHUB_ACTIONS:+--format github}
else
	"$bandage" --fail-on warn ${GITHUB_ACTIONS:+--format github}
fi
