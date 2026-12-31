#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export stub
stub=$(mktemp -d)
trap 'rm -rf -- "$stub"' EXIT
export PATH="$stub:$PATH" XDG_CACHE_HOME="$stub/cache" XDG_CONFIG_HOME="$stub/config" VIAL_ENGINE=lima
export unit="$XDG_CONFIG_HOME/systemd/user/lima-vm@vial-web.service"

cat > "$stub/limactl" <<'LIMA'
#!/bin/sh
set -eu
case "$1" in
	--version) echo 'limactl version 2.2.0' ;;
	list)
		echo 'external|Running|aarch64|1|1|1|/other'
		for name in vialbase-draft vialbase-1; do
			if [ -d "$stub/$name" ]; then echo "$name|Stopped|aarch64|2|2147483648|10737418240|$stub/$name"; fi
		done
		if [ -f "$stub/state" ]; then
			echo "vial-web|$(cat "$stub/state")|aarch64|2|3221225472|21474836480|$stub/data dir/web|/work/a b|/data"
		fi
		if [ -e "$stub/twin" ]; then echo "vial-twin|Running|aarch64|2|3221225472|21474836480|$stub/data dir/twin"; fi ;;
	create)
		test "$*" = "create -y --name=vialbase-draft --cpus=2 --memory=2 --disk=10 --mount-none -"
		test ! -e "$stub/vialbase-draft"
		grep -q download.docker.com
		mkdir -p "$stub/vialbase-draft/sock"
		if [ ! -e "$stub/no-pin" ]; then touch "$stub/vialbase-draft/ssh.known_hosts"; fi
		echo built >> "$stub/builds" ;;
	rename)
		test "$*" = "rename --tty=false vialbase-draft vialbase-1"
		test -z "$(ls "$stub/vialbase-draft")"
		mv "$stub/vialbase-draft" "$stub/vialbase-1" ;;
	clone)
		test "$*" = "clone --tty=false vialbase-1 vial-web --cpus=2 --memory=3 --disk=20"
		test -d "$stub/vialbase-1"
		echo Stopped > "$stub/state"
		test ! -e "$stub/break-clone" ;;
	edit)
		test "$*" = "edit --tty=false vial-web --memory=6"
		test "$(cat "$stub/state")" = Stopped ;;
	delete)
		case "$3" in
			vialbase-draft) rm -rf -- "$stub/vialbase-draft" ;;
			vial-web)
				test ! -e "$unit"
				mv "$stub/state" "$stub/last-state" ;;
			*) exit 1 ;;
		esac ;;
	autostart)
		test "$3" = vial-web
		case "$2" in
			enable) mkdir -p "${unit%/*}"; touch "$unit" ;;
			disable) rm "$unit" ;;
			*) exit 1 ;;
		esac ;;
	start)
		if [ "$3" = vialbase-draft ]; then
			test ! -e "$stub/break-build"
			exit 0
		fi
		test "$*" = "start -y vial-web"
		test "$(cat "$stub/state")" = Stopped
		echo Running > "$stub/state" ;;
	stop)
		if [ "$2" = vialbase-draft ]; then exit 0; fi
		test "$*" = "stop vial-web"
		echo Stopped > "$stub/state" ;;
	shell)
		if [ "$3" = vialbase-draft ]; then exit 0; fi
		if [ -e "$stub/twin" ]; then
			touch "$stub/asked-$3"
			tries=0
			until [ -e "$stub/asked-vial-web" ] && [ -e "$stub/asked-vial-twin" ]; do
				tries=$((tries + 1))
				test "$tries" -lt 50
				sleep 0.1
			done
		elif [ "$3" != vial-web ]; then exit 1; fi
		test "$4" = --
		case "$5" in
			sudo)
				if [ "$*" = "shell --workdir=/ vial-web -- sudo cat /etc/rancher/k3s/k3s.yaml" ]; then echo 'kind: Config'; exit; fi
				test "$6 $7" = "sh -c"
				case "$8" in
					*write-kubeconfig-name*) test "$(cat)" = vial-web; if [ -e "$stub/break-download" ]; then exit 22; fi; echo on > "$stub/cluster" ;;
					*'disable --quiet --now k3s'*) cat >/dev/null; echo off > "$stub/cluster" ;;
					*tune2fs*) cat >/dev/null; echo held > "$stub/held" ;;
					*daemon.json*) cat >/dev/null; echo limited >> "$stub/limits" ;;
					*) cat > "$stub/recorder" ;;
				esac
				test ! -e "$stub/break-guest" ;;
			/usr/local/bin/vial-agent) test -e "$stub/recorder" || exit 127; cat >/dev/null; echo "$6 $7 $8" ;;
			sh) printf '12\n1024\n2048\n180\n123456789abc 7 64\nffffffffffff 9 9\n' ;;
			cat) cat ;;
			*) exit 42 ;;
		esac ;;
	*) exit 1 ;;
