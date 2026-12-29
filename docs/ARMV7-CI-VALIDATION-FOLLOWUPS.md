# 🌈 ARMv7 CI validation hardening and follow-up register

## 🌈 Purpose and status

This document records the static-validation work that should accompany the
ARMv7 userspace, kernel and loader integration. It separates confirmed
contracts from coverage improvements. The audit found no demonstrated
contradiction between the current kernel linker layout and the loader's
high-half mapping design. The recommendations below are therefore
**verification and regression-coverage work**, not a claim that a boot defect
has already been found.

Keep three acceptance environments distinct:

- Generic ARMv7 on QEMU `virt`, including PCI VirtIO-GPU 2D and XHCI input.
- Allwinner H3-family emulation on QEMU `orangepi-pc`, with only the devices
  that QEMU actually models.
- A physical Orange Pi One, with its real display, USB host controllers,
  storage wiring, clocks, PHYs and board revision.

A passing result in one environment must not be reported as proof for another.

## 🌈 Static ELF validation matrix

The existence of a non-empty ELF after compilation is not a sufficient
pre-boot contract. Before either QEMU guest is launched, inspect each central
artifact independently.

| Artifact | Existing minimum evidence | Required static reinforcement |
|---|---|---|
| ARMv7 kernel | Build completes and ELF exists | ELF32, little-endian ARM, expected executable type, entry inside an executable PT_LOAD, every PT_LOAD range and alignment, segment permissions, and ARM attributes |
| Production QEMU loader | Build completes; later QEMU runtime exercises it | Inspect its own ELF header, entry and PT_LOAD table before QEMU, independently of the kernel ELF |
| Production H3 loader | ELF32 and ARM header check | Also validate entry, PT_LOAD ranges, file/memory sizes, alignment, overlap, permissions and ARM attributes |
| Userspace toolchain and process artifacts | Target compiler and ABI probes | Preserve `readelf -A` output for Relibc, CRT objects, compiler runtime, core libraries and representative executables; verify the attributes against the ABI expected for that artifact class |

For all three executable ELFs, capture at least:

```sh
readelf -h ARTIFACT
readelf -lW ARTIFACT
readelf -A ARTIFACT
```

The automated contract should verify:

1. ELF32, little-endian, ARM machine, supported ELF version and the expected
   executable type for that artifact.
2. A non-empty program-header table and at least one PT_LOAD segment.
3. The entry point is inside a PT_LOAD segment carrying PF_X. A non-zero
   entry alone is not enough.
4. Every segment has a valid file range, `p_filesz <= p_memsz`, valid
   power-of-two alignment and congruent file/virtual offsets.
5. Page-rounded physical load ranges and virtual ranges fit their respective
   board/kernel windows and do not overlap.
6. PF_R/PF_W/PF_X are recorded for every PT_LOAD. The resulting page-table
   permissions must match the segment contract. Review any writable and
   executable combination explicitly rather than silently normalizing it.
7. The loader's physical destination and the kernel's virtual address retain
   the exact PT_LOAD offset. Do not replace the ELF mapping with a guessed
   single base address.

Keep the generated header, program-header and attribute reports as CI
artifacts for the kernel, QEMU loader and H3 loader. A static readelf report
does not replace the runtime boot test; it makes failures diagnosable before
the first instruction is attempted.

## 🌈 High-half and LPAE contract

The paired kernel linker script defines:

- `KERNEL_OFFSET = 0xF0000000`;
- `ENTRY(kstart)`;
- a header area before the first loadable page;
- the first page-rounded PT_LOAD at `0xF0001000`, not at
  `0xF0000000`.

The ELF header page is not a PT_LOAD. The bootloader's contiguous physical
kernel buffer must correspond to the first page-rounded PT_LOAD virtual
address. Mapping that buffer at `KERNEL_OFFSET` without accounting for the
header page would shift the image by one page.

The shared translation regime is also an explicit contract:

- AArch32 virtual addresses with LPAE long descriptors;
- `TTBCR.EAE = 1` and `TTBCR.T0SZ = 0`;
- `PHYS_OFFSET = 0x80000000` for the physical direct-map alias;
- `MAIR0 = 0x004404FF`: Attr0 Normal WB/WA, Attr1 Device-nGnRE,
  Attr2 Normal non-cacheable.

The direct-map expression `VA = PA + 0x80000000` is valid only for physical
addresses inside the supported direct-map window. It is not a replacement
for the kernel image's high-half PT_LOAD mapping.

The static check should compare each kernel PT_LOAD's VMA, physical/load
address, page-rounded span and flags with the mapping plan. At minimum, verify
that the entry is executable, text is executable, data is not executable,
and write permissions are not accidentally broadened. Keep the loader's
actual page-table construction and the kernel's linker output as the two
sides of this test.

The current source review found no obvious contradiction in this contract.
The gap is that the workflow should preserve and mechanically compare the
actual ELF program headers and the resulting permission plan on every build.

## 🌈 CLI rootfs: validate the effective service graph

The CLI image checks should go beyond confirming that `ion`, `kibi`,
`ls` and `login` exist and that desktop binaries are absent.

Inspect the final installed rootfs and its effective Init unit graph:

- Confirm the framebuffer console provider and `fbcond` are selected for the
  target profile.
