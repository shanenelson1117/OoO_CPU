# A40: Booting Linux

**Phase:** 11 · **Depends on:** A39 · **Size:** L

## Build
- Buildroot: rv32 kernel with a minimal config, BusyBox initramfs, OpenSBI `fw_payload`, SBI console over HTIF.
- Boot on Spike first with the same DTB.
- Checkpoint restore from Spike to skip early boot, if runs take too long.

## Done when
- A BusyBox shell prompt on the RTL.
- An init script that runs a few commands and powers off, used as a pass/fail regression.