esac
LIMA
cat > "$stub/docker" <<'DOCKER'
#!/bin/sh
set -eu
if [ "$1" = compose ]; then test ! -e "$stub/no-compose"; exit; fi
if [ "$1" = context ]; then
	case "$2" in
		show) echo "${DOCKER_CONTEXT:-$(cat "$stub/context")}" ;;
		inspect) cat "$stub/context-$3" ;;
		create)
			test ! -e "$stub/context-$3"
			echo "${5#host=}" > "$stub/context-$3" ;;
		update)
			test -e "$stub/context-$3"
			echo "${5#host=}" > "$stub/context-$3" ;;
		use)
			test -e "$stub/context-$3"
			echo "$3" > "$stub/context" ;;
		rm)
			test "$3" = -f
			rm "$stub/context-$4"
			if [ "$(cat "$stub/context")" = "$4" ]; then echo default > "$stub/context"; fi ;;
		*) exit 1 ;;
	esac
	exit
fi
test "$1" = --host
test "$2" = "unix://$stub/data dir/web/sock/docker.sock"
shift 2
case "$1" in
	ps) echo '123456789abc|api|running|127.0.0.1:8080->80/tcp|"shop"' ;;
	run) test "$2" = "a b" && cat ;;
	stop) test "$2" = 123456789abc ;;
	compose) echo "$*" >> "$stub/composed" ;;
	logs)
		test "$*" = "logs --tail 300 123456789abc"
		if [ -e "$stub/no-log" ]; then echo 'No such container' >&2; exit 1; fi
		echo 'to stderr' >&2
		seq 1 "$(cat "$stub/log-lines")" ;;
	*) exit 1 ;;
esac
DOCKER
cat > "$stub/systemctl" <<'LOGIN'
#!/bin/sh
set -eu
test ! -e "$unit"
case "$*" in
	"--user stop --no-block lima-vm@vial-web.service" | "kill KILL gui/$(id -u)/io.lima-vm.autostart.vial-web") echo first ;;
	"--user kill --signal=KILL lima-vm@vial-web.service" | "bootout gui/$(id -u)/io.lima-vm.autostart.vial-web") echo second ;;
esac >> "$stub/login-job"
LOGIN
cp "$stub/systemctl" "$stub/launchctl"
cat > "$stub/plutil" <<'AGENT'
#!/bin/sh
set -eu
plist="$HOME/Library/LaunchAgents/io.lima-vm.autostart.vial-web.plist"
if [ "$1" = -extract ]; then
	test "$2 $6" = "EnvironmentVariables $plist"
	test -e "$stub/has-env"
	exit 0
fi
if [ "$1" = -insert ]; then
	test "$2 $3 $4 $5" = "EnvironmentVariables -xml <dict/> $plist"
	touch "$stub/has-env"
	echo "insert $2" >> "$stub/agent"
	exit 0
fi
test "$1 $5" = "-replace $plist"
echo "$2 $4" >> "$stub/agent"
AGENT
cat > "$stub/kubectl" <<'KUBECTL'
#!/bin/sh
set -eu
if [ "$*" = "version --client" ]; then test ! -e "$stub/no-kubectl"; exit; fi
test "${KUBECONFIG:-}" = "$stub/data dir/web/kubeconfig.yaml"
grep -q 'kind: Config' "$KUBECONFIG"
case "$*" in
	*/readyz) ;;
	'get pods -A') echo pods ;;
	'apply -f -') cat ;;
	'my-plugin arg1') echo plugin-ok ;;
	*) exit 1 ;;
esac
KUBECTL
chmod +x "$stub/limactl" "$stub/docker" "$stub/systemctl" "$stub/launchctl" "$stub/plutil" "$stub/kubectl"
mkdir -p "$stub/data dir/web"
echo colima > "$stub/context"

reject() {
	if ./vial "$@" 2>/dev/null; then
		echo "Unexpected success for $*" >&2
		exit 1
	fi
}

