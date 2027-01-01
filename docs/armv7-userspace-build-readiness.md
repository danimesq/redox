# 🌈 ARMv7 userspace build readiness

## 🌈 Target contract

The H3 userspace target is `armv7-unknown-redox`, using ARMv7-A EABI
hard-float for Cortex-A7 with VFPv4/NEON. The target is distinct from the
kernel's bare-metal `armv7a-none-eabi` target.

The Rust target specification is carried as a source patch against the pinned
Redox Rust branch `redox-2026-05-24`. It sets `Arch::Arm`, 32-bit pointers,
`CfgAbi::EabiHf`, LLVM hard-float, Cortex-A7 and
`+v7,+vfp4,+neon,+thumb2`.

## 🌈 Build-system preparation

- `.cargo/config.toml` declares `armv7-unknown-redox` and its GCC linker.
- `mk/config.mk` maps `ARCH=armv7` to the Rust/GNU target and forces a
  source-built prefix because no published ARMv7 binary prefix exists.
- The Rust recipe applies the built-in target patch to the pinned Redox rustc.
- LLVM enables the ARM backend for the ARMv7 prefix.
- GCC is configured for ARMv7-A, VFPv4/NEON and EABI hard-float. The duplicate
  ARMv7 configure blocks in this recipe have been consolidated into one.
- `config/armv7/ci.toml` selects the minimal core and Orbital package graph.
  The generic BIOS/UEFI bootloader recipe is excluded; H3 boot uses the
  separate production loader in `danimesq/bootloader`.
- The Orbital package recipe fetches the prepared
  `armv7-build-preparation-20261224` branch from `danimesq/orbital` and
  invokes its native Redox frontend with `--no-default-features` for ARMv7.
- The host-side Redoxer recipe fetches the prepared
  `armv7-target-support-20261224` branch from `danimesq/redoxer`.
- The README Ecosystem table already links Orbital to
  `https://github.com/danimesq/orbital`.

