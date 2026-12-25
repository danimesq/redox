# 🌈 ARMv7 userspace build readiness

## 🌈 Scope

This change prepares the Redox build-system metadata for the H3 ARMv7 target
and points the Orbital package recipe at the maintained fork. It does not
claim that a complete ARMv7 userspace or desktop image is already buildable.

## 🌈 Build-system changes

- `.cargo/config.toml` now declares the `armv7-unknown-redox` linker name.
- `mk/config.mk` maps `ARCH=armv7` to the Rust/GNU target names
  `armv7-unknown-redox`.
- `config/armv7/ci.toml` provides a minimal package graph for kernel,
  relibc, base, Redoxer and Orbital.
- The package-graph CI checks the ARMv7 configuration.
- `recipes/gui/orbital/recipe.toml` fetches
  `https://github.com/danimesq/orbital.git`.
- The README component table points to the same fork.

## 🌈 External prerequisites before a real compile

The official Rust Redox target list currently contains
`x86_64-unknown-redox`, `aarch64-unknown-redox`,
`i586-unknown-redox`, and `riscv64gc-unknown-redox`, but not
`armv7-unknown-redox`. A matching Rust target specification and standard
library build therefore remain prerequisites. GCC/binutils and relibc must
also agree on the same ARMv7 calling convention and target triple.

The kernel's bare-metal target `armv7a-none-eabi` is not a substitute for an
ARMv7 Redox userspace target: it has a different operating-system ABI and
cannot provide the Redox `std`/relibc environment.

Until that compiler/runtime prerequisite exists, `make repo-tree ARCH=armv7`
checks recipe/dependency selection only. It is not an ARMv7 compilation test.

## 🌈 Orbital runtime boundary

Compiling Orbital for ARMv7 and running it on the H3 are separate milestones.
The current H3 work proves kernel interrupt delivery, not a DRM/GPU driver,
framebuffer/display server, or HDMI output. Orbital runtime acceptance must
wait for a usable H3 graphics/display scheme and input path.

## 🌈 Next required gates

1. Add the ARMv7 Redox target to the Redox Rust compiler and build-std
   configuration.
2. Build ARMv7 GCC/binutils and relibc with one explicitly selected EABI /
   floating-point ABI; do not guess this from the kernel's AAPCS32 handoff.
3. Run a clean `make CONFIG_NAME=ci ARCH=armv7 repo-tree`.
4. Compile the minimal package graph, including Orbital, and retain ELF
   machine/ABI checks.
5. Add the H3 SD-image runtime path to Redoxer before claiming
   `redoxer run/test/exec` support.
6. Validate Orbital only after a real H3 display/DRM endpoint exists.