test "$(./vial list --json)" = '[]'
for command in start ui list delete ssh; do ./vial "$command" --help | grep -q '^VIAL '; done
reject stop external
reject start ../bad
reject _panel create web 2 3 20 --mount /tmp
reject _panel docker web ps
reject _panel fork web copy
touch "$stub/break-build"
reject _panel create web 2 3 20
test ! -e "$stub/vialbase-draft"
test ! -e "$stub/state"
mv "$stub/break-build" "$stub/break-clone"
reject _panel create web 2 3 20
test ! -e "$stub/state"
rm "$stub/break-clone"
./vial _panel create web 2 3 20
test "$(cat "$stub/held")" = held
reject start web --cpu 1
test "$(./vial socket web)" = "unix://$stub/data dir/web/sock/docker.sock"
./vial status web | grep -A 1 'mounts  */work/a b' | grep '^  */data' >/dev/null
./vial _panel snapshot | jq -e 'length == 1 and (.[0] |
	(.name == "web" and .sampled and .used == 1024 and .cpu == 12 and
	(.containers | length == 1 and .[0].name == "api" and .[0].project == "shop" and .[0].cpu == 7 and .[0].used == 64)))' >/dev/null
touch "$stub/twin"
./vial list --json | jq -e 'map(.name) == ["web", "twin"] and all(.sampled)' >/dev/null
rm "$stub/twin"
./vial _panel container-stop web 123456789abc
reject _panel container-stop web --help
echo 3 > "$stub/log-lines"
test "$(./vial _panel logs web 123456789abc)" = "$(printf 'to stderr\n1\n2\n3')"
echo 100000 > "$stub/log-lines"
./vial _panel logs web 123456789abc > "$stub/log"
test "$(tail -n 1 "$stub/log")" = 100000
test "$(wc -c < "$stub/log")" -le 65536
test "$(wc -l < "$stub/log")" -gt 9000
test "$(($(head -n 1 "$stub/log") + $(wc -l < "$stub/log")))" = 100001
touch "$stub/no-log"
if ./vial _panel logs web 123456789abc 2>"$stub/err"; then exit 1; fi
test "$(cat "$stub/err")" = 'No such container'
reject _panel logs web --follow
reject _panel logs web
./vial _panel project-stop web shop
./vial _panel project-start web shop
test "$(cat "$stub/composed")" = "$(printf 'compose -p shop stop\ncompose -p shop start')"
reject _panel project-stop web --help
reject _panel project-stop web 'a b'
touch "$stub/no-compose"
{ ./vial _panel project-stop web shop || true; } 2>&1 | grep 'Docker Compose is missing' >/dev/null
rm "$stub/no-compose"
test "$(echo hello | ./vial ssh web -- cat)" = hello
test "$(echo data | ./vial docker --profile web run 'a b')" = data
test "$(echo next | { ./vial start web >/dev/null; cat; })" = next
code=0
./vial ssh web -- fail || code=$?
test "$code" = 42
rm -f "$stub/recorder"
reject history web
agent=vial-agent
if [ "$(uname -s)" = Darwin ]; then
	agent=vial-agent.tar
	tar -tf "$agent" > "$stub/objects"
	# The release ships this file, so it must not name the account or the folder that built it.
	if grep -v '^[^/]*\.o$' "$stub/objects"; then exit 1; fi
	if tar -tvf "$agent" | grep -v '^-[rwx-]*  *0 0  *0 '; then exit 1; fi
fi
if [ -e "$agent" ]; then
	test "$(./vial start web)" = 'web is running'
	cmp "$agent" "$stub/recorder"
	touch "$stub/break-guest"
	./vial start web > "$stub/trouble" 2>&1
	grep 'Could not hold disk space back in web' "$stub/trouble" >/dev/null
	grep 'Could not update the recorder in web' "$stub/trouble" >/dev/null
	rm "$stub/break-guest"