- The generic Redox QEMU build defaults now recognize `ARCH=armv7` and
  select QEMU's `orangepi-pc` machine model (`qemu-system-arm`, Cortex-A7,
  four cores, 1 GiB RAM and SD storage), as documented in the
  [QEMU Orange Pi PC machine reference](https://qemu-project.gitlab.io/qemu/system/arm/orangepi.html).
  QEMU models the H3 as Orange Pi PC, not the physical Orange Pi One. This is
  useful for H3 CPU, interrupt, SD/MMC and U-Boot bring-up; QEMU's Orange Pi PC
  model does not provide HDMI/GPU/Display Engine output. The generic Redoxer
  BIOS/UEFI runner remains explicitly unsupported for this target.
- The relibc recipe is pointed at the hard-float/header integration branch
  `armv7/redox-rt-hardfloat-and-user-headers-20261225`, stacked on the
  initial AArch32 runtime work.

Redoxer is a host-side build tool, not an installed target-userspace package.
Its separate PR recognizes the ARMv7 triple, passes matching hard-float flags,
and deliberately rejects the generic VM runner because the H3 SD/U-Boot path
is not wired into `redoxer run/test/exec`.

## 🌈 Relibc dependency and evidence boundaries

The libc work is a stack rather than a single compiler-flags PR:

- [relibc PR #2](https://github.com/danimesq/relibc/pull/2) adds the AArch32
  CRT0 entry. Its successful CI builds a `armv7a-none-eabi` archive and checks
  symbols/disassembly. That is bare-metal CRT0 evidence, not a Redox libc build.
- [relibc PR #3](https://github.com/danimesq/relibc/pull/3) adds the first
  AArch32 `redox-rt` backend, initial process/fork/clone shims and TLS
  activation. Its initial cross-check used a temporary soft-float Redox
  target derived from `armv7a-none-eabi`, so it does not establish the final
  H3 hard-float ABI.
- [relibc PR #4](https://github.com/danimesq/relibc/pull/4) adds an exec-stack
  rollback race harness. Its workflow passed compile checks, but its C
  pthread harness was not executed inside the guest. The related bootloader
  guest run checked out the PR #3 Relibc commit, not PR #4's head.
- [relibc PR #5](https://github.com/danimesq/relibc/pull/5) was merged into
  `main` at `58f758ddfb8f9390b90c21efc7fa1bfa5f84a588`. Its five original
  commits and timestamps are preserved.
- [relibc PR #6](https://github.com/danimesq/relibc/pull/6) is stacked on
  PR #3. It adds generated AArch32 `sys/user.h` declarations and the
  temporary hard-float target-spec validation bridge. The #2/#3/#4/#6 branch
  lineages were synchronized using two-parent merge commits; PR #6 inherits
  the original PR #5 commit chain rather than repeating its effective
  `config.mk` and `build.rs` changes. Its complete hard-float
  cross-check passed in [GitHub Actions run #193](https://github.com/danimesq/relibc/actions/runs/51805358521)
  and passed again with the Redox LLVM triple in
  [run #199](https://github.com/danimesq/relibc/actions/runs/51805991191):
  `redox-rt` check, production `relibc` check, static `librelibc.a` build,
  cbindgen header generation, ARM C layout checks and formatting all passed.
  The latest completed cross-check passed AArch32 `redox-rt`, production
  Relibc `cargo check`, a non-empty `librelibc.a`, generated ARM headers,
  C ABI assertions and TLS layout regressions. These are cross-build results,
  not an H3 guest runtime test. The synchronized merge commits preserve the
  original PR #5 history; they are not new implementations of its changes.

The initial AArch32 runtime code has a significant limitation: its signal
entry assembly is still a stub. POSIX signal delivery is not complete. The
new ARM user header also exposes the legacy FPA register as three raw words
to preserve its 12-byte storage layout; it does not provide C bitfield member
names.

## 🌈 Build commands and what they prove

The source-built prefix command is:

```sh
PODMAN_BUILD=0 PREFIX_BINARY=0 make ARCH=armv7 prefix
```

This builds the Rust/LLVM/GCC prefix and then reaches the relibc recipe. Until
the complete hard-float runtime and its ABI checks pass, this command must
not be described as a successful full userspace toolchain build.

The package graph command:

```sh
PODMAN_BUILD=0 PREFIX_BINARY=0 make CONFIG_NAME=ci ARCH=armv7 repo-tree
```

resolves the selected package graph. It does not compile each package.

Once the prefix is built, Redoxer can drive a Cargo cross-check:

```sh
export TARGET=armv7-unknown-redox
export REDOXER_TOOLCHAIN="$PWD/prefix/armv7-unknown-redox/sysroot"
redoxer env cargo check --target "$TARGET"
```

A successful Cargo check is not a runtime boot test.

## 🌈 Integrated build and current CI blocker

### GCC architecture-dispatch blocker found on 2026-12-26

The 2026-12-25 integrated run
[51852678881](https://github.com/danimesq/redox/actions/runs/51852678881)
passed the Binutils mapping fixture but stopped in GCC 13.2.0 at
\`*** Configuration armv7-unknown-redox not supported\`.

The pinned Redox GCC source already has a generic \`*-*-redox*\` operating
system stanza, but its architecture-specific \`gcc/config.gcc\` dispatch has
no ARMv7 Redox case. Its \`libgcc/config.host\` dispatch likewise has no ARMv7
Redox runtime stanza. The Cookbook recipe now carries an idempotent source
patch for both tables, and CI has a fixture that applies it twice and checks
that each ARMv7 stanza appears exactly once.

This patch is only a candidate until the integrated workflow rebuilds the
actual pinned GCC source, produces the hard-float compiler, and proceeds
through the subsequent package and guest-runtime gates.


The integrated GitHub Actions workflow
[`armv7-h3-userspace.yml`](https://github.com/danimesq/redox/blob/armv7/userspace-build-preparation-20261224/.github/workflows/armv7-h3-userspace.yml)
performs the source-built prefix, ELF hard-float checks, minimal package
compilation and Orbital ELF verification.

The earlier QEMU machine-selection and Autoconf 2.69 blockers are corrected.
Run [`51848775664`](https://github.com/danimesq/redox/actions/runs/51848775664)
then passed checkout, runner syntax validation, dependencies, pinned Autoconf,
the Binutils fixture, and the pinned Rust toolchain, but failed during the
source-built prefix at the Binutils target-registration hook.

The failure was reproduced against the exact Cookbook source revision
`6b9878dc383725297a3ce162f70337c97a457ceb` from the pinned
`redox-2.43.1` branch. Its `ld/configure.tgt` ARM EABI stanza contains
additional RTEMS/Genode alternatives, so the previous regular expression
did not match. The same source audit found two latent mapping errors:
BFD's ARM vectors are `arm_elf32_le_vec` and `arm_elf32_be_vec`, and GAS
normalizes `armv7` to `arm` before matching `generic_target`. The target
patch and workflow fixture now reflect those real source semantics:
BFD/LD match `armv7-*-redox*`, while GAS matches
`arm-*-redox*`. The fixture also exercises the CPU normalization and
asserts the real BFD vector names, in addition to idempotency.

The corrected prefix has not yet been rebuilt. GCC hard-float, the Rust
target, Relibc sysroot, the minimal package graph, Orbital ELF, InitFS,
rootfs, and guest runtime remain unproven until their respective workflow
steps complete successfully.

The latest `/redox#4` workflow also extends the acceptance beyond cross-build:
it opts into Base's deterministic VirtIO-GPU smoke, checks the driver/service
in InitFS, installs the complete rootfs, builds the paired production kernel
and loader, then runs QEMU `virt` with PCI VirtIO-GPU and QMP pixel checks.
The InitFS smoke emits a marker and holds the rootfs transition briefly;
after its first capture, the rootfs starts Orbital on VT1 with Ion, emits a
second marker after `Orbital::open_display`, and CI captures Orbital's
scanout separately. This code path is committed but its QEMU runtime result
is still pending.


## 🌈 Deterministic graphics test integration

The ARMv7 Base recipe is pinned to
`danimesq/base` revision `cfe977923b037d2d00ef59a5c4046d2e8b1712db`
([base PR #21](https://github.com/danimesq/base/pull/21), stacked on
[base PR #20](https://github.com/danimesq/base/pull/20) and
[base PR #15](https://github.com/danimesq/base/pull/15)).
It carries the opt-in `drawbench --smoke` mode from PR #15, the test-only
getty/USB-HID readiness markers from PR #20, and the bounded daemon readiness
handshakes plus fail-closed HWD ACPI initialization from PR #21. The ACPI
fallback now uses a dedicated typed error: only a missing `/scheme/kernel.acpi`
scheme permits legacy fallback, while a missing `acpid` executable or any later
initialization error remains fatal. This pin includes the getty TTY-identity
compile fix. The smoke mode paints eight
ARGB8888 colour bars and an 8-pixel border using the real VT/inputd/KMS path.
The standard Base image is unchanged unless `ARMV7_GFX_SMOKE=1` is passed.

The workflow verifies the PCI driver table entry `1AF4:1050`, the packaged
`virtio-gpud`, the smoke binary and service, and the resulting InitFS. It
then builds the full package rootfs, boots the production ARMv7 kernel and
loader in QEMU `virt`, checks exact framebuffer colours through QMP
`screendump`, and waits for `ORBITAL_FIRST_FRAME_SUBMITTED`, which is emitted after a real
window exists and Orbital's compositor redraw has run, before the second
scanout capture. The earlier display-open marker is diagnostic only. The guest receives two independent copies of the same
RedoxFS image: a VirtIO-MMIO boot disk for the loader and a modern PCI
VirtIO-blk disk (`1AF4:1042`) for the userspace `virtio-blkd` driver. In the
opt-in InitFS, pcid-spawner waits for the `disk.*` scheme and the rootfs unit
requires that oneshot to finish before scanning for the filesystem UUID.
The Orbital screenshot must differ from the earlier colour-bar pattern, so a
stale framebuffer cannot satisfy the compositor gate.

This proves a generic VirtIO-GPU/KMS path if it passes. It does not emulate H3
DE2, TCON, HDMI controller or PHY. Those still require a separate H3 QEMU
device model and real Orange Pi One acceptance.

## 🌈 Current stacked CI revision contract

The downstream CLI acceptance branch is stacked on Redox PR #12 at
`b5bdfe887e8b0f72aab96b4ba06499a9d8467f5f`. That toolchain branch pins
`recipes/core/redoxfs` to commit
`92e189255d61b21b21b76ae9586bf4183663e30c` (package version 0.9.1).
The QEMU host-side `redoxfs-ar` is compiled from that exact same Git
revision with `--locked`; its lockfile pins the Redox ring and buffer-pool
dependencies. This keeps the guest mount utility and host image writer on
the same filesystem code and on the Redox syscall/scheme API used by Base.

The shell and login/build helpers are also pinned to audited source commits:
Ion `18a62a16329a59a4a12a542f4211eb1ecad83a91`, Userutils
`0296a68c2336582ff602ce30f7e09323df94cf0f`, and Redoxer
`4eebe8b2f319ad039a2158b354607776a4881536`. The Redoxer recipe pin is
checked against its Git revision in `Cargo.lock`. This preserves the Ion
syntax used by the temporary VT2 helper, the `login` executable used by
the CLI rootfs, and the ARMv7 target selection in the build wrapper.

The CLI QEMU runner waits for switchroot, getty, device-identified USB HID,
and the VT2 input-route marker before typing credentials. The disposable
guest's Ion helper checks that `/scheme/fbcon.2` exists before requesting
`inputd -A 2`; the authenticated Ion marker remains the end-to-end test.
The GPU and CLI QEMU timeout defaults are 420 and 780 seconds respectively,
and the workflow checks that the global budgets cover the sequential marker
waits plus post-marker interaction time.
## 🌈 Remaining acceptance gates

1. Complete and test the AArch32 signal save/restore trampoline.
2. Build the relibc library, CRT0 and dynamic linker using one hard-float
   target, then inspect ELF class, machine, EABI and VFP argument attributes.
3. Run C and Rust smoke binaries linked against that relibc under the production
   H3 boot chain in QEMU TCG.
4. Execute the Relibc TLS and pthread tests inside that guest. Host fixture
   controls and compile-only ARM checks do not replace this.
5. Compile Orbital against the resulting sysroot. Running it on H3 additionally
   requires a usable H3 DRM/framebuffer/display path and input endpoint. No
   GPU acceleration or HDMI runtime is claimed by the current kernel IRQ work.

No physical Orange Pi acceptance is claimed by these branches.


## 🌈 CI red-run root causes and regression contracts

The two red ARMv7 runs associated with the original PR stack both stopped in
the LLVM 21 runtime build, not in GCC, the Relibc sysroot or the ABI checker:

- `libunwind/src/AddressSpace.hpp` referenced `PT_ARM_EXIDX` in its ARM
  EHABI path without including the ELF header that declares the constant.
  The ARMv7 Redox recipe now applies a target-scoped, idempotent include of
  Relibc's `<elf.h>`, and a fixture test checks that the patch is applied
  exactly once.
- libc++abi's generated `__config_site` did not advertise a thread API. The
  recipe explicitly enables libc++ threads and its pthread API, and CI checks
  both `_LIBCPP_HAS_THREADS` and `_LIBCPP_HAS_THREAD_API_PTHREAD` in the
  generated configuration before the build can proceed.

The pthread configuration is already present in the preceding PR stack, but
must not be called resolved until the active workflow passes the sysroot build
and its explicit generated-config marker.

A later PR #7 run exposed a separate Relibc public-header defect in the same
LLVM runtime stage: libc++'s `chrono.cpp` could not compile uses of
`CLOCK_REALTIME` and `CLOCK_MONOTONIC`. The clock IDs existed in Relibc's
Linux/Redox `#[path]` submodules, but the generated public `time.h` did not
contain them. The follow-up [Relibc PR #7](https://github.com/danimesq/relibc/pull/7)
moves the platform-specific declarations into the cbindgen root module, where
the existing `target_os` mappings can emit guarded C constants. The ARMv7
header contract now statically asserts the Redox values (1 and 4) and compiles
calls to `clock_gettime` with both IDs. The Redox integration lane also checks
the generated `time.h` directly before proceeding to the rest of the ABI
checks. This is distinct from the two original CI failures above.

## 🌈 ELF and startup validation added to the downstream CI lane

The production ELF checker now validates ELF32 little-endian ARM headers,
program-header table bounds, every `PT_LOAD` file and memory interval,
alignment, non-overlap, readable permissions, absence of W+X mappings and
the entry point's membership in an executable segment. It also checks the
kernel's first high-half load page at `0xF0001000` and the QEMU/H3 loader
load intervals against their respective linker-script RAM windows.

The paired loader/kernel translation contract is already documented in
[the bootloader hand-off ABI](https://github.com/danimesq/bootloader/blob/armv7/preserve-elf-abi-attributes-20261229/docs/ARMV7-KERNEL-HANDOFF.md):
the first kernel PT_LOAD begins at `0xF0001000`, not at the nominal
`KERNEL_OFFSET=0xF0000000`, and the loader preserves the per-segment
permissions while constructing LPAE mappings. Static CI checks are now
intended to fail before QEMU if this relationship changes.

CI also parses the generated InitFS and CLI-rootfs TOML units. It verifies
that the PCI spawner is storage-ready before the graphical smoke, that the
smoke oneshot precedes the rootfs transition, and that the CLI's
inputd/fbcond/ptyd/getty dependencies are present in the installed profiles.
The generic QEMU CLI test uses XHCI only; it is not physical Orange Pi One
EHCI/OHCI acceptance. See the separate
[H3 display/USB roadmap](https://github.com/danimesq/base/pull/19).

## 🌈 Later hardening review

The ARMv7 bring-up has also exposed linker warnings worth a dedicated audit:
input objects without `.note.GNU-stack`, and components that pass linker
options ignored by the selected linker or target. These warnings are not
currently treated as ARMv7 build blockers because no related failure has been
demonstrated. Track them for a separate cross-repository review of the
affected input objects, linker versions, warning provenance, executable-stack
policy and option support before changing flags or suppressing diagnostics.

The H3 MMC scope is already documented in the pinned Base snapshot:
`docs/armv7-h3-storage-bringup.md` and
`docs/armv7-h3-sunxi-mmcd-initfs.md` record the PIO-only, read-only adapter,
`EOPNOTSUPP` writes, deferred DMA/IDMA, weak driver-target relationship and
the still-missing strong dependency for a persistent SD-backed rootfs. The
loader currently stages RedoxFS in RAM. No duplicate MMC claim is introduced
here.


## 🌈 CLI login and startup-order regression checks

The QEMU CLI acceptance uses explicit pre-login readiness gates rather
than fixed startup sleeps. In the disposable guest image only, the runner sets
`ARMV7_CLI_SMOKE_READY=1` for `00_pcid-spawner.service` and
`getty@.service`. It waits for `ARMV7_GETTY_READY tty=2`, emitted after
getty has opened the terminal/PTY and spawned the login child, and
`ARMV7_USB_HID_READY`, emitted after `usbhidd` has configured the HID
interface, opened the `inputd` producer and opened its interrupt-IN endpoint.
Only then does it submit the username once. The HID marker means that the
input path is prepared, not that a key has already been received. Ion's
separate `ARMV7_CLI_AUTHENTICATED` marker remains the post-login assertion,
and no shell command is sent until that marker is observed.

The PCID Spawner's own readiness handshake is narrower: its daemon launcher
waits for each PCI driver to call `daemon.ready()`, while XHCI announces
readiness after registering its USB scheme and before its asynchronous device
enumerator launches USB interface drivers. The HID marker therefore checks
the downstream keyboard path rather than mistaking PCI/XHCI scheme
registration for a ready keyboard.

The CLI rootfs checker now validates the actual minimal-console startup graph:
`30_console.target`, its debug and VT2 gettys, `00_base.target`, the PTY
daemon, fbcond, and the `30_console_switch` script that routes input to VT2.
It also verifies the installed XHCI PCI matcher and the USB hub/HID interface
driver table plus the corresponding executable drivers. These are the
software prerequisites for the QEMU XHCI keyboard test; they do not claim
physical Orange Pi One EHCI/OHCI support.

The InitFS checker validates the generated unit TOML, not only source files.
It checks that pcid-spawner is a synchronous oneshot with
`--wait-for-storage`, the driver target includes HWD and PCI spawner, HWD
signals readiness, the graphics target includes inputd, and the drawbench
oneshot is queued before the rootfs transition. This ordering follows the
pinned Base `UnitStore` post-order traversal and its reverse declaration
order for weak dependencies. The synchronous oneshot requirement is
intentional: the queue ordering would not by itself guarantee readiness for
an asynchronous service.

The Redox #10 integration lane must pin the exact reviewed Relibc follow-up
commit, not an intermediate commit from the same branch. Its recipe and
freestanding-target contract both pin
`d4f1f6502d6f8abe9d504b3a64beb9d9545946bb`, which includes the C
`_Static_assert` checks for the two Redox clock IDs. The same lane's
generated-header gate verifies the actual emitted `time.h` macros before
building LLVM's runtime packages.


## 🌈 QEMU CLI login marker home persistence

The QEMU CLI runner places its Ion `initrc` authentication marker under
`/opt/armv7-cli-home`, and writes the user's Redox passwd home as
`file:/opt/armv7-cli-home`. This location is deliberate: the pinned Base
snapshot runs `init.d/00_tmp` during startup, and that script executes
`rm -rf /tmp` before recreating the temporary directory. A marker stored
under the guest rootfs' `/tmp` would therefore disappear before login and
could never prove authentication.

The runner preserves the six-field semicolon-delimited Redox
`/etc/passwd` format, makes the isolated test-home directories writable
for the test UID, and keeps the marker file readable. A preflight gate rejects
a regression back to the transient `/tmp` location.


## 🌈 libc++ strict-C++23 POSIX clock visibility

The integrated push and pull-request runs
[52800686245](https://github.com/danimesq/redox/actions/runs/52800686245),
[52800694891](https://github.com/danimesq/redox/actions/runs/52800694891),
and the subsequent PR run
[52831422911](https://github.com/danimesq/redox/actions/runs/52831422911)
failed while compiling LLVM 21 libc++'s `chrono.cpp`: Relibc's
`CLOCK_REALTIME` and `CLOCK_MONOTONIC` identifiers were not visible.

The latest failed compiler command **did contain**
`-D_POSIX_C_SOURCE=200809L`. Therefore the earlier diagnosis that the
POSIX macro was simply not propagated was incomplete and is superseded.

The command used `--target=armv7-unknown-redox`, but LLVM 21's target
triple handling does not define Relibc's platform-selection macro
`__redox__` for that target. Relibc's `cbindgen.globdefs.toml` maps
`target_os=redox` to `__redox__`; the generated public headers use this
macro to select Redox-specific declarations. Without it, the C++ translation
unit can receive the POSIX feature level while still not seeing the
Redox-specific clock IDs.

The ARMv7 recipe now supplies both flags through libc++'s supported
`LIBCXX_ADDITIONAL_COMPILE_FLAGS` option:

- `-D__redox__` selects the Redox declarations in Relibc's generated C headers.
- `-D_POSIX_C_SOURCE=200809L` requests the POSIX.1-2008 API surface.

The compile-database checker now requires both flags on the actual
`libcxx/src/chrono.cpp` compiler invocation. Its fixtures separately reject
commands missing either flag, as well as a compile database with no
`chrono.cpp` entry. The preflight checks both recipe settings and tests.

This is a targeted compiler-target identity correction, not a change to
Relibc's clock IDs or a weakening of its global feature-test behavior.
The integrated ARMv7 build remains the acceptance test; the issue is not
considered resolved until `chrono.cpp` compiles and the remaining runtime
stages succeed.
