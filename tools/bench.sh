#!/bin/bash
# Times Vial, Colima, and Docker Engine with the same tests on one computer.
#
#	tools/bench.sh run vial colima engine
#	tools/bench.sh first vial colima
#	tools/bench.sh report
#	tools/bench.sh clean
#
# "run" goes through every test BENCH_RUNS times, 10 by default, with one machine at a time. "first" times the first
# start on a new computer, which downloads everything. "report" prints the medians. BENCH_DIR holds the machines, the
# test image, and the results. VIAL, COLIMA, and BENCH_ENGINE name another vial, another colima, and the Docker host of
# another engine. "clean" deletes the machines and the test image, and keeps the results. Nothing here touches your own
# machines, Docker contexts, or Kubernetes files. The memory and processor rows need Linux.
set -euo pipefail

dir=${BENCH_DIR:-$HOME/.cache/vial-bench} runs=${BENCH_RUNS:-10}
vial=${VIAL:-$(cd "$(dirname "$0")/.." && pwd)/vial} colima=${COLIMA:-colima}
cpu=4 memory=8 disk=60 port=18500 host_port=18501 image=vial-bench:1
library=public.ecr.aws/docker/library
base=$library/node:24-trixie-slim@sha256:fc3d17e5f2086c620cceb5410af6a7b1e44e6e3079865fbd991101784c896fe6
pulled=$library/postgres:17.7-trixie@sha256:2006493727bd5277eece187319af1ef82b4cf82cf4fc1ed00da0775b646ac2a4
share=$dir/share results=$dir/results.tsv log=$dir/bench.log
export DOCKER_CONFIG=$dir/docker

rows='first|First start, with every download|s
new|Start of a new machine|s
start|Start of a stopped machine|s
again|Start of a running machine|s
stop|Stop of a machine|s
kubernetes|Kubernetes ready on a new machine|s
run|docker run --rm|s
exec|docker exec|s
detach|docker run -d with a port|s
answer|Wait for the port after docker run -d|s
port-in|Data into a published port|MB/s
port-out|Data out of a published port|MB/s
visit|New connection to a published port|ms
echo|Round trip on an open connection|ms
fetch|Data from this computer to a container|MB/s
give|Data from a container to this computer|MB/s
exec-out|Output of docker exec|MB/s
logs|Output of docker logs|MB/s
save|Output of docker save|MB/s
pull|Image pull, 160 MB|s
build|Image build, 2,000 changed files|s
disk-write|Container disk, write and fsync|MB/s
disk-sync|Container disk, 4 KiB writes with fsync|per s
share-read|Shared folder, read|MB/s
share-write|Shared folder, write and fsync|MB/s
npm|Shared folder, npm ci|s
git|Shared folder, git status with 10,000 files|s
memory-new|Memory of a new idle machine|MiB
memory-used|Memory of an idle machine after the tests|MiB
idle|Processor use of an idle machine|% of a core'

