# ARMv7 graphical CLI and Orange Pi One image

## Goal

Build a Redox/Rdux userspace that starts in a graphical text console and is
usable without Orbital or a desktop environment.

The first product profile is the existing Minimal package set plus the
framebuffer console path:

- `vesad` or the selected graphics provider exposes the display scheme;
- `inputd` multiplexes keyboard events and virtual terminals;
- `fbcond` renders terminal output through `console-draw`;
- `ptyd`, `getty` and `login` provide the interactive login path;
- Ion is the login shell;
- coreutils, extrautils, pkgutils, Kibi, grep and procps provide the initial
  CLI tools.

Orbital, OrbTerm, OrbUtils and desktop artwork are not part of this profile.
Kibi is the editor selected by Minimal; Nano is not currently in that package
set.

## Configurations

### QEMU ARMv7 graphical CLI

Use `config/armv7/cli.toml` with:

```sh
PODMAN_BUILD=0 PREFIX_BINARY=0 FSTOOLS_NO_MOUNT=1 \
  make ARCH=armv7 CONFIG_NAME=cli repo
```

The configuration inherits `config/minimal.toml`, ignores the generic
BIOS/UEFI bootloader recipe, and adds RedoxFS. It deliberately contains no
Orbital package.

### Orange Pi One

Use `config/armv7/orangepi-one/minimal.toml` with:

```sh
PODMAN_BUILD=0 PREFIX_BINARY=0 FSTOOLS_NO_MOUNT=1 \
  make ARCH=armv7 BOARD=orangepi-one CONFIG_NAME=minimal repo
```

The board profile also inherits Minimal, excludes the generic bootloader,
and adds RedoxFS. Its filesystem size is 128 MiB to match the currently
documented 128 MiB raw RedoxFS partition in the H3 SD-image layout. The
generic `config/minimal.toml` uses 196 MiB and must not be used unchanged
for that partition.

These commands describe package/repository construction after the ARMv7
prefix and package graph are ready. They do not, by themselves, produce a
bootable Orange Pi One SD card.

## Validation lanes

Do not combine generic graphics validation with H3 board validation. They
prove different things.

### Lane A: generic ARMv7 display and console on QEMU virt

### Build and run the CLI QEMU profile

From the Redox build-system checkout, after PR #4's ARMv7 toolchain and
package recipes are ready:

```sh
export ARMV7_GFX_SMOKE=1
export PODMAN_BUILD=0 PREFIX_BINARY=0 FSTOOLS_NO_MOUNT=1 REPO_BINARY=0

make -j1 ARCH=armv7 CONFIG_NAME=cli repo
make -j1 ARCH=armv7 CONFIG_NAME=cli install \
  DESTDIR="$PWD/build/armv7-cli-rootfs"

bash scripts/test-armv7-cli-console-qemu.sh \
  build/armv7/kernel.elf \
  build/armv7-production-loader.elf \
  build/armv7-cli-rootfs/usr/lib/boot/initfs \
  "$HOME/.cargo/bin/redoxfs-ar" \
  build/armv7-cli-qemu.log \
  build/armv7-cli-scanout.ppm \
  build/armv7-cli-rootfs
```

The exact kernel and loader artifact paths depend on the paired build output
directories. The runner requires the production ARMv7 kernel/loader, the CLI
rootfs and its matching InitFS, plus the RedoxFS 0.8 archiver. It first checks
the deterministic 720x576 KMS pattern, then types through an emulated USB
keyboard, logs into the default `user` account, runs `ls`, opens Kibi,
saves a test file and reads it back. It captures separate scanout, Kibi and
console PPM files. This runner is newly added and has not yet passed a guest
run; treat it as an acceptance harness, not as runtime evidence.

Use QEMU `virt`, Cortex-A7, PCI VirtIO-GPU 2D, fixed EDID and a deterministic
720x576 (576p) mode. Keep the existing Base `drawbench --smoke` test as the first
scanout gate. QMP must capture the eight color bars and black border exactly.

