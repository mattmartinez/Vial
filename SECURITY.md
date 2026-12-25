# Security

## Reporting a problem

[Report it privately on GitHub](https://github.com/mattmartinez/Vial/security/advisories/new). Only you and the maintainer can see the report. Please do not open a public issue for a security problem.

Leave container names, logs, and private paths out of the report unless they are needed to show the problem.

## What the checks cover

[Blood Security](https://github.com/mattmartinez/Vial/actions/workflows/blood-security.yml) runs [blood-scanner](https://github.com/hashgraph-online/blood-scanner) on the checkout. It looks for committed secrets, hidden text, and unpinned dependencies, and it lists new permissions in the workflow summary.

The check fails on every high or critical finding except `FFI_SELF`, `UNSAFE_CODE`, and four uses of `SHELL_WRAPPER`. The panel needs native calls and unsafe code for Wayland and AppKit, and the recorder needs one native call to read disk use. Every shell script in Vial goes through one of those four uses. The scripts run inside the guest machine, and their text is fixed. A fifth use fails the check, but a new script in one of the four does not. Review changes to all scripts even when the badge is green.

Blood is pre-alpha. Its [security policy](https://github.com/anomalyco/blood/blob/dev/.github/SECURITY.md) describes the limits of its ownership checks and cryptography.
