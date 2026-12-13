# Repository Guidance

## Build-system ownership

This repository owns the Redox OS build system, recipes, packages, and operating-system integration.

Component source ownership:
- `redox-os/kernel`: kernel-space mechanisms and interfaces.
- `redox-os/base`: essential userspace system components, userspace device drivers, driver libraries, and hardware-facing userspace services.
- `redox-os/redox` (this repository): build orchestration, recipes, packages, and integration. A recipe referencing a component does not make this repository the source owner of that component.

## Driver repository warning

The canonical source for Redox userspace drivers is `redox-os/base`, inside its `drivers/` directory. The directory is part of the `base` repository, not a standalone repository.

The former standalone `redox-os/drivers` repository is archived. Do not direct current driver development there, and do not infer repository ownership from a search result or directory name alone.

For a new userspace driver, implement it in `redox-os/base/drivers/`, then update the relevant build integration here only when the build system requires it. For kernel-space functionality, work in `redox-os/kernel`.

Prefer current recipes and current source repositories over stale search results and historical references.