Then continue booting the same guest into the CLI-only rootfs. The acceptance
must verify all of the following:

1. InitFS starts the graphics/input providers and the guest registers
   `fbcon.2`.
2. `getty` opens the framebuffer console and reaches the login prompt.
3. A QEMU USB keyboard reaches the guest through the actual
   `qemu-xhci -> xhcid -> usbhidd -> inputd -> fbcond` path.
4. Login starts Ion, and commands such as `ls`, `pwd`, `cat` and `ps`
   execute successfully.
5. Kibi opens a file, accepts text, saves it, and the saved content can be
   read back from the shell.
6. ANSI color, cursor movement, backspace, arrows, page scrolling and terminal
   resize/mode changes are exercised where supported.
7. Virtual-terminal switching is tested independently from shell startup.
8. QMP captures show the actual framebuffer console and editor, not merely
   a KMS color-bar test pattern.
9. The image contains no Orbital, OrbTerm or OrbUtils package/binary and no
   Orbital process is started.

A successful cross-build or KMS color-bar capture is not a console pass.
The guest must accept input, run a shell command, and render the resulting
terminal state.

The existing `/redox#4` QEMU display lane currently continues into Orbital.
It is useful generic graphics infrastructure, but it does not yet satisfy
this CLI-only acceptance. A separate CLI boot/capture lane is required.

### Lane B: H3-family boot path on QEMU orangepi-pc

QEMU's `orangepi-pc` machine models an Allwinner H3 family board, not the
Orange Pi One itself. It can validate the BootROM/SPL/U-Boot/SD staging,
H3 loader handoff, kernel entry, UART and selected H3 peripheral paths.

The existing H3 loader test stages the raw RedoxFS partition in RAM and
attaches it read-only. That gives a useful first bootable CLI milestone
without requiring the native Redox MMC driver, but it is not persistent
rootfs operation.

The H3 QEMU model does not provide HDMI/GPU/Display Engine scanout. Therefore
it cannot prove the graphical console on H3. Use UART for this lane and keep
its evidence separate from QEMU virt graphics captures.

### Lane C: physical Orange Pi One

The physical board acceptance is separate from QEMU orangepi-pc. Record the
exact board revision and use its own runtime DTB and memory description.

The physical display path still needs a real H3 display provider or a proven
bootloader-provided framebuffer handoff. The required mode policy is:

- never force 1080p;
- use 720x576@50 (576p) as the default baseline only when the connected
  sink's EDID advertises that timing;
- keep 1280x720@60 as an optional higher-mode test, never the default;
- if 576p is absent, choose a lower mode that the EDID explicitly advertises,
  preferring 640x480, and never force an unsupported timing;
- retain the selected EDID, mode and serial logs as test evidence.

The current Base input drivers include an XHCI driver and USB HID driver.
The H3 board's USB 2.0 host controllers are EHCI/OHCI, not XHCI. The QEMU
virt USB-keyboard test therefore does not establish a working physical H3
USB keyboard path. An H3 EHCI/OHCI input path, or a separately validated
serial-console input path, is required before claiming physical keyboard
interaction.

## H3 SD image recipe and current boundary

The existing H3 bootloader documentation describes a 256 MiB SD image with:

- U-Boot SPL at byte offset 8192 (sector 16);
- a 64 MiB FAT32 staging partition beginning at LBA 8192;
- a 128 MiB raw RedoxFS partition beginning at LBA 139264;
- `/redox/kernel.elf` and `/redox/initfs.img` in the FAT32 staging area.

The production loader is built separately:

```sh
make TARGET=armv7a-none-eabi production-loader-h3
```

