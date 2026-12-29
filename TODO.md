# Vial TODO

## Any time

- [ ] Make the panel work with screen readers, starting with VoiceOver on macOS.
- [ ] Support paste in the panel's text fields.
- [ ] Test a second display on macOS. The automatic tests do not cover it.
- [ ] Notarize the macOS app, so that a copy from a browser opens.
- [ ] Submit `vial-vm-bin` to the Arch User Repository.
- [ ] Add a Homebrew formula in a tap of our own. Homebrew already has a keyboard tool named `vial`.
- [ ] Build an archive for Linux on ARM.
- [ ] Build the Intel archive with an official Blood release, once Blood has one for Intel Macs.

## After v0.4.0

- [ ] Copy a whole machine with `vial fork dev agent-1`, so that each coding agent gets its own containers and databases. Give each copy its own identity, and let it use its own project folder.
- [ ] Ship a skill file that teaches coding agents to use these copies.
- [ ] Let a machine sleep when no container runs, and wake it with the next `docker` command. A sleeping machine uses no memory.
- [ ] Show container logs in the panel, and group containers by Compose project.
- [ ] Open web containers by names such as `web.dev.localhost`, so that two machines can publish the same port.
- [ ] Show images, volumes, and build cache in the panel, with the space that each one frees.
- [ ] Tell containers when a shared file changes on the computer, so that tools that reload code need no polling.
- [ ] Show containers a changed shared file at once on macOS. Today they can see an old or cut-off version for a few seconds.
- [ ] Run `amd64` images on Apple silicon through Rosetta.

## Speed

The goal is to beat Colima and Docker Desktop in every row, and to get as close to Docker Engine on Linux as a machine allows. A faster result must not cost saved data or isolation.

- [ ] Run `tools/bench.sh` before each release. Treat a row that gets more than 10% slower as a bug.

The numbers are medians of 10 runs on one Linux computer on December 27, 2026. It has a Ryzen 7 5800X3D and an NVMe disk. Vial 0.3.0 and Colima 0.10.3 each had 4 processors, 8 GiB of memory, and default settings for everything else. Colima's machine crashes with QEMU 11.1.3, so both ran with 11.2.0. Docker Engine 29.10.1 ran on 4 cores of the computer itself, without a machine. Docker Desktop is missing, because its agreement forbids its use for work on a competing product. Vial's numbers for shared folders, starts, stops, and new machines are from December 28, with the code of version 0.4.0.

The rows where Vial is furthest behind Colima come first.

| What to measure | Vial | Colima | Docker Engine | First thing to try |
|---|---|---|---|---|
| Published port answers after `docker run -d` | 0.02 to 1.0 s | 0.02 s | 0.01 s | Let the agent report a new port at once, instead of looking once a second |
| Data from a container to the computer | 197 MB/s | 324 MB/s | 5,922 MB/s | Replace QEMU's user network |
| Processor use of an idle machine | 2.8% of a core | 1.8% of a core |  | Lengthen the timers of the agent and the background process |
| First start, with every download | 42 s | 36 s |  | Time each step, then run the downloads at the same time |
| `docker run -d` with a published port | 0.20 s | 0.18 s | 0.17 s | Try `crun` in place of `runc` |
| `docker exec` | 57 ms | 52 ms | 54 ms | Time each step |
| New connection to a published port | 0.93 ms | 0.85 ms | 0.50 ms | Keep some connections to the guest open in advance |
| `docker run --rm` of a small image | 0.27 s | 0.25 s | 0.24 s | Try `crun` in place of `runc` |
| Output of `docker logs` | 28 MB/s | 27 MB/s | 39 MB/s | Keep it there, because Docker itself sets most of the limit |
| Memory of a new idle machine | 1.07 GiB | 1.11 GiB |  | Turn on QEMU's free page reporting |
| Container disk, 4 KiB writes with `fsync` | 575 per s | 534 per s | 1,062 per s | Give the disk its own thread and `io_uring` |
| Image build with 2,000 changed files | 3.8 s | 4.1 s | 4.1 s | Keep it there |
| Image pull, 160 MB | 4.3 s | 4.7 s | 4.8 s | Keep it there |
| Memory of an idle machine after all tests | 2.8 GiB | 3.4 GiB |  | Turn on QEMU's free page reporting |
| Output of `docker save` | 92 MB/s | 77 MB/s | 103 MB/s | Keep it there, because Docker itself sets most of the limit |
| Container disk, large file with one `fsync` | 1,257 MB/s | 913 MB/s | 1,705 MB/s | Give the disk its own thread and `io_uring` |
| Shared folder, `git status` with 10,000 files | 0.07 s | 0.10 s | 0.01 s | Time each step |
| Stop of a machine | 1.2 s | 2.0 s |  | Remove the snap service from the guest |
| Start of a running machine | 33 ms | 55 ms |  | Keep it there |
| Kubernetes ready on a new machine | 9.1 s | 16 s |  | Download k3s while the machine starts |
| Round trip on an open connection | 0.13 ms | 0.25 ms | 0.03 ms | Time each step |
| Shared folder, `npm ci` | 1.9 s | 4.5 s | 1.2 s | Keep it there |
| Start of a stopped machine | 3.8 s | 12 s |  | Save the machine with its running programs on stop, and continue it on start |
| Output of `docker exec` | 1,360 MB/s | 353 MB/s | 1,623 MB/s | Copy in pieces of more than 64 KiB, and raise the send buffer of the Docker socket on macOS from 8 KiB |
| Data from the computer to a container | 817 MB/s | 196 MB/s | 6,147 MB/s | Replace QEMU's user network |
| Start of a new machine | 6.0 s | 30 s |  | Set up a new machine without cloud-init |
| Shared folder, write of a large file | 1,655 MB/s | 315 MB/s | 1,713 MB/s | Keep it there |
| Data out of a published port | 2,075 MB/s | 380 MB/s | 4,225 MB/s | Copy in pieces of more than 64 KiB |
| Data into a published port | 1,279 MB/s | 189 MB/s | 5,537 MB/s | Copy in pieces of more than 64 KiB |
| Shared folder, read of a large file | 2,505 MB/s | 173 MB/s | 3,594 MB/s | Keep it there |
| Panel, from a click to the first picture | 5 ms |  |  | Keep it there |

- [ ] Fill in the same table for an Intel Mac and an Apple silicon Mac.

## Calls to other libraries

All four programs are in Blood. On Linux they link only libc. On macOS, the panel and `vial-machine` also link Apple's frameworks. Blood's own library calls libc too, so a program without libc needs a change in Blood first.

Vial makes these calls itself:

- [ ] Replace `sendmsg`, `recvmsg`, `malloc`, and `free` in the Linux panel, and in `vial` and `vial-machine` on macOS. Blood's library cannot pass an open file to another program yet.
- [ ] Replace the calls for `AF_VSOCK`, for terminals in the guest, and for the limit on open files. Blood's library covers none of them yet.
- [ ] Replace `statvfs` and `fallocate` in the recorder. Blood's library covers neither yet.
- [ ] Replace the calls of the file server for shared folders on Linux. Blood's library covers only some of them yet, and it cannot share memory with another program.

The macOS panel calls AppKit, Foundation, CoreFoundation, CoreGraphics, IOSurface, QuartzCore, and the Objective-C runtime, and it copies its picture with `memcpy`. These calls stay, because macOS shows windows only through its own frameworks. `vial-machine` calls Virtualization, Foundation, and Grand Central Dispatch for the same reason, because macOS runs machines only that way.

## Next

- [ ] Remove `src/lima/engine.blood` in a release or two, when nobody needs an older machine from Lima any more.