fi
reject kubectl --profile web get pods -A
reject kubernetes web --on
reject _panel kubernetes web
touch "$stub/no-kubectl"
reject kubernetes web
test ! -e "$stub/cluster"
rm "$stub/no-kubectl"
touch "$stub/break-guest"
reject kubernetes web
rm "$stub/break-guest"
touch "$stub/break-download"
if ./vial kubernetes web > "$stub/dl-err" 2>&1; then exit 1; fi
grep 'Could not download and verify k3s' "$stub/dl-err" >/dev/null
if grep 'journalctl' "$stub/dl-err"; then exit 1; fi
rm "$stub/break-download"
access="$stub/data dir/web/kubeconfig.yaml"
test ! -e "$access"
rm -f "$stub/recorder"
./vial kubernetes web | grep "KUBECONFIG=$access" >/dev/null
if [ -e "$agent" ]; then cmp "$agent" "$stub/recorder"; fi
test "$(cat "$stub/cluster") $(stat -c %a "$access" 2>/dev/null || stat -f %Lp "$access")" = 'on 600'
./vial status web | grep "kubeconfig  *$access" >/dev/null
test "$(./vial kubectl --profile web get pods -A)" = pods
test "$(./vial kubectl --profile web my-plugin arg1)" = plugin-ok
test "$(echo pod | ./vial kubectl --profile web apply -f -)" = pod
./vial kubernetes web --off
test "$(cat "$stub/cluster")" = off
test ! -e "$access"
touch "$stub/recorder"
test "$(TZ=UTC ./vial history web)" = 'history 10 0'
test "$(TZ=America/Regina ./vial history web --minutes 60)" = 'history 60 -21600'
test "$(./vial history web --json --minutes 5)" = 'history 5 json'
test "$(echo next | { ./vial history web >/dev/null; cat; })" = next
reject history web --minutes 0
reject history web --minutes
reject _panel history web
test "$(cat "$stub/limits")" = limited
./vial _panel restart web
test "$(wc -l < "$stub/limits" | tr -d ' ')" = 2
touch "$stub/break-guest"
./vial restart web 2>&1 | grep "Could not limit Docker's logs in web" >/dev/null
rm "$stub/break-guest"
./vial _panel stop web
reject ssh web -- cat
reject history web
./vial list --json | jq -e '.[0].state == "Stopped" and (.[0].sampled | not)' >/dev/null
touch "$stub/no-compose"
{ ./vial doctor || true; } 2>/dev/null | grep 'Docker Compose is missing' >/dev/null
skill=$(./vial skill)
# The Agent Skills format wants the name of the directory, and a description of at most 1,024 characters.
grep -xF "name: ${skill##*/}" "$skill/SKILL.md" >/dev/null
awk '/^description: ./ && length($0) <= 1037 { ok = 1 } END { exit !ok }' "$skill/SKILL.md"
mkdir "$stub/alone"
cp vial "$stub/alone/"
if "$stub/alone/vial" skill 2>/dev/null; then exit 1; fi
rm "$stub/no-compose"
test "$(cat "$stub/context")" = colima
reject use missing
reject use web --force
reject _panel use web
test "$(cat "$stub/context")" = colima
echo 'unix:///old/docker.sock' > "$stub/context-vial-web"
./vial use web | grep 'docker context use colima' >/dev/null
test "$(cat "$stub/context")" = vial-web
test "$(cat "$stub/context-vial-web")" = "$(./vial socket web)"
DOCKER_CONTEXT=colima reject use web
reject start web --disk 10
reject start web --sleep 5
./vial start web --memory 6
reject _panel autostart web
reject autostart web --on
./vial autostart web | grep 'vial restart web' >/dev/null
./vial status web | grep 'starts  *at login' >/dev/null
if [ "$(uname -s)" = Linux ]; then
	grep KillMode=mixed "$unit.d/vial.conf" >/dev/null
	LIMA_HOME="$stub/custom lima" ./vial autostart web >/dev/null
	grep 'Environment="LIMA_HOME='"$stub"'/custom lima"' "$unit.d/vial.conf" >/dev/null
else
	test "$(tr '\n' ' ' < "$stub/agent")" = 'ProcessType Standard ExitTimeOut 60 '
	: > "$stub/agent"
	LIMA_HOME="$stub/custom lima" ./vial autostart web >/dev/null
	grep 'insert EnvironmentVariables' "$stub/agent" >/dev/null
	grep "EnvironmentVariables.LIMA_HOME $stub/custom lima" "$stub/agent" >/dev/null