# Runs on this computer and in the containers, so that both ends measure the same way.
helper=$(cat <<'PERL'
use strict; use warnings; use IO::Handle; use IO::Socket::INET; use Time::HiRes qw(time sleep);
$| = 1; $SIG{PIPE} = "IGNORE";
my ($mode, @a) = @ARGV;
my $big = 1 << 20;
sub noise { join "", map { pack "N", rand 2 ** 32 } 1 .. $_[0] / 4 }
sub dial { IO::Socket::INET->new(PeerAddr => $_[0], PeerPort => $_[1], Proto => "tcp", Timeout => 5) or die "no connection to @_: $!\n" }
sub quiet {
	my $pid = fork;
	if (!$pid) { open STDIN, "<", "/dev/null"; open STDOUT, ">&", \*STDERR; exec @_ or exit 127 }
	waitpid $pid, 0;
	$? and die "@_[0 .. 1]: exit ", $? >> 8, "\n";
}
sub answers {
	my $s = eval { dial("127.0.0.1", $_[0]) } or return 0;
	syswrite $s, "ex";
	my ($ready, $got) = ("", "");
	vec($ready, fileno $s, 1) = 1;
	select($ready, undef, undef, 1) and sysread $s, $got, 1;
	$got eq "x";
}
if ($mode eq "limit") {
	my $seconds = shift @a;
	my $pid = fork;
	if (!$pid) { setpgrp; exec @a or exit 127 }
	$SIG{ALRM} = sub { kill "KILL", -$pid; die "@a[0 .. 1] took more than $seconds s\n" };
	alarm $seconds;
	waitpid $pid, 0;
	exit($? ? $? >> 8 || 1 : 0);
}
elsif ($mode eq "clock") { my $s = time; quiet(@a); printf "%.3f\n", time - $s }
elsif ($mode eq "publish") {
	my $port = shift @a;
	my $s = time; quiet(@a); my $ran = time;
	until (answers($port)) { time - $ran < 30 or die "no answer on port $port\n"; sleep 0.002 }
	printf "%.3f %.3f\n", $ran - $s, time - $ran;
}
elsif ($mode eq "serve") {
	my $door = IO::Socket::INET->new(LocalAddr => $a[0], LocalPort => $a[1], Listen => 128, ReuseAddr => 1) or die "$!\n";
	$SIG{CHLD} = "IGNORE";
	while (1) {
		my $s = $door->accept or next;
		if (fork) { close $s; next }
		sysread $s, my $job, 1 or exit;
		if ($job eq "i") { my $n = 0; while (my $r = sysread $s, my $b, $big) { $n += $r } syswrite $s, $n }
		if ($job eq "o") { my $zeros = "\0" x $big; 1 while syswrite $s, $zeros }
		if ($job eq "e") { my $b; syswrite $s, $b while sysread $s, $b, 4096 }
		exit;
	}
}
elsif ($mode eq "in") {
	my ($host, $port, $seconds) = @a;
	my ($s, $data, $sent, $got) = (dial($host, $port), "\0" x $big, 0, "");
	syswrite $s, "i";
	my $begin = time;
	while (time - $begin < $seconds) { $sent += syswrite($s, $data) // die "$!\n" }
	shutdown $s, 1;
	1 while sysread $s, $got, 64, length $got;
	$got eq $sent or die "sent $sent, arrived $got\n";
	printf "%.1f\n", $sent / (time - $begin) / 1e6;
}
elsif ($mode eq "out") {
	my ($host, $port, $seconds) = @a;
	my ($s, $n, $b) = (dial($host, $port), 0);
	syswrite $s, "o";
	sysread $s, $b, $big or die "no data\n";
	my $begin = time;
	while (time - $begin < $seconds) { $n += sysread($s, $b, $big) || die "the data ended\n" }
	printf "%.1f\n", $n / (time - $begin) / 1e6;
}
elsif ($mode eq "visit") {
	my ($port, $seconds) = @a;
	my ($n, $begin) = (0, time);
	while (time - $begin < $seconds) { answers($port) or die "no answer\n"; $n++ }
	printf "%.3f\n", 1e3 * (time - $begin) / $n;
}
elsif ($mode eq "echo") {
	my ($port, $seconds) = @a;
	my ($s, $n, $b) = (dial("127.0.0.1", $port), 0);
	syswrite $s, "e";
	my $begin = time;
	while (time - $begin < $seconds) { syswrite $s, "x"; sysread $s, $b, 1 or die "no echo\n"; $n++ }
	printf "%.3f\n", 1e3 * (time - $begin) / $n;
}
elsif ($mode eq "drain") {
	my ($n, $b, $begin) = (0, "", time);
	open my $out, "-|", @a or die "$!\n";
	while (my $r = sysread $out, $b, $big) { $n += $r }
	close $out && $n or die "@a[0 .. 1]: exit ", $? >> 8, ", $n bytes\n";
	printf "%.1f\n", $n / (time - $begin) / 1e6;
}
elsif ($mode eq "write") {
	my ($file, $mib) = @a;
	my $data = noise($big);
	open my $f, ">", $file or die "$file: $!\n";
	my $begin = time;
	(syswrite($f, $data) // 0) == $big or die "$file: $!\n" for 1 .. $mib;
	$f->sync or die "$file: $!\n";
	printf "%.1f\n", $mib * $big / (time - $begin) / 1e6;
}
elsif ($mode eq "read") {
	open my $f, "<", $a[0] or die "$a[0]: $!\n";
	my ($n, $b, $begin) = (0, "", time);
	while (my $r = sysread $f, $b, $big) { $n += $r }
	printf "%.1f\n", $n / (time - $begin) / 1e6;
}
elsif ($mode eq "syncs") {
	my ($file, $seconds) = @a;
	my $data = noise(4096);
	open my $f, ">", $file or die "$file: $!\n";
	my ($n, $begin) = (0, time);
	while (time - $begin < $seconds) { syswrite $f, $data; $f->sync or die "$!\n"; $n++ }
	printf "%.0f\n", $n / (time - $begin);
}
elsif ($mode eq "tree") {
	my ($root, $files, $size) = @a;
	my $data = noise($big);
	for my $i (0 .. $files - 1) {
		my $folder = "$root/part" . int($i / 50);
		mkdir $folder if $i % 50 == 0;
		open my $f, ">", "$folder/file$i" or die "$folder: $!\n";
		print $f substr($data, int rand($big - $size), $size);
	}
}
elsif ($mode eq "report") {
	my (@rows, %seen, %tools);
	for (split /\n/, $a[1]) { my @r = split /\|/; push @rows, \@r }
	open my $f, "<", $a[0] or die "$a[0]: $!\n";
	while (<$f>) { chomp; my (undef, $tool, $test, $value) = split /\t/; $tools{$tool} = 1; push @{$seen{$test}{$tool}}, $value }
	my @tools = grep { $tools{$_} } qw(vial colima engine);
	my %name = (vial => "Vial", colima => "Colima", engine => "Docker Engine");
	print "| Test | Unit |", (map { " $name{$_} |" } @tools), "\n|---|---|", "---|" x @tools, "\n";
	for my $row (@rows) {
		my ($test, $name, $unit) = @$row;
		$seen{$test} or next;
		print "| $name | $unit |";
		for (@tools) {
			my @all = @{$seen{$test}{$_} || []};
			my @v = sort { $a <=> $b } grep { $_ ne "fail" } @all;
			my $half = int(@v / 2);
			my $median = @v % 2 ? $v[$half] : @v ? ($v[$half - 1] + $v[$half]) / 2 : 0;
			my $bad = @all - @v;
			print !@all ? " |" : !@v ? " failed |" : sprintf " %.4g (%.4g to %.4g)%s |", $median, $v[0], $v[-1], $bad ? ", $bad failed" : "";
		}
		print "\n";
	}
}
else { die "unknown mode $mode\n" }
PERL
)
limit() { perl -e "$helper" limit "$@"; }
p() { limit 180 perl -e "$helper" "$@"; }
d() { limit 180 docker "$@"; }
try() { "$@" >> "$log" 2>&1 || true; }
now() { perl -MTime::HiRes=time -e 'printf "%.3f", time'; }
since() { perl -MTime::HiRes=time -e 'printf "%.3f\n", time - shift' "$1"; }

note() {
	printf '%s\t%s\t%s\t%s\n' "$(date +%s)" "$tool" "$1" "$2" >> "$results"
	printf '%-7s %-12s %s\n' "$tool" "$1" "$2"
}
measure() {
	local test=$1 value
	shift
	value=$("$@" 2>> "$log") && [ -n "$value" ] || value=fail
	note "$test" "$value"
	if [ "$value" = fail ]; then revive; fi
}
# A test can bring a machine down, and the tests after it need the machine.
revive() {
	if [ "$tool" = engine ] || [ -z "${up:-}" ] || limit 15 docker version > /dev/null 2>&1; then return; fi
	echo "$tool does not answer any more, so it starts again" | tee -a "$log"
	try machine kill bench
	try machine start bench
	try d start bench-serve
}

choose() {
	tool=$1 home=$dir/${2:-$1}
	mkdir -p "$home" "$share" "$DOCKER_CONFIG"
	case $tool in
		# Without this directory, Colima on Linux moves its files to .config.
		colima) mkdir -p "$home/.colima" ;;
		engine) export DOCKER_HOST=${BENCH_ENGINE:-unix:///var/run/docker.sock} ;;
	esac
}
command_for() {
	local private=(env -u DOCKER_CONFIG -u XDG_CACHE_HOME -u XDG_CONFIG_HOME -u XDG_DATA_HOME "HOME=$home")
	case $tool.$1 in
		# With a cache of its own, a first start downloads the Ubuntu image too, even where Vial is in use already.
		vial.new) command=(env "VIAL_NATIVE_HOME=$home" "XDG_CACHE_HOME=$home/_cache" "$vial" start "$2" --cpu $cpu --memory $memory --disk $disk --mount "$share") ;;
		vial.delete) command=(env "VIAL_NATIVE_HOME=$home" "$vial" delete "$2" --force) ;;
		vial.kill) command=(env "VIAL_NATIVE_HOME=$home" "$vial" stop "$2") ;;
		vial.kubectl) command=(env "VIAL_NATIVE_HOME=$home" "$vial" kubectl --profile "$2") ;;
		vial.*) command=(env "VIAL_NATIVE_HOME=$home" "$vial" "$1" "$2") ;;
		colima.new) command=("${private[@]}" "$colima" start "$2" --cpus $cpu --memory $memory --disk $disk --mount "$share:w") ;;
		colima.delete) command=("${private[@]}" "$colima" delete "$2" --force --data) ;;
		colima.kill) command=("${private[@]}" "$colima" stop "$2" --force) ;;
		colima.kubernetes) command=("${private[@]}" "$colima" kubernetes start --profile "$2") ;;
		colima.kubectl) command=(kubectl --kubeconfig "$home/.kube/config" --context "colima-$2") ;;
		colima.*) command=("${private[@]}" "$colima" "$1" "$2") ;;
	esac
}
machine() { command_for "$@"; limit 600 "${command[@]}" >> "$log" 2>&1 < /dev/null; }
timed() { command_for "$@"; p clock "${command[@]}"; }
point() {
	case $tool in
		vial) DOCKER_HOST=$(VIAL_NATIVE_HOME=$home "$vial" socket "$1") ;;
		colima) DOCKER_HOST=unix://$home/.colima/$1/docker.sock ;;
	esac
	export DOCKER_HOST
}
answered() { local i; for ((i = 0; i < 300; i++)); do "$@" > /dev/null 2>&1 && return; sleep 0.1; done; return 1; }
bring_up() {
	local begin
	begin=$(now)
	machine "$1" "$2" && point "$2" && answered docker version && since "$begin"
}
kubernetes() {
	local begin
	begin=$(now)
	machine kubernetes "$1" && command_for kubectl "$1" && answered "${command[@]}" wait --for=condition=Ready node --all --timeout=60s && since "$begin"
}

