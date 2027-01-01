# Vial

[![CI](https://github.com/mattmartinez/Vial/actions/workflows/ci.yml/badge.svg)](https://github.com/mattmartinez/Vial/actions/workflows/ci.yml)
[![Blood Security](https://github.com/mattmartinez/Vial/actions/workflows/blood-security.yml/badge.svg)](https://github.com/mattmartinez/Vial/actions/workflows/blood-security.yml)
[![Latest release](https://img.shields.io/github/v/release/mattmartinez/Vial?style=flat-square&label=release&color=2da44e)](https://github.com/mattmartinez/Vial/releases/latest)
[![Blood 0.0.28](https://img.shields.io/badge/Blood-0.0.28-fa2341?style=flat-square)](https://github.com/anomalyco/blood/releases/tag/v0.0.28)
[![MIT license](https://img.shields.io/badge/license-MIT-007ec6?style=flat-square)](LICENSE)

Run Docker in local Linux virtual machines on macOS and Linux. Vial manages profiles, reports guest usage, and routes Docker commands to the selected machine. Every part of Vial uses [Blood](https://github.com/anomalyco/blood), including the command line interface, runtime, guest agent, and panel. On Linux, Vial runs virtual machines directly on QEMU, `/dev/kvm`, and `AF_VSOCK`. On macOS, it runs them directly on Apple's Virtualization framework. Neither system needs Lima or OpenSSH.

## Serum

<p align="center">
  <img width="330" src="docs/serum.png" alt="Serum on Linux showing blood at different levels in two running profiles, a third profile asleep, and the three containers of a Compose project">
  <img width="330" src="docs/serum-macos.webp" alt="Serum on macOS as a menu bar popover with two running profiles, a stopped profile, and a Postgres container on port 5432">
</p>

Run `./vial ui` to open the panel and place the Vial flask in your top bar. Click the flask to show or hide the panel. The flask stays in the bar after you close the terminal or the panel. Right-click the flask to quit Vial without stopping your machines.

Each vial holds one profile. The blood level shows the share of memory in use. The blood sloshes harder as processor load rises. A red light marks a running machine. An empty ring marks one that is stopped or asleep. Select a vial to view processor, memory, disk usage, containers, and published ports. Each running container draws a stream of blood that speeds up with its processor use. Hover over a stream to see its exact numbers. Select an underlined port to open the container's page in your browser.

More than three profiles shrink into rows with running machines first. Hover over a small vial to see its full name and memory use. Use **+** to create a profile. Use **SSH** to open a guest shell in your terminal. Use the machine buttons to start, stop, or restart a profile. Use the button beside a container to start or stop it. The containers of a Docker Compose project stand together under its name, with one button for all of them.

Select the name of a container to read the last 300 lines of its log. While the container runs, new lines appear every two seconds. Scroll with the wheel, the arrow keys, `Page Up`, `Page Down`, `Home`, or `End`. Press `Escape` or select **Back** to return to your machines.

Select the underlined disk usage to see the images, volumes, and build cache of a machine, with the space that each one frees. A red light marks what a container uses. Everything else has a trash icon, which asks before it removes anything. A removed volume takes its data with it. An image that you built shares layers with the build cache, and that part comes back once both are gone.

<p align="center">
  <img width="330" src="docs/serum-log.webp" alt="The log of a web container in Serum, with a warning and an error between the requests">
  <img width="330" src="docs/serum-disk.webp" alt="The disk page in Serum with five images, two volumes, and the build cache of a profile, and a trash icon beside everything unused">
</p>

Press `Tab` to move through the panel in reading order. Press `Space` or `Enter` to use the highlighted item. Orca on Linux and VoiceOver on macOS can read every machine, number, container, button, and text field. They also speak the result of each command.

On Linux, the panel requires a Wayland desktop. The flask requires a bar that shows system tray icons. GNOME requires the AppIndicator extension. Without a tray, closing the window quits the panel. The panel logs to `~/.local/state/vial/panel.log` on Linux and to `~/Library/Logs/vial-panel.log` on macOS.

## Requirements

- **Linux** needs QEMU, `curl`, the Docker command line interface, and read and write access to `/dev/kvm` and `/dev/vhost-vsock`. On `aarch64`, it also needs the firmware `QEMU_EFI.fd` or `AAVMF_CODE.fd`, which Debian has in `qemu-efi-aarch64`. Prebuilt archives need glibc 2.36 or newer. Debian 12 meets this requirement, while Ubuntu 22.04 does not. The `x86_64` archive also needs a processor with AVX2.
- **macOS** needs version 15 or newer on Apple silicon, or version 15.5 or newer on an Intel Mac. It also needs the Docker command line interface.

Neither system needs a running host Docker daemon.

## Build from source

Install [Blood 0.0.28](https://github.com/anomalyco/blood/releases/tag/v0.0.28), a C toolchain, and the tools listed under Requirements. Blood 0.0.28 publishes official macOS builds for Apple silicon only. On Omarchy or Arch Linux, run `sudo pacman -S --needed base-devel qemu-base curl docker`. On macOS, install Xcode Command Line Tools and run `brew install docker`.

	git clone https://github.com/mattmartinez/Vial.git
	cd Vial
	export PATH="$HOME/.blood/bin:$PATH"
	tools/build.sh
	./vial doctor

`tools/build.sh` builds the command line interface, the guest agent, and the panel without any external toolkit or browser engine. On Linux, it writes `vial`, `vial-agent`, and `vial-panel`. On macOS, it writes `vial`, `vial-machine`, `vial-agent.tar`, and `panel/Vial.app`. Keep those outputs and the `panel` and `skills` directories beside `vial`.

To build only the command line, run `blood pkg fetch` and `blood build vial.main --release -o ./vial`. On Linux, also run `blood build agent.main --release -o ./vial-agent`.

## Install release v0.6.0

On Omarchy or Arch Linux, build the package from the [v0.6.0 release](https://github.com/mattmartinez/Vial/releases/tag/v0.6.0).

	sudo pacman -S --needed base-devel
	mkdir vial-pkg && cd vial-pkg
	curl -LO https://github.com/mattmartinez/Vial/releases/download/v0.6.0/PKGBUILD
	makepkg -si
	vial doctor

`makepkg` installs QEMU and the Docker command line interface, and it verifies the archive hash before installing. The package puts `vial` on your path, so drop `./` from the commands below.

On macOS, install the Docker command line interface, then download the archive with `curl`. Replace `arm64` with `x86_64` on an Intel Mac.

	brew install docker
	curl -LO https://github.com/mattmartinez/Vial/releases/download/v0.6.0/vial-v0.6.0-macos-arm64.tar.gz
	tar -xzf vial-v0.6.0-macos-arm64.tar.gz
	cd vial-v0.6.0-macos-arm64
	./vial doctor

Apple has not notarized Vial, so macOS blocks archives downloaded with a browser.

On other Linux distributions, install QEMU, `curl`, and the Docker command line interface. Extract `vial-v0.6.0-linux-x86_64.tar.gz` from the [v0.6.0 release](https://github.com/mattmartinez/Vial/releases/tag/v0.6.0), keep its files together, and run `./vial doctor`. On an ARM computer, use `vial-v0.6.0-linux-aarch64.tar.gz`. You can link `vial` into a directory on your path.

Version 0.1.0 ran Linux machines through Lima, and version 0.2.0 still did so on macOS. Newer versions do not list them. To reach an older machine, keep Lima installed and set `VIAL_ENGINE=lima`.

	VIAL_ENGINE=lima vial list

## Start a machine

	./vial start
	./vial docker run --rm hello-world
	./vial docker run -d --name api -p 127.0.0.1:8080:80 nginx:alpine
	./vial status
	./vial ui

The first start builds a base disk on your computer from an official Ubuntu image and Docker's signed package repository. Each new profile clones that disk with its own machine identity. Open [localhost:8080](http://127.0.0.1:8080). Vial forwards TCP and UDP ports. Containers reach your computer at `host.docker.internal`, including services that listen only on `127.0.0.1`. Run `./vial stop` to shut down the default machine and keep its disk. A machine keeps running after you close the terminal, and it shuts down when you log out.

On macOS, some things differ:

- Vial keeps its machines out of Time Machine, because each backup would copy whole disks.
- Machines reach the internet through IP forwarding on the Mac. Some VPN clients, such as the AWS VPN Client, turn it off until you disconnect. Meanwhile, Vial opens the connections of a machine itself. They work like those of any other program on the Mac, so they also reach what is behind the VPN. `ping` does not work, and connections that were open before break.
- Ports below 1024 work without root. macOS opens them on all network addresses, and Vial turns other computers away.
- On Apple silicon, containers also run images for `linux/amd64`. Rosetta translates their programs, so most of them take about twice as long as programs for `linux/arm64`. macOS 27 includes Rosetta for Linux. On macOS 15 and 26, run `softwareupdate --install-rosetta` once and restart the machine. To build such an image, install `docker-buildx`. Kubernetes runs one only after `docker pull --platform linux/amd64` has fetched it.
- macOS guards Desktop, Documents, Downloads, iCloud Drive, and other disks. If `vial`, its profiles, or a shared directory is in one of these places, or you share your whole home directory, the machine stays a part of the program that started it, because it needs that program's permission. T3 Code, for example, ends such a machine after the turn of the Claude agent that started it. This does not apply to a machine that starts at login.

## Work with profiles

Each profile has its own disk and Docker socket. A new profile gets 4 processor cores, a 60 GiB disk, and 8 GiB of memory, but at most half of your computer's memory. Pass resource flags to `vial start` to configure a new profile or resize a stopped one. Disks only grow. On Linux, a machine gives back the memory that its programs no longer use.

Vial reserves a little over 1% of each disk for the system so a machine still boots after a container fills the rest. Each new container keeps at most 30 MiB of logs by default. To change that limit, edit `/etc/docker/daemon.json` inside the machine and restart it. Vial keeps your changes to that file.

	./vial start build --cpu 2 --memory 4 --disk 30
	./vial docker --profile build ps
	./vial ssh build -- uname -a
	./vial list --json
	./vial restart build
	./vial stop build
	./vial start build --cpu 4 --memory 8
	./vial delete build --force

`vial delete` removes the machine with its images, containers, and volumes.

Vial shares no host directories by default. Pass `--mount` to share a writable directory at the same path inside the guest. Repeat `--mount` to share more directories. To replace the mount list, stop the machine and start it with the new flags. Pass `--mount none` to share nothing. `vial status` lists active mounts.

	./vial start dev --mount "$PWD"
	./vial docker --profile dev run --rm -v "$PWD:/work" alpine ls /work
	./vial stop dev
	./vial start dev --mount "$PWD" --mount /path/to/data

Programs in a container hear at once when a file in a shared directory changes on your computer, so tools that reload code need no polling. On Linux, this needs kernel 5.17 or newer. On macOS, a new file shows as a written one, and a deleted file shows as new attributes. Some tools follow a new directory only when they hear that somebody created it, so restart them after you add one on macOS. Uvicorn, Parcel, and `inotifywait` are such tools.

A Docker volume is the safest place for the data of a database. On Linux, files in a shared directory always belong to your user, so a container cannot change their owner. A database image that starts as root fails there. Run it as your user. On macOS, the same image works as root and fails with `--user`.

	./vial docker --profile dev run -d --user "$(id -u):$(id -g)" -v "$PWD/data:/var/lib/postgresql/data" -e POSTGRES_PASSWORD=example postgres:17-alpine

Run `./vial --help` for all commands. Vial stores profiles in `~/.local/share/vial/vms` or `$VIAL_NATIVE_HOME` and keeps the base disk at `_base/vialbase-1.img`.

## Open web pages by name

Two machines can publish the same port. Your browser reaches each container by its own name, always through port 8425 of your computer.

	./vial docker --profile dev run -d --name web -p 8080:80 nginx:alpine
	curl http://web.dev.localhost:8425

- `web.dev.localhost:8425` opens the container `web` in the machine `dev`. It also opens the Compose service `web`, if only one project in the machine has such a service.
- `web.shop.dev.localhost:8425` opens the service `web` of the Compose project `shop`.
- `9000.dev.localhost:8425` opens port 9000 of the machine, such as a Kubernetes service or the second port of a container.
- `dev.localhost:8425` lists the pages of a machine, and `localhost:8425` lists all machines.

`vial status` lists these addresses too. The container has to publish a port, and the number of that port does not matter. If it publishes several, the name leads to the one that most likely serves web pages. The names work for HTTP only, and other computers cannot use them. If another program already has port 8425, `vial doctor` says so.

## Copy a machine

`vial fork` copies a machine with its images, containers, and volumes. Give each coding agent a copy, and your own databases stay as they are.

	./vial fork dev agent-1 --mount /path/to/agent-1/project
	./vial docker --profile agent-1 ps
	./vial delete agent-1 --force

Vial comes with a skill that teaches coding agents to work this way. Link it once. Claude Code reads the first directory. Codex, opencode, and others read the second.

	mkdir -p ~/.claude/skills ~/.agents/skills
	ln -sfn "$(./vial skill)" ~/.claude/skills/vial
	ln -sfn "$(./vial skill)" ~/.agents/skills/vial

The source can keep running. It holds back disk writes for a fraction of a second, and then the copy starts the same containers in the same order. The copy starts as if its power had failed at that moment, so a database first repairs itself from its log. On Btrfs, APFS, and other file systems that share data between files, the copy uses disk space only for what changes later. On ext4, Vial copies the whole disk while the source works. If your disk is slow, writes in the source can take several seconds meanwhile.

A copy differs from its source in some ways:

- It has its own identity, SSH host keys, and token. A Kubernetes cluster in it also gets its own port and kubeconfig.
- It shares no directories. Pass `--mount` to share some. Containers that need a missing directory stay off.
- Ports that the source publishes on your computer stay with the source, even while the source is off. Open the copy's web pages [by name](#open-web-pages-by-name), such as `web.agent-1.localhost:8425`. To reach another service in the copy, use `vial docker --profile agent-1 exec`, or publish it under another port. New ports work as usual. Once you delete the source, the copy gets its ports.
- It holds every secret of the source, such as passwords and registry logins. A container that acts outside the machine, such as a worker that sends mail, now runs twice.

## Start a machine at login

	./vial autostart build
	./vial autostart build --off

The machine starts each time you log in. `vial status` reports when autostart is enabled. When you log out, the machine shuts down within your system's logout timeout. If the machine is already running, run `vial restart build` so the login service manages the current session. Stop the machine with `vial stop build` before running `--off`. On Linux, Vial registers a systemd user service. On macOS, it registers a launch agent.

## Let a machine sleep

	./vial stop dev
	./vial start dev --sleep 10
	./vial docker --profile dev ps

After 10 minutes without use, this machine shuts down and gives its memory back. The next `docker` command starts it again and waits for it. To keep the machine on, pass `--sleep off`, which is the default.

A machine stays awake for as long as one of these is true:

- A container runs, or Docker would start one again by itself. With the restart policy `always` or `on-failure`, a container can count even after you stop it.
- A program is connected to Docker. A tool that asks Docker for news every few seconds counts too.
- A command from `vial ssh` runs, or a program in the machine listens on a port.
- `apt` or `dpkg` is running.

`vial ssh`, `vial start`, and every other command that needs the machine wake it too. `vial status`, `vial list`, and the panel neither wake it nor keep it awake. Sleep is a normal shutdown, so the machine's `/tmp` is empty afterward. Cron jobs in the machine do not run while it sleeps.

## Run Kubernetes

	./vial kubernetes dev
	./vial kubectl --profile dev get nodes
	./vial kubernetes dev --off

Vial runs [k3s](https://k3s.io) inside the machine. It requires `kubectl` on your computer and 500 MiB of free guest memory.

Kubernetes shares the machine's Docker engine, so pods run local images built with `vial docker`. Tag local images with something other than `latest`, or Kubernetes pulls from a registry. `LoadBalancer` and `NodePort` services answer on `127.0.0.1`. On Linux, unprivileged users cannot bind ports below 1024. Give a `LoadBalancer` service port 1024 or higher, or open port 80 as `80.dev.localhost:8425`.

Vial leaves `~/.kube/config` untouched. For tools such as Helm, export the kubeconfig path shown by `vial status dev`.

	export KUBECONFIG="$HOME/.local/share/vial/vms/dev/kubeconfig.yaml"

`--off` stops Kubernetes and frees its memory. Run `vial kubernetes dev` again to restore your workloads.

## Inspect machine history

Every second, `vial-agent` writes processor, memory, disk, and per-container usage to the machine's own disk. The recording survives crashes so you can inspect it after the next start.

	./vial history build
	./vial history build --minutes 60
	./vial history build --json

`vial history` shows the last 10 minutes by default in your local time zone. It marks crashes, clean shutdowns, recording gaps, clock jumps, and out-of-memory kills.

`vial-agent` communicates over an authenticated `AF_VSOCK` channel. It handles metrics, history, Docker socket forwarding, port forwarding, and guest shells. On macOS, Vial sends `vial-agent.tar` and the guest links it at start. The agent stores container names and usage numbers, never commands, environment variables, or logs. It preallocates at most 64 MiB on disk so a full filesystem does not stop recording. `vial delete` removes the recording with the machine.

When the guest's kernel crashes, the machine starts again by itself. On an Intel Mac it sometimes hangs instead, and `vial restart <profile>` brings it back in about a minute. The kernel's last messages are in `~/.local/share/vial/vms/<profile>/serial.log`, and after the next `vial start` in `serial.log.old`.

## Use plain docker commands

Vial leaves your active Docker context untouched until you run `vial use`. After that, plain `docker` commands and tools that read the active Docker context target that machine.

	./vial use build
	docker ps

`vial use` prints the command to switch back. Deleting the active machine restores the default Docker context. To target a machine for one command without switching contexts, set `DOCKER_HOST`.

	DOCKER_HOST="$(./vial socket)" docker ps

## Development

Read [CONTRIBUTING.md](CONTRIBUTING.md) for the pre-push hook and Bandage checks. The command line tests cover the native engine without `limactl` or `ssh`, and the older Lima engine. Linux panel tests run against a fake desktop without a display.

	tools/check.sh
	tools/build.sh
	tools/test-cli.sh

Run `tools/package.sh` to build a release archive for your system, plus an Arch package when `makepkg` is present. Read [SECURITY.md](SECURITY.md) for the security scan and vulnerability reporting.

## License

[MIT](LICENSE). The panel bundles [Anton](panel/Anton-OFL.txt) and [OpenMono](panel/OpenMono-OFL.txt) under the SIL Open Font License.