fi
reject autostart web --off
./vial stop web
./vial autostart web --off
if ./vial status web | grep 'at login' || [ -e "$unit.d" ]; then exit 1; fi
./vial start web >/dev/null
./vial autostart web >/dev/null
touch "$stub/data dir/web/protected"
reject delete web --force
test -e "$unit"
test ! -e "$stub/login-job"
rm "$stub/data dir/web/protected"
reject delete web
test -f "$stub/state"
reject _panel delete web --force
./vial delete web --force
test "$(tr '\n' ' ' < "$stub/login-job")" = 'first second '
test ! -e "$unit.d"
test "$(cat "$stub/context")" = default
test ! -e "$stub/context-vial-web"
test "$(./vial list --json)" = '[]'
./vial start web --cpu 2 --memory 3 --disk 20
test "$(wc -l < "$stub/builds" | tr -d ' ')" = 2
./vial autostart web >/dev/null
./vial stop web
./vial autostart web --off
: > "$stub/login-job"
echo 'unix:///mine.sock' > "$stub/context-vial-web"
./vial delete web --force
test "$(tr '\n' ' ' < "$stub/login-job")" = 'first second '
test -e "$stub/context-vial-web"
rm -r "$stub/vialbase-1"
touch "$stub/no-pin"
./vial start web --cpu 2 --memory 3 --disk 20
printf '#!/bin/sh\necho Linux\n' > "$stub/uname"
chmod +x "$stub/uname"
if env -u XDG_RUNTIME_DIR ./vial ui; then exit 1; fi
printf '#!/bin/sh\necho Darwin\n' > "$stub/uname"
printf '#!/bin/sh\necho "$*" > "$stub/opened"\n' > "$stub/open"
chmod +x "$stub/uname" "$stub/open"
./vial ui
test "$(cat "$stub/opened")" = "--stderr $HOME/Library/Logs/vial-panel.log --env VIAL_PROGRAM=$PWD/vial --env VIAL_ENGINE=lima $PWD/panel/Vial.app"

if [ "$(/usr/bin/uname -s)" = Darwin ]; then
	sed -n '/OPEN_TERMINAL: str = """/,/^"""/p' serum/desktop.blood | sed '1d;$d' > "$stub/open-terminal.applescript"
	osacompile -o "$stub/open-terminal.scpt" "$stub/open-terminal.applescript"
fi

nstub=$(mktemp -d)
trap 'rm -rf -- "$stub" "$nstub"' EXIT
mkdir -p "$nstub/bin" "$nstub/vms" "$nstub/cfg" "$nstub/home"
real=$(/usr/bin/uname -s)
arch=$(/usr/bin/uname -m)
if [ "$arch" = arm64 ]; then arch=aarch64; fi
printf '#!/bin/sh\necho "QEMU emulator version 9.0.0"\n' > "$nstub/bin/qemu-system-$arch"
printf '#!/bin/sh\necho "curl 8.10.0"\n' > "$nstub/bin/curl"
printf '#!/bin/sh\n/usr/bin/uname "$@"\n' > "$nstub/bin/uname"
printf '#!/bin/sh\n/usr/bin/id "$@"\n' > "$nstub/bin/id"
printf '#!/bin/sh\necho 15.5\n' > "$nstub/bin/sw_vers"
printf '#!/bin/sh\necho 1\n' > "$nstub/bin/sysctl"
cat > "$nstub/bin/docker" <<'NDOCK'
#!/bin/sh
set -eu
PATH=/usr/bin:/bin
if [ "$1" = --version ]; then echo "Docker version 29.0.0"; exit; fi
if [ "$1" = compose ]; then echo "Docker Compose version v2.30.0"; exit; fi
if [ "$1" = --host ]; then echo "$*" >> "$nstub/docked"; fi
if [ "$1" = context ]; then
	case "$2" in
		show) echo "${DOCKER_CONTEXT:-$(cat "$nstub/ctx")}" ;;
		inspect) cat "$nstub/ctx-$3" ;;
		create) echo "${5#host=}" > "$nstub/ctx-$3" ;;
		update) echo "${5#host=}" > "$nstub/ctx-$3" ;;
		use) echo "$3" > "$nstub/ctx" ;;
		rm)
			rm -f "$nstub/ctx-$4"
			if [ "$(cat "$nstub/ctx")" = "$4" ]; then echo default > "$nstub/ctx"; fi ;;
		*) exit 1 ;;
	esac
	exit
fi
exit 0
NDOCK
cat > "$nstub/bin/systemctl" <<'UNIT'
#!/bin/sh
echo "$*" >> "$nstub/service"
case "$*" in *is-active*) echo activating; exit 3;; esac
UNIT
printf '#!/bin/sh\necho "$*" >> "$nstub/service"\nexit 1\n' > "$nstub/bin/launchctl"
chmod +x "$nstub/bin/"*
echo default > "$nstub/ctx"
export nstub
nrun() {
	env -u VIAL_ENGINE HOME="$nstub/home" PATH="$nstub/bin" XDG_CONFIG_HOME="$nstub/cfg" XDG_RUNTIME_DIR="$nstub/run" VIAL_NATIVE_HOME="$nstub/vms" ./vial "$@"
}
test "$(nrun list --json)" = '[]'
test "$(nrun _panel snapshot)" = '[]'
if [ "$real" = Darwin ]; then
	nrun doctor | grep 'Apple virtualization ok' >/dev/null
	printf '#!/bin/sh\necho 14.7\n' > "$nstub/bin/sw_vers"
	{ nrun doctor || true; } 2>&1 | grep 'Vial needs macOS 15' >/dev/null
	if nrun start new 2>"$nstub/err"; then exit 1; fi
	grep 'Vial needs macOS 15' "$nstub/err" >/dev/null
	test ! -e "$nstub/vms/new"
	printf '#!/bin/sh\necho 15.5\n' > "$nstub/bin/sw_vers"
