# Repository Guidance

## Build-system ownership

This repository owns the Redox OS build system, recipes, packages, and operating-system integration.

Component source ownership:
- `danimesq/kernel`: kernel-space mechanisms and interfaces.
- `danimesq/base`: essential userspace system components, userspace device drivers, driver libraries, and hardware-facing userspace services.
- `danimesq/redox` (this repository): build orchestration, recipes, packages, and integration. A recipe referencing a component does not make this repository the source owner of that component.
- `danimesq/redoxfs`: the Redox filesystem implementation.
- `danimesq/relibc`: the Redox C/POSIX runtime.
- `danimesq/bootloader`: the Redox bootloader implementation.
- `danimesq/redoxer`: the Redox development/toolchain helper; it is not the OS image builder.

## Driver repository warning

The canonical source for Redox userspace drivers is `danimesq/base`, inside its `drivers/` directory. The directory is part of the `base` repository, not a standalone repository.

The former standalone `redox-os/drivers` repository is archived. Do not direct current driver development there, and do not infer repository ownership from a search result or directory name alone.

For a new userspace driver, implement it in `danimesq/base/drivers/`, then update the relevant build integration here only when the build system requires it. For kernel-space functionality, work in `danimesq/kernel`.

Prefer the `danimesq` component forks listed in the repository README over their upstream GitLab remotes. Repositories without a maintained fork should use their official upstream GitHub mirror where available.
