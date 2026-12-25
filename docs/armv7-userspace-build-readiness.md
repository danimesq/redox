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
  including the `libxkbcommon` build dependency.
- Package CI includes `ARCH=armv7`.
- The Orbital recipe fetches `https://github.com/danimesq/orbital.git`.
- The README Ecosystem table already links Orbital to that maintained fork:
  `https://github.com/danimesq/orbital`.

## 🌈 Build commands

Build the source toolchain and minimal package graph from the Redox build
system checkout:

```sh
PODMAN_BUILD=0 PREFIX_BINARY=0 make CONFIG_NAME=ci ARCH=armv7 repo-tree
```

After the prefix exists, use its sysroot from Redoxer:

```sh
export TARGET=armv7-unknown-redox
export REDOXER_TOOLCHAIN="$PWD/prefix/armv7-unknown-redox/sysroot"
redoxer env cargo check --target "$TARGET"
```

The Redoxer runner intentionally rejects ARMv7 `run/test/exec`: it does not
yet create the H3 SD image or execute the U-Boot + production-loader path.
Cross-compilation and VM execution are separate capabilities.

## 🌈 Validation status

The build-system declarations and source patch are prepared, but a complete
ARMv7 prefix build and package graph have not yet passed CI. The first
acceptance gate is the source-built Rust/GCC/LLVM prefix followed by
`make CONFIG_NAME=ci ARCH=armv7 repo-tree`. ELF machine and EABI checks must
be retained for the resulting packages.

The ABI choice is explicit and must be kept consistent across rustc, GCC,
relibc and every native C dependency. Do not mix this target with a soft-float
ARM sysroot.

## 🌈 Orbital runtime boundary

Compiling Orbital for ARMv7 is separate from running it on the H3. The kernel
work proves interrupt delivery, not an H3 DRM/display driver, framebuffer
scheme, GPU acceleration or HDMI output. Orbital runtime acceptance must wait
for a usable H3 graphics/display endpoint and input path.