else
	{ nrun doctor || true; } 2>&1 | grep "QEMU emulator version 9.0.0" >/dev/null
fi
if { nrun doctor || true; } 2>&1 | grep -i "limactl"; then exit 1; fi
# macOS turns IP forwarding on when the first machine starts, so without one it is no news.
if { nrun doctor || true; } 2>&1 | grep 'IP forwarding'; then exit 1; fi
mkdir -p "$nstub/vms/web/sock"
printf '{"name":"web","cid":10,"arch":"%s","cpu":2,"memory":3,"disk":20,"mounts":["/work/a b","/data"]}\n' "$arch" > "$nstub/vms/web/config.json"
: > "$nstub/vms/web/disk.img"
nrun list --json | jq -e 'length == 1 and .[0].name == "web" and .[0].state == "Stopped" and .[0].cores == 2 and .[0].memory == 3072 and .[0].disk == 20480' >/dev/null
nrun _panel snapshot | jq -e 'length == 1 and .[0].name == "web" and .[0].state == "Stopped"' >/dev/null
test "$(nrun socket web)" = "unix://$nstub/vms/web/sock/docker.sock"
nrun status web | grep -A 1 'mounts  */work/a b' | grep '^  */data' >/dev/null
nrun use web >/dev/null
test "$(cat "$nstub/ctx")" = vial-web
test "$(cat "$nstub/ctx-vial-web")" = "unix://$nstub/vms/web/sock/docker.sock"
perl -e 'use Fcntl ":flock"; $| = 1; open F, ">>", $ARGV[0]; flock F, LOCK_EX; print "held\n"; sleep 60' "$nstub/vms/web/daemon.lock" > "$nstub/held" &
holder=$!
for _ in $(seq 50); do grep held "$nstub/held" >/dev/null && break; sleep 0.1; done
nrun list | grep '^web  ·  Running' >/dev/null
perl -MIO::Socket::UNIX -e '
	alarm 60;
	chdir $ARGV[0] or die;
	my $door = IO::Socket::UNIX->new(Local => "quiet.sock", Listen => 5) or die;
	while (my $c = $door->accept) {
		my $asked = <$c>;
		while (<$c>) { last if /^\r?\n$/ }
		open my $log, ">>", $ARGV[1]; print $log $asked; close $log;
		my $said = $asked =~ m{/df\?} ? q({"Images":[{"Id":"sha256:ab","RepoTags":["a:1"],"Size":9,"SharedSize":2}],"Volumes":[{"Name":"old","UsageData":{"Size":5}}]})
			: $asked =~ m{/containers/} ? q([{"Names":["/api"],"ImageID":"sha256:ab"}]) : q({"message":"volume is in use"});
		print $c "HTTP/1.0 ", ($asked =~ /^DELETE/ ? "409 Conflict" : "200 OK"), "\r\n\r\n$said"; close $c;
	}' "$nstub/vms/web/sock" "$nstub/asked" &
docker=$!
for _ in $(seq 50); do test -S "$nstub/vms/web/sock/quiet.sock" && break; sleep 0.1; done
nrun _panel disk web | jq -e 'map([.kind, .name, .frees, .users]) == [["image", "a:1", 7, ["api"]], ["volume", "old", 5, []], ["cache", "", 0, []]]' >/dev/null
if nrun _panel remove web volume old 2>"$nstub/err"; then exit 1; fi
test "$(cat "$nstub/err")" = 'volume is in use'
nrun _panel remove web cache ''
grep -F 'POST /v1.44/build/prune?all=1 HTTP/1.0' "$nstub/asked" >/dev/null
test "$(wc -l < "$nstub/asked")" -eq 4
for bad in 'volume ../old' 'image a:1' 'container api'; do
	if nrun _panel remove web ${bad% *} "${bad#* }" 2>/dev/null; then exit 1; fi
