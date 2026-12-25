<p align="center">
  <img alt="Rdux Kernel" width="534" src="https://raw.githubusercontent.com/danimesq/RduxOS.github.io/feat/rdux-kernel-logo/assets/RduxKernel_logo.svg">
</p>

This repository is the **Build System** for Redox OS. It owns build orchestration, recipes, packages, and operating-system integration, not the source implementation of every component referenced by those recipes.

Redox is under active development by a vibrant community, you can see the key links below:

- [The **main website** for Redox OS](https://www.redox-os.org).
- [The Redox Book](https://doc.redox-os.org/book/) and [Build Instructions](https://doc.redox-os.org/book/podman-build.html).
- [Redox Chat and Support](https://matrix.to/#/#redox-join:matrix.org).
- [Patreon](https://www.patreon.com/redox_os), [Donate](https://redox-os.org/donate/) and [Merch](https://redox-os.creator-spring.com/).
- Scroll down for a list of key Redox components and their repositories.

[Redox](https://www.redox-os.org) is an open-source operating system written in Rust, a language with focus on safety, efficiency and high performance. Redox uses a microkernel architecture, and aims to be reliable, secure, usable, correct, and free. Redox is inspired by previous operating systems, such as seL4, MINIX, Plan 9, Linux and BSD.

Redox _is not_ just a kernel, it's a **full-featured operating system**, providing components (file system, display server, core utilities, etc.) that together make up a functional and convenient operating system. Redox uses the COSMIC desktop apps, and provides source code compatibility with many Rust, Linux and BSD programs.

[![MIT licensed](https://img.shields.io/badge/license-MIT-blue.svg)](./LICENSE)

## Component and Repository Ownership

Use the repository that owns the implementation, not the repository whose build recipe happens to reference it. This fork uses the `danimesq` repositories for components maintained there:

- **Kernel-space functionality:** [danimesq/kernel](https://github.com/danimesq/kernel).
- **Userspace system components and device drivers:** [danimesq/base](https://github.com/danimesq/base), with driver sources under [base/drivers/](https://github.com/danimesq/base/tree/main/drivers).
- **RedoxFS:** [danimesq/redoxfs](https://github.com/danimesq/redoxfs).
- **C/POSIX runtime:** [danimesq/relibc](https://github.com/danimesq/relibc).
- **Bootloader:** [danimesq/bootloader](https://github.com/danimesq/bootloader).
- **Build system, recipes, packages, and integration:** this repository, [danimesq/redox](https://github.com/danimesq/redox).

The `drivers/` directory is part of `danimesq/base`; it is not a standalone Git repository. The former standalone `redox-os/drivers` repository is archived and must not be treated as the current source for driver development.

For a new userspace hardware driver, implement it in `danimesq/base/drivers/`. Update recipes or integration in this repository only as needed. For kernel-space changes, use `danimesq/kernel`.

## More Links

- [Book](https://doc.redox-os.org/book/)
- [Contribute](CONTRIBUTING.md)
- [Hardware Compatibility](https://doc.redox-os.org/book/hardware-support.html)
- Run Redox in a [Virtual Machine](https://doc.redox-os.org/book/running-vm.html) or on [Real Hardware](https://doc.redox-os.org/book/real-hardware.html)
- [Trying Out Redox](https://doc.redox-os.org/book/trying-out-redox.html)
- [Building Redox](https://doc.redox-os.org/book/podman-build.html)
- [Build System Documentation](https://doc.redox-os.org/book/build-system-reference.html)
- [Developer FAQ](https://doc.redox-os.org/book/developer-faq.html)
- [Chat/Discussions/Help](https://doc.redox-os.org/book/chat.html)

## Ecosystem

The repositories below identify the source locations used by this fork. Links in the `danimesq` namespace point to the corresponding personal forks; other links point to upstream mirrors.

| Component | Repository | Maintainer |
|---|---|---|
| Documentation | [danimesq/book (The Redox Book)](https://github.com/danimesq/book) | **@danimesq** |
| Kernel | [danimesq/kernel](https://github.com/danimesq/kernel) | **@danimesq** |
| Base system and userspace drivers | [danimesq/base](https://github.com/danimesq/base) | **@danimesq** |
| RedoxFS | [danimesq/redoxfs](https://github.com/danimesq/redoxfs) | **@danimesq** |
| C/POSIX runtime | [danimesq/relibc](https://github.com/danimesq/relibc) | **@danimesq** |
| Bootloader | [danimesq/bootloader](https://github.com/danimesq/bootloader) | **@danimesq** |
| Redoxer | [danimesq/redoxer](https://github.com/danimesq/redoxer) | **@danimesq** |
| Build system and package recipes | [danimesq/redox](https://github.com/danimesq/redox) | **@danimesq** |
| Ion shell | [danimesq/ion](https://github.com/danimesq/ion) | **@danimesq** |
| Package management utilities | [danimesq/pkgutils](https://github.com/danimesq/pkgutils) | **@danimesq** |
| User and group utilities | [danimesq/userutils](https://github.com/danimesq/userutils) | **@danimesq** |
| Additional command-line utilities | [danimesq/extrautils](https://github.com/danimesq/extrautils) | **@danimesq** |
| Orbital client library | [danimesq/orbclient](https://github.com/danimesq/orbclient) | **@danimesq** |
| Orbital desktop utilities | [danimesq/orbutils](https://github.com/danimesq/orbutils) | **@danimesq** |
| Orbital terminal | [danimesq/orbterm](https://github.com/danimesq/orbterm) | **@danimesq** |
| Desktop resources | [danimesq/orbdata](https://github.com/danimesq/orbdata) | **@danimesq** |
| Redox logos and icon artwork | [danimesq/assets](https://github.com/danimesq/assets) | **@danimesq** |
| OrbTk branding and screenshots | [danimesq/orbtk-assets](https://github.com/danimesq/orbtk-assets) | **@danimesq** |
| Games | [danimesq/games](https://github.com/danimesq/games) | **@danimesq** |
| Installer and image generation | [danimesq/installer](https://github.com/danimesq/installer) | **@danimesq** |
| Rust compiler and standard library | [danimesq/rust](https://github.com/danimesq/rust) | **@danimesq** |
| Cargo | [danimesq/cargo](https://github.com/danimesq/cargo) | **@danimesq** |
| GCC toolchain | [danimesq/gcc](https://github.com/danimesq/gcc) | **@danimesq** |
| UEFI application and driver crates | [danimesq/uefi](https://github.com/danimesq/uefi) | **@danimesq** |
| Cryptographic primitives | [danimesq/ring](https://github.com/danimesq/ring) | **@danimesq** |
| General-purpose test suite | [danimesq/acid](https://github.com/danimesq/acid) | **@danimesq** |
| Redox RFC process | [danimesq/rfcs](https://github.com/danimesq/rfcs) | **@danimesq** |
| Terminal library | [redox-os/termion](https://github.com/redox-os/termion) | Upstream |
| The Redox Book | [danimesq/book](https://github.com/danimesq/book) | **@danimesq** |
| Website | [redox-os/website](https://github.com/redox-os/website) | Upstream |

The `drivers/` directory is part of `danimesq/base`; it is not a standalone Git repository. The former standalone `redox-os/drivers` repository is archived and must not be treated as the current source for driver development.

## ARMv7 bring-up inventory

The [ARMv7 porting inventory](docs/ARMV7-PORTING.md) records the first batch of component forks identified for the Orange Pi One / Allwinner H3 effort. A fork being listed means that a GitHub fork exists; it does **not** mean that the component has already been ported, built, or tested on ARMv7.

This is an intentionally incomplete first-pass list. More repository pages remain to be reviewed, and additional projects may need to be forked and added as the inventory grows.

## What it looks like

See [Redox in Action](https://www.redox-os.org/screens/) for photos and videos.

<img alt="Redox" height="150" src="https://raw.githubusercontent.com/redox-os/website/master/static/img/screenshot/orbital-visual.png">
<img alt="Redox" height="150" src="https://raw.githubusercontent.com/redox-os/website/master/static/img/screenshot/cosmic-programs.png">
<img alt="Redox" height="150" src="https://raw.githubusercontent.com/redox-os/website/master/static/img/screenshot/cosmic-term-screenfetch.png">

<img alt="Redox" height="150" src="https://raw.githubusercontent.com/redox-os/website/master/static/img/screenshot/cosmic-edit-redox.png">
<img alt="Redox" height="150" src="https://raw.githubusercontent.com/redox-os/website/master/static/img/screenshot/image-viewer.png">


> **Terminology note:** The final screenshot below is inherited from the upstream Redox OS project and contains the terms “master” and “slave”. This legacy terminology is not part of Rdux's intended terminology and will not be used in the final Rdux implementation.

<img alt="Redox" height="150" src="https://raw.githubusercontent.com/redox-os/assets/master/screenshots/Boot.png">


## Security hardening

See the [security hardening mindset](./docs/SECURITY-HARDENING-MINDSET.md) for repository-specific threat modeling, secure engineering rules, review checklists, and evidence requirements.
