# Vial

[![CI](https://github.com/mattmartinez/Vial/actions/workflows/ci.yml/badge.svg)](https://github.com/mattmartinez/Vial/actions/workflows/ci.yml)
[![Blood Security](https://github.com/mattmartinez/Vial/actions/workflows/blood-security.yml/badge.svg)](https://github.com/mattmartinez/Vial/actions/workflows/blood-security.yml)
[![Latest release](https://img.shields.io/github/v/release/mattmartinez/Vial?style=flat-square&label=release&color=2da44e)](https://github.com/mattmartinez/Vial/releases/latest)
[![Blood 0.0.22](https://img.shields.io/badge/Blood-0.0.22-fa2341?style=flat-square)](https://github.com/anomalyco/blood/releases/tag/v0.0.22)
[![MIT license](https://img.shields.io/badge/license-MIT-007ec6?style=flat-square)](LICENSE)

Run Docker in local Linux virtual machines on macOS and Linux. Vial manages profiles, reports guest usage, and routes Docker commands to the selected machine. The command line, the runtime, the guest agent, and the panel are written in [Blood](https://github.com/anomalyco/blood). Linux runs Vial's native virtual machine engine directly on QEMU, KVM, and `AF_VSOCK` with no Lima or OpenSSH required. macOS currently boots guests through [Lima](https://github.com/lima-vm/lima).

## Serum

<p align="center">
  <img width="330" src="docs/serum.png" alt="Serum on Linux showing blood at different levels in two running profiles, a stopped profile, and an nginx container on port 18082">
  <img width="330" src="docs/serum-macos.webp" alt="Serum on macOS as a menu bar popover with two running profiles, a stopped profile, and a Postgres container on port 5432">
</p>

Run `./vial ui` to open the panel and put the Vial flask in the bar at the top of your screen. Click the flask to show or hide the panel. The flask stays after you close the terminal or the panel.

Each vial holds one profile. The blood level shows the share of allocated memory in use, and the blood sloshes harder as CPU load rises. A red light means the machine is running, and an empty ring means it is stopped. Pick a vial to see CPU, memory, disk usage, containers, and published ports. Each running container has a stream of blood that speeds up with its CPU use. Hover over the stream to see the numbers.

With more than three profiles, the vials shrink into rows, and running machines come first. Hover over a small vial to see its full name and memory use.

Use **+** to create a profile. **SSH** opens a guest shell in your terminal. Start, stop, or restart the machine, or use the button beside a container to control just that service.

Right-click the flask to quit Vial. The machines keep running.

On Linux, the panel needs a Wayland desktop, and the flask needs a bar that shows tray icons. GNOME needs the AppIndicator extension. Without a tray, closing the window quits the panel.

The panel writes its log to `~/.local/state/vial/panel.log` on Linux and to `~/Library/Logs/vial-panel.log` on macOS.

## Requirements

- **Linux** needs an x86_64 processor with AVX2, access to `/dev/kvm` and `/dev/vhost-vsock`, QEMU, `curl`, the Docker command line interface, and glibc 2.36 or newer. Debian 12 is new enough, and Ubuntu 22.04 is not.
- **macOS** needs version 15 or newer on Apple silicon, and version 15.5 or newer on an Intel Mac.

## Install on Omarchy or Arch Linux

Install QEMU, `curl`, and the Docker command line interface from the official repositories, then build and install the Vial package.

	sudo pacman -S --needed base-devel qemu-base curl docker
	mkdir vial-pkg && cd vial-pkg
	curl -LO https://github.com/mattmartinez/Vial/releases/latest/download/PKGBUILD
	makepkg -si
	vial doctor

`makepkg` checks the release archive against its hash before it installs anything. The package puts `vial` on your path, so leave out the `./` in the examples below.

## Install on macOS

This example is for Apple silicon. On an Intel Mac, replace `arm64` with `x86_64`.

	brew install lima docker
	curl -LO https://github.com/mattmartinez/Vial/releases/download/v0.1.0/vial-v0.1.0-macos-arm64.tar.gz
	tar -xzf vial-v0.1.0-macos-arm64.tar.gz
	cd vial-v0.1.0-macos-arm64
	./vial doctor

Download the archive with `curl`. Apple has not notarized Vial, so macOS blocks a copy that you download with a browser.

## Install on other Linux distributions

Install QEMU, `curl`, and the Docker command line interface, and make sure your user can access `/dev/kvm` and `/dev/vhost-vsock`. Download the archive from the [latest release](https://github.com/mattmartinez/Vial/releases/latest), extract it, and run `./vial doctor`.

Keep the files of an archive together. You can link `vial` into a folder on your path.

## Build

Install [Blood 0.0.22](https://github.com/anomalyco/blood/releases/tag/v0.0.22), a C toolchain, and the Docker command line interface. The host needs no running Docker daemon.

- **Linux** requires QEMU, `curl`, and access to `/dev/kvm` and `/dev/vhost-vsock`.
- **macOS on Apple silicon** requires Xcode Command Line Tools, Lima 2.2 or newer, and OpenSSH. Install Lima and the Docker command line interface with `brew install lima docker`.

Build both the command line and the panel. The panel needs no toolkit or browser engine.

	git clone https://github.com/mattmartinez/Vial.git
	cd Vial
	export PATH="$HOME/.blood/bin:$PATH"
	tools/build.sh
	./vial doctor

Keep the `panel` directory beside the executable. `tools/build.sh` also builds the recorder, as `vial-agent` on Linux and as `vial-agent.tar` on macOS. On Linux, it builds the panel as `vial-panel`. Keep these beside the executable too. For the command line alone, run `blood pkg fetch` and then `blood build vial.main --release -o ./vial`.

## Start a machine

	./vial start
	./vial docker run --rm hello-world
	./vial docker run -d --name api -p 127.0.0.1:8080:80 nginx:alpine
	./vial status
	./vial ui

The first start builds a base disk on your computer. It downloads the official Ubuntu image, then installs Docker from Docker's signed package repository. Each new profile clones that disk and gets its own SSH host keys. Once port forwarding starts, open [localhost:8080](http://127.0.0.1:8080). Run `./vial stop` to shut down the default machine and keep its disk.

## Work with profiles

Each profile has a separate disk and Docker socket. The default profile gets 4 CPUs, 8 GiB of memory, and a 60 GiB disk. Set resources when you create a profile. Later starts reuse its configuration. To change a stopped profile, pass new options to `vial start`. Disks only grow. Vial holds back 128 MiB of each disk for the system, so a machine can start again after a container fills the rest. Docker's logs can use that space too, so each new container keeps at most the newest 30 MB of its log. To change that limit, edit `/etc/docker/daemon.json` in the machine, then restart the machine. Vial never overwrites that file.

	./vial start build --cpu 2 --memory 4 --disk 30
	./vial docker --profile build ps
	./vial ssh build -- uname -a
	./vial list --json
	./vial restart build
	./vial stop build
	./vial start build --cpu 4 --memory 8
	./vial delete build --force

`vial delete` removes the machine with its images, containers, and volumes.

Vial shares no host directories by default. For bind mounts, share only the directories that a project needs. The guest can write to each one at the same path.

	./vial start dev --mount "$PWD"
	./vial docker --profile dev run --rm -v "$PWD:/work" alpine ls /work

Repeat `--mount` to share more than one directory. To change the list, stop the machine and start it with the new list, which replaces the old one. `--mount none` shares nothing. `vial status` shows what a machine shares.

	./vial stop dev
	./vial start dev --mount "$PWD" --mount /path/to/data

Run `./vial --help` for all commands. On Linux, Vial stores native profiles in `~/.local/share/vial/vms` (or `$VIAL_NATIVE_HOME`) and keeps its base disk in `_base/vialbase-1.img`. Set `VIAL_ENGINE=lima` on Linux if you want to reach older Lima instances. On macOS, Vial discovers Lima instances named `vial-<profile>` and keeps its base disk in `vialbase-1`.

## Start a machine at login

	./vial autostart build
	./vial autostart build --off

The machine starts each time you log in, and `vial status` says so. When you log out, it shuts down. Your system limits the time for that. If the machine is already running, run `vial restart build` so the login service manages the current session. Stop the machine with `vial stop build` before turning autostart off. Vial registers a systemd user service on Linux, and Lima registers a launch agent on macOS.

## Run Kubernetes

	./vial kubernetes dev
	./vial kubectl --profile dev get nodes
	./vial kubernetes dev --off

This sets up [k3s](https://k3s.io), a small Kubernetes, inside the machine. It needs `kubectl` on your computer and about 500 MiB of the machine's memory.

Kubernetes uses the machine's Docker, so your pods can run an image right after you build it with `vial docker`. Give the image a tag other than `latest`, or Kubernetes looks for it in a registry. Services of type `LoadBalancer` and `NodePort` answer on `127.0.0.1`. On Linux, unprivileged users cannot bind ports below 1024, so use port 1024 or higher for `LoadBalancer` services.

Vial does not change `~/.kube/config`. For other tools such as Helm, use the kubeconfig file that `vial status dev` shows.

	export KUBECONFIG="$HOME/.local/share/vial/vms/dev/kubeconfig.yaml"

On macOS, `vial status dev` points to `$HOME/.lima/vial-dev/kubeconfig.yaml`.

`--off` stops Kubernetes and frees its memory. The next `vial kubernetes dev` brings back everything that ran in it.

## See what a machine recorded

Each machine keeps a recording of itself, like the black box in an aircraft. Every second, `vial-agent` saves CPU, memory, disk, and per-container use to the machine's own disk. The recording survives a crash. Start the machine again and read it back.

	./vial history build
	./vial history build --minutes 60
	./vial history build --json

`vial history` shows the last 10 minutes of readings unless you pass `--minutes`. It marks crashes, clean shutdowns, gaps, clock jumps, and the moment Linux kills a process because memory ran out. Times are in your local time zone.

On Linux, `vial-agent` runs inside each guest over an authenticated `AF_VSOCK` channel and handles metrics, history, Docker socket forwarding, TCP port forwarding, and guest shells. It keeps container names and numbers, but no commands, environment variables, or logs. The recorder sets its disk space aside in advance, so a full disk does not stop it. A recording uses at most 64 MiB, and `vial delete` removes it. On macOS, Vial sends the compiled object archive and the guest links it in under a second at each start.

## Use plain docker commands

Vial leaves your active Docker context alone until you run `vial use`. After that, plain `docker` commands and tools that follow the Docker context reach that machine.

	./vial use build
	docker ps

`vial use` prints the command that switches back. Deleting the machine in use returns Docker to its default context. To reach a machine without switching, use its socket for one command.

	DOCKER_HOST="$(./vial socket)" docker ps

## Development

See [CONTRIBUTING.md](CONTRIBUTING.md) for the pre-push hook and Bandage checks. The command line integration tests cover both the default native Linux engine (without `limactl` or `ssh`) and the Lima backend used on macOS. The tests for the Linux panel run against a stand-in for the desktop and need no display.

	tools/check.sh
	tools/build.sh
	tools/test-cli.sh

Run `tools/package.sh` to build the release archive for your system. On Arch Linux, it also builds the package. [SECURITY.md](SECURITY.md) explains the security scan and how to report a problem.

## License

[MIT](LICENSE). The panel includes [Anton](panel/Anton-OFL.txt) and [OpenMono](panel/OpenMono-OFL.txt) under the SIL Open Font License.
