#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export stub
stub=$(mktemp -d)
trap 'rm -rf -- "$stub"' EXIT
export PATH="$stub:$PATH"

cat > "$stub/limactl" <<'LIMA'
#!/bin/sh
set -eu
case "$1" in
	list)
		echo 'external|Running|aarch64|1|1|1|/other'
		if [ -f "$stub/state" ]; then
			echo "vial-web|$(cat "$stub/state")|aarch64|2|3221225472|21474836480|/data dir/web"
		fi ;;
	create)
		test "$*" = "create -y --name=vial-web --cpus=2 --memory=3 --disk=20 --mount-none template:docker"
		echo Stopped > "$stub/state" ;;
	start)
		test "$*" = "start -y vial-web"
		test "$(cat "$stub/state")" = Stopped
		echo Running > "$stub/state" ;;
	stop)
		test "$*" = "stop vial-web"
		echo Stopped > "$stub/state" ;;
	shell)
		test "$3" = vial-web
		test "$4" = --
		case "$5" in
			sh) printf '12\n1024\n2048\n180\n' ;;
			cat) cat ;;
			*) exit 42 ;;
		esac ;;
	*) exit 1 ;;
esac
LIMA
cat > "$stub/docker" <<'DOCKER'
#!/bin/sh
set -eu
test "$1" = --host
test "$2" = 'unix:///data dir/web/sock/docker.sock'
shift 2
case "$1" in
	ps) echo '123456789abc|api|running|127.0.0.1:8080->80/tcp' ;;
	run) test "$2" = "a b" && cat ;;
	stop) test "$2" = 123456789abc ;;
	*) exit 1 ;;
esac
DOCKER
chmod +x "$stub/limactl" "$stub/docker"

reject() {
	if ./vial "$@" 2>/dev/null; then
		echo "Unexpected success for $*" >&2
		exit 1
	fi
}

test "$(./vial list --json)" = '[]'
reject stop external
reject start ../bad
reject _panel create web 2 3 20 --mount /tmp
reject _panel docker web ps
./vial _panel create web 2 3 20
reject start web --cpu 1
test "$(./vial socket web)" = 'unix:///data dir/web/sock/docker.sock'
./vial _panel snapshot | jq -e 'length == 1 and (.[0] |
	(.name == "web" and .sampled and .used == 1024 and .cpu == 12 and .containers[0].name == "api"))' >/dev/null
./vial _panel container-stop web 123456789abc
reject _panel container-stop web --help
test "$(echo hello | ./vial ssh web -- cat)" = hello
test "$(echo data | ./vial docker --profile web run 'a b')" = data
code=0
./vial ssh web -- fail || code=$?
test "$code" = 42
./vial _panel restart web
./vial _panel stop web
reject ssh web -- cat
./vial list --json | jq -e '.[0].state == "Stopped" and (.[0].sampled | not)' >/dev/null
echo "ok: CLI and panel commands"
