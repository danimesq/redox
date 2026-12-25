# ARMv7 Redox component inventory

This page tracks the first set of repositories identified for the Redox
ARMv7-A / AArch32 bring-up. The initial hardware target is the Allwinner H3 /
Cortex-A7 Orange Pi One. QEMU is used for early integration work before
physical-board validation.

A listed GitHub fork is a source location, **not evidence that its code is
already ARMv7-compatible**. The status notes below describe the next validation
work, not completed support.

## First-pass repository list

| Component | Fork | Role in the port | Current assessment |
|---|---|---|---|
| pkgutils | [danimesq/pkgutils](https://github.com/danimesq/pkgutils) | Package client and package-management tools | Build target selection, ARMv7 package repository, signatures, and package operations need validation. |
| rust | [danimesq/rust](https://github.com/danimesq/rust) | Rust compiler and standard library | Existing ARMv7 targets for other systems do not provide a Redox target; the AArch32 target specification and runtime need validation. |
| cargo | [danimesq/cargo](https://github.com/danimesq/cargo) | Rust build and dependency tooling | Cross-compilation, linker/sysroot selection, host tools, and build scripts need validation. |
| rfcs | [danimesq/rfcs](https://github.com/danimesq/rfcs) | Design and review process | Use the RFC process for substantial ABI, kernel-interface, or boot-contract decisions; this is not executable porting code. |
| userutils | [danimesq/userutils](https://github.com/danimesq/userutils) | Login, users, groups, and privilege utilities | Redox syscall, terminal, PTY, account, and process behavior need AArch32 testing. |
| orbclient | [danimesq/orbclient](https://github.com/danimesq/orbclient) | Orbital client and graphics library | The Redox backend, rendering, events, and input path need ARMv7 validation; host SDL builds are not sufficient. |
| extrautils | [danimesq/extrautils](https://github.com/danimesq/extrautils) | Additional UNIX command-line tools | Review x86-only CPU probing and test the utilities and their filesystem/terminal dependencies on AArch32. |
| games | [danimesq/games](https://github.com/danimesq/games) | Games for the Orbital desktop | Validate OrbClient rendering, input, resources, and each packaged game's runtime behavior. |
| orbutils | [danimesq/orbutils](https://github.com/danimesq/orbutils) | Launcher, login, background, and desktop applications | Direct Orbital applications must be tested separately from SDL or other host backends. |
| uefi | [danimesq/uefi](https://github.com/danimesq/uefi) | UEFI application and driver crates | ARM32 UEFI is a separate optional path; it is not assumed by the initial Sunxi/H3 SD-card boot flow. |
| gcc | [danimesq/gcc](https://github.com/danimesq/gcc) | C compiler and compiler runtime | The ARM backend and Cortex-A7 tuning exist; Redox target tuple, sysroot, binutils, and runtime integration still need validation. |
| acid | [danimesq/acid](https://github.com/danimesq/acid) | General-purpose Redox test suite | Review architecture-gated tests and establish AArch32 test coverage under QEMU and hardware. |
| orbterm | [danimesq/orbterm](https://github.com/danimesq/orbterm) | Graphical Orbital terminal | Validate the event, terminal, rendering, font, and input paths on AArch32. |
| ring | [danimesq/ring](https://github.com/danimesq/ring) | Cryptographic primitives | ARM/ARMv7 assembly sources exist; the Redox cross-build and runtime crypto tests still need validation. |
| orbdata | [danimesq/orbdata](https://github.com/danimesq/orbdata) | Fonts, icons, and desktop artwork | No CPU-specific code port; validate resource packaging, submodule revision, paths, and display scaling. The launcher start-button artwork is now `usr/share/icons/places/start-here.svg`. |
| assets | [danimesq/assets](https://github.com/danimesq/assets) | Redox/Rdux logo and icon artwork | Architecture-independent artwork; validate packaging and rendering. The historical `vectorized_r_logo.svg` path now contains the Rdux Dux mascot, also packaged for the OrbUtils start button. |
| orbtk-assets | [danimesq/orbtk-assets](https://github.com/danimesq/orbtk-assets) | OrbTk logo and screenshots | No AArch32 code port; validate resource use and confirm provenance/license before redistribution. |

## Related repositories already in the bring-up

The following components are also part of the ongoing work, even though they
are outside the 15-repository first-page inventory above:

- [danimesq/ion](https://github.com/danimesq/ion): the default shell; its Redox
  build configuration currently needs a selectable ARMv7 target.
- [danimesq/installer](https://github.com/danimesq/installer): the image and
  filesystem installer; target detection and a board-appropriate H3 SD-card
  image path need work.
- [danimesq/orbital](https://github.com/danimesq/orbital): the display server and
  window manager; it must be validated with the ARMv7 graphics/input stack.

## Target and validation scope

The intended target is ARMv7-A / AArch32 for the Cortex-A7. The initial physical
board is the Orange Pi One, based on the Allwinner H3. The project-local target
name used by the bring-up is `armv7-unknown-redox`; it must remain consistent
across the Rust target specification, Cargo configuration, GCC/binutils, and
the Redox sysroot.

The bring-up must keep generic ARMv7 support separate from H3-specific work.
The latter includes the board boot flow, interrupt controller, clocks, timer,
storage, display, and input devices. The Orange Pi One image path should be
treated as a Sunxi SD-card boot flow unless a deliberate firmware design
introduces UEFI.

For physical H3 display output, select a mode supported by the connected
display's EDID. Do not assume 1080p. The current mode preference is
1280x720@60, followed by 1024x576, 800x600, and 640x480, subject to the modes
actually reported by the display and supported by the driver.

## Status and completeness

This inventory is a first pass, not a complete dependency graph. More project
pages remain to be reviewed, more repositories may need to be forked, and
additional rows will be added as that work proceeds.

No row should be interpreted as completed ARMv7 support until its target build
and relevant runtime tests have passed. QEMU results and physical Orange Pi One
results should be recorded separately.
