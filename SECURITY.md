# Security

## Reporting a problem

[Report it privately on GitHub](https://github.com/mattmartinez/Vial/security/advisories/new). Only you and the maintainer can see the report. Please do not open a public issue for a security problem.

Leave container names, logs, and private paths out of the report unless they are needed to show the problem.

## What the checks cover

[Blood Security](https://github.com/mattmartinez/Vial/actions/workflows/blood-security.yml) runs [blood-scanner](https://github.com/hashgraph-online/blood-scanner) on the checkout. It looks for committed secrets, hidden text, and unpinned dependencies, and it lists new permissions in the workflow summary.

The check fails on every high or critical finding except `FFI_SELF`, `UNSAFE_CODE`, and four uses of `SHELL_WRAPPER`. The panel uses native calls and unsafe code for Wayland and AppKit. The command line interface uses `socket`, `connect`, and `getsockopt` for Linux `AF_VSOCK` access under the native Linux engine. The guest agent uses `statvfs`, `fallocate`, `socket`, `bind`, `listen`, `getpeername`, `posix_openpt`, `grantpt`, `unlockpt`, `dup2`, `ioctl`, and `write` for disk metrics, vsock listeners, and guest pseudo-terminals.

On Linux, the native engine is the default and runs guest commands over an authenticated `AF_VSOCK` channel. Each virtual machine uses a 256-bit random token stored in a `0700` directory and `0600` seed files, and `vial-agent` accepts vsock peers only from host context identifier `2`. On macOS, or when `VIAL_ENGINE=lima` is set on Linux, every guest shell script goes through one of the four `SHELL_WRAPPER` uses. All guest scripts have fixed text. A fifth `SHELL_WRAPPER` use fails the check, but editing an existing script does not. Review changes to all scripts even when the badge is green.

Blood is pre-alpha. Its [security policy](https://github.com/anomalyco/blood/blob/dev/.github/SECURITY.md) describes the limits of its ownership checks and cryptography.