The current image builder documented in the bootloader repository targets
the QEMU Orange Pi PC H3 flow. It is not yet an Orange Pi One release-image
recipe. Before publishing an Orange Pi One image, the builder must consume
the board-specific U-Boot/SPL payload, the actual kernel and InitFS artifacts,
and a RedoxFS image that fits the 128 MiB partition. The finished image
needs partition-table, file-layout and size checks before it is written to SD.

The current loader reads the RedoxFS partition through U-Boot and stages it
in RAM. The native H3 MMC work is tracked separately in
[Base PR #13](https://github.com/danimesq/base/pull/13) and
[Base PR #14](https://github.com/danimesq/base/pull/14). PR #14 adds a
board-scoped `sunxi-mmcd` InitFS readiness service, but its own description
explicitly leaves the common `50_rootfs.service` unchanged. A separate
H3 rootfs unit, verified partition/UUID selection, and a strong dependency
on MMC readiness are still required before claiming an SD-backed persistent
root filesystem.

## Packaging an Orange Pi One SD image

The board profile is selected with `BOARD=orangepi-one`, which resolves
`config/armv7/orangepi-one/minimal.toml`. Build and install the full CLI root
filesystem first:

```sh
export PODMAN_BUILD=0 PREFIX_BINARY=0 FSTOOLS_NO_MOUNT=1 REPO_BINARY=0

make -j1 ARCH=armv7 BOARD=orangepi-one CONFIG_NAME=minimal repo
make -j1 ARCH=armv7 BOARD=orangepi-one CONFIG_NAME=minimal install \
  DESTDIR="$PWD/build/orangepi-one-rootfs"
```

The physical-board packer is being added in
[bootloader PR #6](https://github.com/danimesq/bootloader/pull/6). It accepts
the kernel, InitFS, the complete installed rootfs directory, the matching
RedoxFS 0.8 archiver, a U-Boot SPL built for `orangepi_one_defconfig`, the H3
production loader and an output path:

```sh
make TARGET=armv7a-none-eabi production-loader-h3

bash scripts/build-orangepi-one-sd-image.sh \
  /path/to/kernel.elf \
  /path/to/initfs.img \
  build/orangepi-one-rootfs \
  /path/to/redoxfs-ar \
  /path/to/orangepi-one-u-boot-sunxi-with-spl.bin \
  build/armv7-h3-production-loader.elf \
  build/orangepi-one-redox-sd.img
```

The packer verifies that the supplied rootfs contains Ion, Kibi, `ls` and
`login`, and that it contains no Orbital/OrbLogin/Launcher. It copies the
full rootfs into RedoxFS, then installs the matching kernel and InitFS under
`/usr/lib/boot/`. It creates the 256 MiB image with the SPL at byte offset
8192, a 64 MiB FAT32 staging partition and a 128 MiB raw RedoxFS partition.

The U-Boot binary must come from `orangepi_one_defconfig` and contain the
documented `bootelf -p -d` H3 handoff command. The packer does not build
U-Boot or install its boot environment/command. The current loader still
stages RedoxFS in RAM and attaches it read-only. This is a reproducible
packaging recipe, not yet physical boot evidence or persistent SD-root support.

## Current integration dependencies

- [Redox ARMv7 userspace preparation, PR #4](https://github.com/danimesq/redox/pull/4)
  is the prerequisite for the custom Redox target and package builds.
- [Base VirtIO-GPU smoke, PR #15](https://github.com/danimesq/base/pull/15)
  supplies the deterministic QEMU 2D scanout test. It is not a console test.
- [Base H3 MMC PIO core, PR #13](https://github.com/danimesq/base/pull/13)
  and [Base H3 InitFS wiring, PR #14](https://github.com/danimesq/base/pull/14)
  are separate storage branches and are not yet combined with PR #15 in the
  Base revision pinned by Redox PR #4.

Do not mark a lane complete until its runtime evidence is attached. Keep
cross-compilation, QEMU graphics, H3 QEMU boot, and physical Orange Pi One
results in separate acceptance records.
