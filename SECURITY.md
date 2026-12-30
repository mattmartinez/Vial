# Security

## Reporting a problem

[Report it privately on GitHub](https://github.com/mattmartinez/Vial/security/advisories/new). Only you and the maintainer can see the report. Please do not open a public issue for a security problem.

Leave container names, logs, and private paths out of the report unless they are needed to show the problem.

## What the checks cover

[Blood Security](https://github.com/mattmartinez/Vial/actions/workflows/blood-security.yml) runs [blood-scanner](https://github.com/hashgraph-online/blood-scanner) on the checkout. It looks for committed secrets, hidden text, and unpinned dependencies, and it lists new permissions in the workflow summary.

The check fails on every high or critical finding except `FFI_SELF`, `UNSAFE_CODE`, and five uses of `SHELL_WRAPPER`. The panel uses native calls and unsafe code for Wayland and AppKit. Once a screen reader starts on Linux, every program on your accessibility bus can read the panel and use its buttons, as a person at the keyboard can. This ends when the panel quits. On macOS, a program needs the Accessibility permission for that. The guest agent uses `statvfs`, `fallocate`, `socket`, `bind`, `listen`, `getpeername`, `getsockopt`, `setsockopt`, `setns`, `recvfrom`, `sendto`, `posix_openpt`, `grantpt`, `unlockpt`, `dup2`, `ioctl`, and `write` for disk metrics, vsock listeners, connections from containers to the host and to other computers, lost name lookups, and guest pseudo-terminals. macOS drops the first name lookups of a machine that has just started. To find and repeat them, the agent reads the guest's network traffic for up to 10 seconds in each start on a Mac. With the first of them, it also sends three pings to `192.0.2.1`, an address that no computer has. They name other addresses of the machine's network as the sender, so that macOS looks up the way to the machine again.

The command line interface uses `socket`, `connect`, and `getsockopt` to reach guests over `AF_VSOCK` on Linux. On macOS, only the program that runs a machine can open such a connection. There, `vial` uses `socket`, `connect`, `recvmsg`, `setsockopt`, `fcntl`, `malloc`, `free`, and `memcpy` to take connections from `vial-machine`, `getpeername` to turn other computers away, `sysctlbyname` to see whether IP forwarding is on, `dup2` to read from `/dev/tty`, and `getrlimit` and `setrlimit` to open enough files. The background process of a machine also connects to other computers when the machine asks for it. So a machine reaches what any other program on the Mac reaches, also behind a VPN.

One background process also listens on port 8425 of `127.0.0.1` and serves the [web pages by name](README.md#open-web-pages-by-name) of all machines. It uses `recv` to see which host a request names. It hands a connection for another machine over to the background process of that machine with `sendmsg`, and that process takes it with `bind` and `recvmsg` through a socket in the machine's `0700` directory. Every user of your computer can open these pages and see the names of your machines and containers there. A request for any host except `localhost`, `127.0.0.1`, and names below `localhost` gets an error page. So a website cannot point a name of its own at this port and read what a container serves.

On Linux, `vial` also runs a file server for each shared directory, as a process of its own. The background process of the machine uses `memfd_create` to make the memory that the machine and its servers share, and `fcntl` to pass open files on to QEMU and the servers. A server makes the calls listed in `src/share/os.blood`, and it uses unsafe code to read requests in the machine's memory. A machine can name a file only by a number that it got from this server, or by a single name in a directory with such a number, and the server follows no link for it. So a machine cannot reach a file outside of the shared directory. A file that you move out of the directory stays within its reach until the machine stops using it.

`vial-machine` runs one machine on Apple's Virtualization framework. It is the only program with an entitlement, `com.apple.security.virtualization`.

Vial runs guest commands over an authenticated `AF_VSOCK` channel. Each virtual machine uses a 256-bit random token stored in a `0700` directory and `0600` seed files, and `vial-agent` accepts vsock peers only from host context identifier `2`. On macOS, `vial-machine` and the background process of the machine take requests for connections on `0600` sockets in the same directory. With `VIAL_ENGINE=lima`, every guest shell script goes through one of four `SHELL_WRAPPER` uses. The fifth one holds back the writes of a machine while `vial fork` copies its disk. All guest scripts have fixed text. A sixth `SHELL_WRAPPER` use fails the check, but editing an existing script does not. Review changes to all scripts even when the badge is green.

A copy that `vial fork` makes gets its own token, SSH host keys, and machine identity. Its disk holds every other secret of the source, such as passwords and registry logins. If the source runs Kubernetes, the two clusters trust the same keys.

Blood is pre-alpha. Its [security policy](https://github.com/anomalyco/blood/blob/dev/.github/SECURITY.md) describes the limits of its ownership checks and cryptography.
