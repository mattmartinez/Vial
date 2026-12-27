# Vial TODO

## Any time

- [ ] Make the panel work with screen readers, starting with VoiceOver on macOS.
- [ ] Support paste in the panel's text fields.
- [ ] Test the **SSH** button and a second display on macOS. The automatic tests cover neither.
- [ ] Notarize the macOS app, so that a copy from a browser opens.
- [ ] Submit `vial-vm-bin` to the Arch User Repository, and add a Homebrew formula.
- [ ] Build an archive for Linux on ARM.
- [ ] Build the Intel archive with an official Blood release, once Blood has one for Intel Macs.

## After v0.2.0

- [ ] Show images, volumes, and build cache in the panel, with the space that each one frees.
- [ ] Tell containers when a shared file changes on the computer, so that tools that reload code need no polling.
- [ ] Show containers a changed shared file at once on macOS. Today they can see an old or cut-off version for a few seconds.
- [ ] Run `amd64` images on Apple silicon through Rosetta.

## Speed

The goal is to beat Colima and Docker Desktop in every row, and to get as close to Docker Engine on Linux as a machine allows. A faster result must not cost saved data or isolation.

- [ ] Write one benchmark script that measures every row below on Vial, Colima, Docker Desktop, and Docker Engine. Use the same computer, processor cores, memory, and images. Run each test 10 times with nothing else running, then record the median and the versions.
- [ ] Publish all results, including the rows that Vial loses.
- [ ] Run the script before each release. Treat a row that gets more than 10% slower as a bug.

The numbers are first readings from one Linux computer on December 26, 2026. Other tests ran at the same time, so the script replaces them.

| What to measure | Vial on Linux | First thing to try |
|---|---|---|
| First start, with a new base disk | 86 s | Time each step, then run the downloads at the same time |
| Start of a new machine | 14 to 18 s | Remove unused devices and services from the boot |
| Start of a stopped machine | 11 to 15 s | Skip the initial RAM disk, which took 4 s of one boot |
| Stop of a machine | 2 to 4 s | Remove the snap service from the guest, which took 2 s of one stop |
| `docker run --rm` of a small image | Not measured | Try `crun` in place of `runc` |
| Published port answers after `docker run` | About 1 s | Hold Docker's reply until the port is open, instead of looking once a second |
| Data into and out of a published port | 62 MB/s in, 643 MB/s out | Find out why the way in is 10 times slower |
| Downloads from a container | Not measured | Replace QEMU's user network |
| Shared folder, large files | 91 MB/s read, 75 MB/s write | Replace 9p with virtiofs |
| Shared folder, `npm install` and `git status` | Not measured | Replace 9p with virtiofs |
| Container disk, with and without `fsync` | Not measured | Give the disk its own thread and `io_uring` |
| Image pull and image build | Not measured | Measure after the disk and network changes |
| Output of `docker exec`, `docker logs`, and `docker save` | Not measured | Raise the send buffer of the Docker socket, which is 8 KiB on macOS |
| Memory held by an idle machine | All that Linux ever used | Turn on QEMU's free page reporting |
| Processor use of an idle machine | Not measured | Lengthen the timers of the agent and the background process |
| `vial start` on a running machine | About 30 ms | Keep it there |
| Kubernetes ready on a new machine | 13 s | Download k3s while the machine starts |
| Panel, from click to first picture | Not measured | Time each step |

- [ ] Fill in the same table for an Intel Mac and an Apple silicon Mac.

## Calls to other libraries

All four programs are in Blood. On Linux they link only libc. On macOS, the panel and `vial-machine` also link Apple's frameworks. Blood's own library calls libc too, so a program without libc needs a change in Blood first.

Vial makes these calls itself:

- [ ] Replace `sendmsg`, `recvmsg`, `malloc`, and `free` in the Linux panel, and in `vial` and `vial-machine` on macOS. Blood's library cannot pass an open file to another program yet.
- [ ] Replace the calls for `AF_VSOCK`, for terminals in the guest, and for the limit on open files. Blood's library covers none of them yet.
- [ ] Replace `statvfs` and `fallocate` in the recorder. Blood's library covers neither yet.

The macOS panel calls AppKit, Foundation, CoreFoundation, CoreGraphics, IOSurface, QuartzCore, and the Objective-C runtime, and it copies its picture with `memcpy`. These calls stay, because macOS shows windows only through its own frameworks. `vial-machine` calls Virtualization, Foundation, and Grand Central Dispatch for the same reason, because macOS runs machines only that way.

## Next

- [ ] Remove `src/lima/engine.blood` in a release or two, when nobody needs an older machine from Lima any more.