done
if nrun _panel remove web cache 2>/dev/null; then exit 1; fi
test "$(wc -l < "$nstub/asked")" -eq 4
kill "$docker"
nrun _panel logs web 123456789abc
grep -x -- "--host unix://$nstub/vms/web/sock/quiet.sock logs --tail 300 123456789abc" "$nstub/docked" >/dev/null
: > "$nstub/vms/web/asleep"
for look in 'logs web 123456789abc' 'disk web' 'remove web volume old'; do
	if nrun _panel $look 2>"$nstub/err"; then exit 1; fi
	grep 'web is not running' "$nstub/err" >/dev/null
done
nrun _panel snapshot | jq -e '.[0].state == "Asleep" and .[0].sleep == 0 and .[0].warning == ""' >/dev/null
nrun status web | grep 'Asleep  ·  the next docker command wakes it' >/dev/null
if nrun use web | grep 'not running'; then exit 1; fi
nrun docker --profile web ps
if nrun start web --sleep 5 2>"$nstub/err"; then exit 1; fi
grep 'Run vial stop web' "$nstub/err" >/dev/null
rm "$nstub/vms/web/asleep"
kill "$holder"
nrun autostart web >/dev/null
if [ "$real" = Darwin ]; then
	nunit=$(ls "$nstub/home/Library/LaunchAgents/"dev.mattmartinez.vial.web-*.plist)
	/usr/bin/plutil -lint "$nunit" >/dev/null
	test "$(/usr/bin/plutil -extract ProgramArguments.0 raw "$nunit")" = "$PWD/vial"
	test "$(/usr/bin/plutil -extract EnvironmentVariables.VIAL_ENGINE raw "$nunit")" = native
	test "$(/usr/bin/plutil -extract EnvironmentVariables.VIAL_NATIVE_HOME raw "$nunit")" = "$nstub/vms"
	test "$(/usr/bin/plutil -extract ExitTimeOut raw "$nunit")" = 60
else
	nunit=$(ls "$nstub/cfg/systemd/user/"vial-native-web-*.service)
	grep 'Environment="VIAL_ENGINE=native"' "$nunit" >/dev/null
	grep "Environment=\"VIAL_NATIVE_HOME=$nstub/vms\"" "$nunit" >/dev/null
	grep 'KillMode=process' "$nunit" >/dev/null
	grep 'TimeoutStopSec=75s' "$nunit" >/dev/null
fi
nrun status web | grep 'starts  *at login' >/dev/null
nrun autostart web --off >/dev/null
test ! -e "$nunit"
if nrun start web --disk 10 2>/dev/null; then exit 1; fi
mkdir "$nstub/real"
ln -s real "$nstub/link"
if nrun start web --mount "$nstub/cfg/none" 2>"$nstub/err"; then exit 1; fi
grep 'is not an existing directory' "$nstub/err" >/dev/null
for wrong in '' web WEB 'new --disk 10' 'new --cpu 0' "new --mount $nstub/none"; do
	if nrun fork web $wrong 2>/dev/null; then exit 1; fi
done
if nrun fork none new 2>/dev/null; then exit 1; fi
if [ "$real" = Linux ]; then
	for tool in cp du df; do ln -s "$(command -v "$tool")" "$nstub/bin/$tool"; done
	mv "$nstub/bin/qemu-system-$arch" "$nstub/qemu"
	cat > "$nstub/bin/qemu-system-$arch" <<'QEMU'
