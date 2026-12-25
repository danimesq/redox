# 🌈 ARMv7 userspace build readiness

## 🌈 Target contract

The H3 userspace target is `armv7-unknown-redox`, using ARMv7-A EABI
hard-float for Cortex-A7 with VFPv4/NEON. The target is deliberately distinct
from the kernel's bare-metal `armv7a-none-eabi` target.

The Rust target specification is carried as a source patch against the pinned
Redox Rust branch `redox-2026-05-24`. It sets:
- `Arch::Arm`, 32-bit pointers and the ARMv7 data layout;
- `CfgAbi::EabiHf` and LLVM hard-float ABI;
- Cortex-A7 CPU and `+v7,+vfp4,+neon,+thumb2` features;
- Redox OS/relibc target options from the shared Redox target base.

## 🌈 Build-system changes

- `.cargo/config.toml` declares `armv7-unknown-redox` and its GCC linker.
- `mk/config.mk` maps `ARCH=armv7` to the Rust/GNU target and disables
  the binary-prefix download because no published ARMv7 archive exists yet.
- The Rust recipe applies
  `recipes/dev/rust/patches/armv7-unknown-redox.patch` to the pinned Redox
  rustc source before building the compiler and target standard library.
- LLVM enables the ARM backend when building the ARMv7 prefix.
- GCC is configured for ARMv7-A, NEON/VFPv4 and hard-float.
- `config/armv7/ci.toml` defines a minimal core + Orbital package graph,
  including the `libxkbcommon` build dependency. The generic bootloader recipe
  is excluded because it only emits BIOS/UEFI images for other architectures;
  the H3 production loader is built from `danimesq/bootloader`. Redoxer is a
  host-side build tool and is validated separately, not installed into the
  target userspace image.
- Package CI includes `ARCH=armv7`.
- The Orbital recipe fetches `https://github.com/danimesq/orbital.git`.
- The README Ecosystem table already links Orbital to that maintained fork:
  `https://github.com/danimesq/orbital`.

## 🌈 Build commands

The prefix target builds the source-based cross-toolchain (Rust/LLVM/GCC and
the relibc sysroot). In the current state it is expected to stop when the
relibc recipe reaches the missing AArch32 runtime described below:

```sh
PODMAN_BUILD=0 PREFIX_BINARY=0 make ARCH=armv7 prefix
```

Once the prefix is complete, this command resolves the configured package
dependency graph. It does **not** compile the packages:

```sh
PODMAN_BUILD=0 PREFIX_BINARY=0 make CONFIG_NAME=ci ARCH=armv7 repo-tree
```

After a working prefix exists, Redoxer can use its sysroot for a Cargo
cross-compilation check:

```sh
export TARGET=armv7-unknown-redox
export REDOXER_TOOLCHAIN="$PWD/prefix/armv7-unknown-redox/sysroot"
redoxer env cargo check --target "$TARGET"
```

The Redoxer runner intentionally rejects ARMv7 `run/test/exec`: it does not
yet create the H3 SD image or execute the U-Boot + production-loader path.
Cross-compilation and VM execution are separate capabilities.

## 🌈 libc blocker

The source-built Rust target, LLVM ARM backend and GCC cross target are now
wired into the ARMv7 prefix recipe. The remaining hard blocker for a complete
userspace compile is the maintained `danimesq/relibc` fork:

- `redox-rt/src/arch/mod.rs` has no `target_arch = "arm"` module.
- There is no AArch32 runtime implementation for the Redox thread/process
  entry path, user TLS register, clone setup and architecture-specific runtime
  helpers.
- Generated architecture user headers exist for x86, AArch64 and RISC-V, but
  not ARM.
- CRT0, dynamic linker, setjmp, signal context, atomics and syscall wrappers
  still need a full AAPCS32 audit.

The companion relibc preparation is tracked in
[relibc PR #1](https://github.com/danimesq/relibc/pull/5). That PR adds compiler
tool/ABI selection only; it does not pretend to implement the missing ARM
runtime. Until the runtime module and headers exist, a full `relibc` package
build is expected to fail.

## 🌈 Validation status

The build-system declarations, built-in Rust target patch, LLVM ARM backend,
GCC hard-float configuration and package graph are prepared. A complete
ARMv7 prefix build and package graph have **not** yet passed CI. The first
acceptance gate is the source-built Rust/GCC/LLVM prefix followed by
`make CONFIG_NAME=ci ARCH=armv7 repo-tree`, then the relibc runtime port and
ELF machine/EABI validation for all resulting packages.

The ABI choice is explicit and must be kept consistent across rustc, GCC,
relibc and every native C dependency. Do not mix this target with a soft-float
ARM sysroot.

## 🌈 Orbital runtime boundary

Compiling Orbital for ARMv7 is separate from running it on the H3. The kernel
work proves interrupt delivery, not an H3 DRM/display driver, framebuffer
scheme, GPU acceleration or HDMI output. Orbital runtime acceptance must wait
for a usable H3 graphics/display endpoint and input path.
