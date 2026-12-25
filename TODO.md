# Vial TODO

## Next

- [ ] Run heavy containers on Linux, an Apple silicon Mac, and an Intel Mac, and check what `vial history` records.
- [ ] Share more than one folder with a machine.
- [ ] Start machines at login.
- [ ] Run Kubernetes in a machine.

## Any time

- [ ] Make the panel work with screen readers, starting with VoiceOver on macOS.
- [ ] Support paste in the panel's text fields.
- [ ] Test the **SSH** button and a second display on macOS. The automatic tests cover neither.
- [ ] Notarize the macOS app, so that a copy from a browser opens.
- [ ] Submit `vial-vm-bin` to the Arch User Repository, and add a Homebrew formula.
- [ ] Build an archive for Linux on ARM.
- [ ] Build the Intel archive with an official Blood release, once Blood has one for Intel Macs.

## Calls to other libraries

All three programs are in Blood. On Linux they link only libc, and the macOS panel also links Apple's frameworks. Blood's own library calls libc too, so a program without libc needs a change in Blood first.

Vial makes these calls itself:

- [ ] Replace `mmap`, `munmap`, `memcpy`, `memfd_create`, `ftruncate`, `lseek`, and `close` in the Linux panel with file calls from Blood's library.
- [ ] Replace `sendmsg`, `recvmsg`, `malloc`, and `free` in the Linux panel. Blood's library cannot pass an open file to another program yet.
- [ ] Replace `statvfs` and `fallocate` in the recorder. Blood's library covers neither yet.

The macOS panel calls AppKit, Foundation, CoreFoundation, CoreGraphics, IOSurface, QuartzCore, and the Objective-C runtime, and it copies its picture with `memcpy`. These calls stay, because macOS shows windows only through its own frameworks.

## Someday

- [ ] Run machines without Lima. `engine.blood` already holds every call to it.