- Confirm `inputd`, the selected input provider, PTY service, getty/login and
  the Ion login command are present and connected through their actual unit
  dependencies.
- Confirm the CLI profile does not start Orbital, OrbTerm, OrbUtils, Launcher
  or an Orbital login session.
- Evaluate the merged unit graph after profile inheritance and package
  installation. Do not infer the final graph from isolated TOML files.
- Verify ordering and strong/weak dependency semantics, not only that a
  dependency string appears in a source file.

The runtime acceptance should still demonstrate a real authenticated shell,
a command, editor save and file readback, with framebuffer captures from the
actual console/editor.

## 🌈 Graphical InitFS: validate execution order, not just files

For the opt-in QEMU graphics lane, validate the generated InitFS graph and
the observed startup sequence:

1. PCI enumeration discovers VirtIO-GPU `1AF4:1050`.
2. The PCI spawner matches and starts the packaged `virtio-gpud`.
3. The graphics scheme and input/VT path become ready.
4. The drawbench oneshot submits its deterministic 720x576 pattern.
5. The test captures and validates the pattern before the rootfs transition.
6. The rootfs storage readiness barrier completes before the RedoxFS UUID
   scan and mount.
7. Only then does the selected rootfs session start.

The Base snapshot actually pinned by the ARMv7 recipe is
`7ab2c17812bbe4c19b014e8219da4afd1e577e30`. Its Makefile contains the
conditional opt-in smoke service, PCI storage wait and required ordering used
by the generic QEMU lane. The earlier `d084ea2191c8e5c6ec54634772a37bd61d066494`
string in the display document referred to a different Base snapshot. This
was a documentation mismatch, not a functional failure in the pinned
Makefile. Keep the hash in the recipe, test and documentation synchronized.

A source-file check is useful as a fast guard, but it is not proof of
execution order. The CI should inspect the effective Init graph or Init's
resolved unit state and require serial markers proving the sequence above.

## 🌈 Login synchronization improvement

The CLI QEMU runner already waits for the rootfs switchroot marker before it
sends keyboard input. That proves the filesystem transition, **not** that
getty is displaying its login prompt or that login has authenticated the
user.

The current retry loop still sends a username, submits an empty password
after fixed delays, and probes for a shell by attempting a command. Improve
the harness with explicit, bounded synchronization markers:

1. Emit or expose a stable marker when getty is ready and the login prompt is
   actually accepting input.
2. Send the username only after that marker.
3. Expose a separate marker after successful authentication and Ion startup.
4. Send the first shell command only after the authenticated-shell marker.
5. Retain bounded timeouts and include the last observed serial/console state
   in a failure report.

Fixed sleeps may remain as tiny scheduling cushions after a confirmed event;
they must not be the mechanism that decides whether login is ready. The
explicit login and authenticated-shell markers are a recommended reliability
improvement, not a claim that the current runner already implements them.

## 🌈 Linker and hardening warning review

A separate follow-up audit is required for linker diagnostics observed during
the toolchain/package builds, including objects without `.note.GNU-stack`
metadata and linker options reported as ignored or unsupported.

That audit should:

- retain the full link command and the exact warning text;
- map each warning to the producing crate, object and linker invocation;
- distinguish host-tool warnings from target ARMv7 artifacts;
- inspect the final ELF stack policy and program headers;
- determine whether an ignored option changes the intended output;
- add a regression test only after the intended policy is established.

These warnings are **not currently classified as ARMv7 build blockers**.
Do not suppress them globally or fail the build solely because they appeared;
first establish which target artifact and behavior are affected.

## 🌈 H3 gaps that generic QEMU does not validate

The QEMU `virt` display lane validates PCI VirtIO-GPU 2D and the QEMU XHCI
input path. It does not validate:

- H3 DE2 display engine/mixer, TCON0, DesignWare HDMI transmit path or the
  Allwinner H3 HDMI PHY;
- H3 CCU clock/reset, DDC/TWI, EDID/HPD and physical TMDS behavior;
- the Orange Pi One's physical USB EHCI/OHCI host-controller path.

QEMU `orangepi-pc` is an H3-family board model, not an Orange Pi One
electrical/physical acceptance test. Keep these gaps in the separate Base
roadmap and do not mark them complete from a successful QEMU `virt` run.

## 🌈 Related implementation and evidence locations

- [Redox ARMv7 userspace integration, PR #4](https://github.com/danimesq/redox/pull/4)
- [Redox graphical CLI / Orange Pi One integration, PR #7](https://github.com/danimesq/redox/pull/7)
- [Base deterministic VirtIO-GPU smoke, PR #15](https://github.com/danimesq/base/pull/15)
- [Base H3 MMC PIO core, PR #13](https://github.com/danimesq/base/pull/13)
- [Base H3 InitFS wiring, PR #14](https://github.com/danimesq/base/pull/14)
- [Kernel LPAE RMM design](https://github.com/danimesq/kernel/blob/main/docs/ARMV7-M2-LPAE-RMM.md)
- [Bootloader/kernel handoff contract](https://github.com/danimesq/bootloader/blob/armv7-kernel-handoff-abi/docs/ARMV7-KERNEL-HANDOFF.md)

This page is a validation register. It does not convert any pending static,
QEMU or physical-board gate into a passing result.