# Every process of a machine keeps the home directory that it started with.
owned() {
	if [ "$tool" = engine ]; then pgrep -f "^[^ ]*(dockerd|containerd) .*$dir"
	else grep -lszE "^(VIAL_NATIVE_)?HOME=$home\$" /proc/[0-9]*/environ | cut -d/ -f3; fi
}
# A machine shares its memory with the programs that serve its folders, so each page counts in parts.
held() { local pid; for pid in $(owned); do cat "/proc/$pid/smaps_rollup" 2> /dev/null || true; done | awk '/^Pss_(Anon|Shmem):/ { n += $2 } END { if (n) printf "%.0f\n", n / 1024 }'; }
burned() { local pid; for pid in $(owned); do sed 's/.*) //' "/proc/$pid/stat" 2> /dev/null || true; done | awk -v hz="$(getconf CLK_TCK)" '{ n += $12 + $13 + $14 + $15 } END { printf "%.2f\n", n / hz }'; }
idle() { local a; a=$(burned); sleep 60; awk -v a="$a" -v b="$(burned)" 'BEGIN { printf "%.2f\n", (b - a) / 60 * 100 }'; }

build_image() {
	mkdir -p "$dir/image"
	cat > "$dir/image/Dockerfile" <<-DOCKERFILE
		FROM $base
		RUN apt-get update && apt-get install -y --no-install-recommends git && rm -rf /var/lib/apt/lists/*
		WORKDIR /app
		COPY package.json .
		RUN npm install --cache /npm --no-audit --no-fund && rm -rf node_modules && chmod -R a+rwX /npm
		ENTRYPOINT []
	DOCKERFILE
	cat > "$dir/image/package.json" <<-'JSON'
		{ "private": true, "dependencies": { "eslint": "9.28.0", "express": "5.1.0", "react": "19.1.0", "react-dom": "19.1.0", "typescript": "5.8.3", "vite": "6.3.5", "webpack": "5.99.9" } }
	JSON
	docker build -t "$image" "$dir/image" >> "$log" 2>&1
	docker save -o "$dir/image.part" "$image"
	mv "$dir/image.part" "$dir/image.tar"
}
prepare() {
	if [ "$tool" != engine ]; then
		machine new bench
		point bench
	fi
	docker image inspect "$image" > /dev/null 2>&1 || if [ -e "$dir/image.tar" ]; then docker load -q -i "$dir/image.tar" >> "$log"; else build_image; fi
	if [ ! -e "$share/npm/package-lock.json" ]; then
		mkdir -p "$share/npm"
		docker run --rm "$image" tar -c package.json package-lock.json | tar -x -C "$share/npm"
	fi
	if [ ! -e "$share/git/.git/index" ]; then
		mkdir -p "$share/git"
		p tree "$share/git" 10000 2048
		git -C "$share/git" init -q
		git -C "$share/git" add -A
		git -C "$share/git" -c user.name=bench -c user.email=bench@example.invalid -c commit.gpgsign=false commit -qm files
	fi
	{
		date
		uname -srm
		docker version --format "$tool: client {{.Client.Version}}, server {{.Server.Version}}, guest {{.Server.KernelVersion}}"
		docker info --format 'storage {{.Driver}}, {{.NCPU}} processors, {{.MemTotal}} bytes of memory, {{.OperatingSystem}}'
		case $tool in vial) "$vial" --version ;; colima) "$colima" version ;; esac
		if [ "$tool" != engine ] && [ "$(uname)" = Linux ]; then "qemu-system-$(uname -m)" --version | awk 'NR == 1'; fi
	} >> "$dir/versions.txt" 2>&1
	if [ "$tool" != engine ]; then machine stop bench; touch "$home/ready"; fi
}

commands() {
	local times gateway=127.0.0.1 reach=()
	try d rm -f bench-serve bench-logs
	try d run --rm "$image" true
	measure run p clock docker run --rm "$image" true
	times=$(p publish $port docker run -d --name bench-serve -p "127.0.0.1:$port:5000" "$image" perl -e "$helper" serve 0.0.0.0 5000 2>> "$log") || times="fail fail"
	note detach "${times% *}"
	note answer "${times#* }"
	measure exec p clock docker exec bench-serve true
	measure port-in p in 127.0.0.1 $port 3
	measure port-out p out 127.0.0.1 $port 3
	measure visit p visit $port 3
	measure echo p echo $port 3
	if [ "$tool" = engine ]; then
		gateway=$(docker network inspect bridge --format '{{(index .IPAM.Config 0).Gateway}}')
		reach=(--add-host host.docker.internal:host-gateway)
	fi
	perl -e "$helper" serve "$gateway" $host_port &
	local server=$!
	disown
	measure fetch d run --rm ${reach[@]+"${reach[@]}"} "$image" perl -e "$helper" out host.docker.internal $host_port 3
	measure give d run --rm ${reach[@]+"${reach[@]}"} "$image" perl -e "$helper" in host.docker.internal $host_port 3
	try kill $server
	measure exec-out p drain docker exec bench-serve sh -c 'timeout 3 cat /dev/zero; true'
	try d run -d --name bench-logs "$image" perl -e 'print "x" x 99, "\n" for 1 .. 200000'
	try d wait bench-logs
	measure logs p drain docker logs bench-logs
	measure save p drain docker save "$image"
	measure disk-write d exec bench-serve perl -e "$helper" write /big 1024
	measure disk-sync d exec bench-serve perl -e "$helper" syncs /small 3
	try d rm -f bench-serve bench-logs
	try d image rm "$pulled"
	measure pull p clock docker pull -q "$pulled"
	try d image rm "$pulled"
	rm -rf -- "$dir/context"
	mkdir -p "$dir/context"
	p tree "$dir/context" 2000 25600
	printf 'FROM %s\nCOPY . /src\nRUN find /src -type f -exec cat {} + | sha256sum\nRUN cp -r /src /copy\nRUN rm -r /copy\n' "$image" > "$dir/context/Dockerfile"
	measure build p clock docker build --no-cache -q -t bench-built "$dir/context"
	try d image rm bench-built
}
folders() {
	local mine=(--rm --user "$(id -u):$(id -g)" -e HOME=/tmp -w /work) fresh
	fresh=$share/run-$(date +%s)
	mkdir "$fresh"
	cp "$share"/npm/*.json "$fresh"
	p write "$fresh/big" 512 >> "$log"
	measure share-read d run "${mine[@]}" -v "$fresh:/work" "$image" perl -e "$helper" read big
	measure share-write d run "${mine[@]}" -v "$fresh:/work" "$image" perl -e "$helper" write new 512
	measure npm d run "${mine[@]}" -v "$fresh:/work" "$image" perl -e "$helper" clock npm ci --offline --cache /npm --no-audit --no-fund
	rm -rf -- "$fresh"
	measure git d run "${mine[@]}" -v "$share/git:/work" "$image" sh -c 'git -c safe.directory=* status --porcelain && exec perl -e "$0" clock git -c safe.directory=* status --porcelain' "$helper"
}
rest() {
	sleep 30
	measure memory-used held
	measure idle idle
}
new_machine() {
	measure new bring_up new bench-new
	sleep 20
	measure memory-new held
	measure kubernetes kubernetes bench-new
	try machine stop bench-new
	try machine delete bench-new
}
round() {
	choose "$1"
	if [ "$tool" = engine ]; then commands; folders; rest; return; fi
	new_machine
	measure start bring_up start bench
	point bench
	up=yes
	measure again timed start bench
	commands
	folders
	rest
	up=
	measure stop timed stop bench
}
first() {
	choose "$1" "first-$1"
	measure first bring_up new first
	try machine stop first
	try machine delete first
	rm -rf -- "$dir/first-$1"
}

mode=${1:-}
[ $# -gt 0 ] && shift
case $mode in
	run)
		[ -d "$dir" ] || mkdir -p "$dir"
		for name in "$@"; do choose "$name"; [ -e "$home/ready" ] || prepare; done
		for ((r = 1; r <= runs; r++)); do for name in "$@"; do echo "== $name, run $r of $runs"; round "$name"; done; done ;;
	first) for ((r = 1; r <= runs; r++)); do for name in "$@"; do first "$name"; done; done ;;
	report) p report "$results" "$rows" ;;
	clean)
		for name in vial colima; do
			choose "$name"
			for m in bench bench-new; do machine stop "$m" || true; machine delete "$m" || true; done
			rm -rf -- "${dir:?}/$name"
		done
		choose engine
		try d image rm "$image"
		rm -rf -- "$home" "$share" "$dir/context" "$dir/image" "$dir/image.tar" ;;
	*) sed -n '2,14s/^# \{0,1\}//p' "$0" >&2; exit 2 ;;
esac