#!/bin/sh
for a; do
	case "$a" in file,id=serial,path=*) log=${a#*path=}; echo "$word" > "${log%%,*}";; esac
done
QEMU
	chmod +x "$nstub/bin/qemu-system-$arch"
	if word=no nrun fork web new 2>"$nstub/err"; then exit 1; fi
	if ! grep 'Cannot access /dev/' "$nstub/err" >/dev/null; then
		grep 'The machine stopped early' "$nstub/err" >/dev/null
		test ! -e "$nstub/vms/new"
		test ! -e "$nstub/vms/_fork/new/disk.img"
		if word=VIAL_COPY_OK nrun fork web new --cpu 3 --mount "$nstub/real" 2>"$nstub/err"; then exit 1; fi
		grep 'exited during boot' "$nstub/err" >/dev/null
		test "$(ls "$nstub/vms/_fork")" = lock
		jq -e --arg dir "$nstub/real" '.name == "new" and .cpu == 3 and .memory == 3 and .disk == 20 and .mounts == [$dir] and .cid != 10 and (.token | length) > 20' "$nstub/vms/new/config.json" >/dev/null
		if nrun fork web new 2>/dev/null; then exit 1; fi
		nrun delete new --force
	fi
	mv "$nstub/qemu" "$nstub/bin/qemu-system-$arch"
	for tool in cp du df; do rm "$nstub/bin/$tool"; done
fi
rm "$nstub/vms/web/disk.img"
if nrun start web --mount "$nstub/link" 2>"$nstub/err"; then exit 1; fi
grep -E 'exited during boot|Cannot access /dev/' "$nstub/err" >/dev/null
jq -e --arg link "$nstub/link" '.mounts == [$link]' "$nstub/vms/web/config.json" >/dev/null
for minutes in 5 off; do
	if nrun start web --sleep $minutes 2>/dev/null; then exit 1; fi
	jq -e --arg minutes $minutes '.sleep == ({"off": 0}[$minutes] // ($minutes | tonumber))' "$nstub/vms/web/config.json" >/dev/null
done
if [ "$real" = Darwin ]; then
	job="$nstub/vms/web/daemon.plist"
	/usr/bin/plutil -lint "$job" >/dev/null
	if grep KeepAlive "$job"; then exit 1; fi
	label=gui/$(id -u)/$(/usr/bin/plutil -extract Label raw "$job")
	grep -xF "bootstrap ${label%/*} $job" "$nstub/service" >/dev/null
	log="$nstub/vms/web/daemon.log"
	grep -xF 'vial: starts it without launchd: launchctl ended with code 1: ' "$log" >/dev/null
	mkdir "$nstub/home/Documents"
	ln -s home/Documents "$nstub/guarded"
	for share in "$nstub/guarded" "$nstub/home/documents" "$nstub/home"; do
		: > "$nstub/service"
		if nrun start web --mount "$share" 2>/dev/null || grep bootstrap "$nstub/service"; then exit 1; fi
		grep -xF "vial: starts it without launchd: macOS guards $share" "$log" >/dev/null
	done
	mv "$nstub/bin/launchctl" "$nstub/launchctl"
	printf '#!/bin/sh\nprintf "job = {\\n\\tpid = 1\\n}\\n"\n' > "$nstub/bin/launchctl"
	chmod +x "$nstub/bin/launchctl"
	if nrun start web --mount "$nstub/link" 2>/dev/null; then exit 1; fi
	grep -xF 'vial: starts it without launchd: the background process did not take the machine in time' "$log" >/dev/null
	mv "$nstub/launchctl" "$nstub/bin/launchctl"
else
	mv "$nstub/bin/systemctl" "$nstub/systemctl"
	cat > "$nstub/bin/systemctl" <<'UNIT'
#!/bin/sh
echo "$*" >> "$nstub/service"
if [ "$(/usr/bin/grep -c is-active "$nstub/service")" -lt 3 ]; then echo deactivating; else echo inactive; fi
UNIT
	chmod +x "$nstub/bin/systemctl"
	: > "$nstub/service"
	if nrun start web 2>"$nstub/err"; then exit 1; fi
	if ! grep 'Cannot access /dev/' "$nstub/err" >/dev/null; then
		test "$(sed 's/ vial-run-.*//' "$nstub/service" | tr '\n' ' ')" = '--user is-active --user is-active --user is-active --user reset-failed '
		grep -xF 'vial: waits for the end of the last background process' "$nstub/vms/web/daemon.log" >/dev/null
		grep '^vial: starts it without systemd: ' "$nstub/vms/web/daemon.log" >/dev/null
	fi
	mv "$nstub/systemctl" "$nstub/bin/systemctl"
fi
nrun autostart web >/dev/null
: > "$nstub/service"
nrun stop web
if [ "$real" = Darwin ]; then
	grep -xF "bootout $label" "$nstub/service" >/dev/null
else
	grep -xF -- "--user stop --no-block ${nunit##*/}" "$nstub/service" >/dev/null
fi
sed -i.old "s|$PWD/vial|/old/vial|" "$nunit"
if grep -F "$PWD/vial" "$nunit" || nrun start web 2>"$nstub/err"; then exit 1; fi
grep 'Cannot access /dev/' "$nstub/err" >/dev/null || grep -F "$PWD/vial" "$nunit" >/dev/null
if nrun delete web 2>/dev/null; then exit 1; fi
nrun delete web --force
if [ "$real" = Darwin ]; then
	grep -xF "bootstrap ${label%/*} $nunit" "$nstub/service" >/dev/null
	test "$(tail -n 1 "$nstub/service")" = "bootout $label"
fi
test ! -d "$nstub/vms/web"
test ! -e "$nunit"
nrun _daemon web 2>"$nstub/err"
grep 'missing config' "$nstub/err" >/dev/null
test "$(cat "$nstub/ctx")" = default
test "$(nrun list --json)" = '[]'
echo "ok: CLI and panel commands"
