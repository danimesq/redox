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

Use the repository that owns the implementation, not the repository whose build recipe happens to reference it:

- **Kernel-space functionality:** [redox-os/kernel](https://github.com/redox-os/kernel).
- **Userspace system components and device drivers:** [redox-os/base](https://github.com/redox-os/base), with driver sources under [base/drivers/](https://github.com/redox-os/base/tree/main/drivers).
- **Build system, recipes, packages, and integration:** this repository, [redox-os/redox](https://github.com/redox-os/redox).

The `drivers/` directory is part of `redox-os/base`; it is not a standalone Git repository. The former standalone `redox-os/drivers` repository is archived and must not be treated as the current source for driver development.

For a new userspace hardware driver, implement it in `redox-os/base/drivers/`. Update recipes or integration in this repository only as needed. For kernel-space changes, use `redox-os/kernel`.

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

The core repositories used by this fork are maintained under the `danimesq` GitHub account:

| Essential Repositories                                                               | Maintainer
|-------------------------------------------------------------------------------------------------------------|---------------------------
| [Kernel](https://github.com/danimesq/kernel)                                                               | **@danimesq**
| [Base (essential system components and drivers)](https://github.com/danimesq/base)                             | **@danimesq**
| [RedoxFS (default filesystem)](https://github.com/danimesq/redoxfs)                                          | **@danimesq**
| [relibc (C POSIX library written in Rust)](https://github.com/danimesq/relibc)                               | **@danimesq**
| [Ion (defauilt shell)](https://gitlab.redox-os.org/redox-os/ion)                                            | **@jackpot51**
| [Termion (terminal library)](https://gitlab.redox-os.org/redox-os/termion)                                  | **@jackpot51**
| [pkgutils (current package manager)](https://gitlab.redox-os.org/redox-os/pkgutils)                         | **@jackpot51**
| [Orbital (display server and window manager)](https://gitlab.redox-os.org/redox-os/orbital)                 | **@jackpot51**
| [Bootloader](https://github.com/danimesq/bootloader)                                                        | **@danimesq**
| This repo - the root of the Build System                                                                    | **@danimesq**
| [Redoxer (tool for easy Redox development on Linux)](https://gitlab.redox-os.org/redox-os/redoxer)          | **@jackpot51**
| [The Redox Book](https://gitlab.redox-os.org/redox-os/book)                                                 | **@jackpot51** **@hatred_45**
| [Website](https://gitlab.redox-os.org/redox-os/website)                                                     | **@jackpot51** **@hatred_45**

## What it looks like

See [Redox in Action](https://www.redox-os.org/screens/) for photos and videos.

<img alt="Redox" height="150" src="https://gitlab.redox-os.org/redox-os/website/-/raw/master/static/img/screenshot/orbital-visual.png">
<img alt="Redox" height="150" src="https://gitlab.redox-os.org/redox-os/website/-/raw/master/static/img/screenshot/cosmic-programs.png">
<img alt="Redox" height="150" src="https://gitlab.redox-os.org/redox-os/website/-/raw/master/static/img/screenshot/cosmic-term-screenfetch.png">

<img alt="Redox" height="150" src="https://gitlab.redox-os.org/redox-os/website/-/raw/master/static/img/screenshot/cosmic-edit-redox.png">
<img alt="Redox" height="150" src="https://gitlab.redox-os.org/redox-os/website/-/raw/master/static/img/screenshot/image-viewer.png">


> **Terminology note:** The final screenshot below is inherited from the upstream Redox OS project and contains the terms “master” and “slave”. This legacy terminology is not part of Rdux's intended terminology and will not be used in the final Rdux implementation.

<img alt="Redox" height="150" src="https://gitlab.redox-os.org/redox-os/assets/raw/master/screenshots/Boot.png">


## Security hardening

See the [security hardening mindset](./docs/SECURITY-HARDENING-MINDSET.md) for repository-specific threat modeling, secure engineering rules, review checklists, and evidence requirements. This is an engineering policy, not a security certification.
