# Redox OS build system security hardening mindset

**Status:** Engineering policy for this repository's build orchestration, recipes, packages, and OS integration. This document does not certify the complete operating system.

## Scope and ownership

This repository owns build orchestration, cookbook recipes, package composition, image generation, and operating-system integration. It does not own every component referenced by a recipe. Kernel-space code belongs in kernel; essential userspace components and userspace drivers belong in base, including base/drivers. Keep security fixes in the repository that owns the implementation, then update recipes or integration here when required.

The build system is a security boundary: it downloads and builds source, executes recipe commands, handles credentials and caches, creates filesystem images, and may run inside Podman or on a developer host. A compromised dependency, malicious archive, poisoned cache, unsafe recipe, or untrusted build input can affect the resulting OS image.

## Core rules

1. **Treat the build as code execution.** Recipes, scripts, Makefiles, container definitions, bootstrap scripts, and downloaded source execute with build-environment privileges.
2. **Pin and verify inputs.** Prefer immutable revisions and cryptographic checksums/signatures where available. Record source URLs, revisions, patches, toolchain versions, and artifact provenance.
3. **Minimize build privileges.** Prefer isolated, disposable, rootless Podman builds. Avoid privileged containers and broad device access.
4. **Constrain scripts and recipes.** Quote shell variables, validate user-controlled arguments, use safe temporary directories, avoid unsafe globbing/path concatenation, and make destructive targets explicit.
5. **Protect secrets.** Never put tokens, passwords, signing keys, or private credentials in recipes, logs, image layers, caches, command-line arguments, or committed configuration.
6. **Validate archives and paths.** Reject traversal, absolute paths, symlink escapes, duplicate/conflicting entries, and unexpected file types when unpacking or creating images.
7. **Make artifacts reproducible and traceable.** Record exact inputs and build environment. Separate development artifacts from release artifacts.
8. **Fail closed.** A failed download, checksum, patch, build step, or validation must stop the relevant target. Do not let stale artifacts masquerade as successful outputs.
9. **Review CI as production infrastructure.** Minimize workflow permissions, pin third-party actions where possible, and never expose secrets to untrusted pull-request code.
10. **Keep ownership boundaries intact.** Do not patch mirrored or stale component source when the maintained implementation lives elsewhere.

## Build-system-specific attack surfaces

### Cookbook recipes and source repositories
- Review source URL, revision, checksum, patches, build commands, install paths, and environment inheritance for every recipe.
- Prefer immutable commit/tag references and verify downloaded artifacts. If upstream has no signature, record the limitation and use a pinned digest.
- Treat source archives, submodules, generated code, compiler plugins, and build-time tools as executable supply-chain inputs.
- Ensure patches apply to the expected source revision and fail loudly when context changes.
- Prevent recipes from writing outside staging/install roots or overwriting host files.

### Shell scripts, Makefiles, and bootstrap
- Validate architecture/configuration/target arguments; do not interpolate untrusted values into shell commands.
- Quote variables, use safe temporary files, clean up with traps, and avoid parsing command output as shell code.
- Review clean, distclean, rebuild, repo_clean, and image-generation targets for path safety and accidental host deletion. Destructive targets must operate only inside canonical build directories.
- Avoid curl-to-shell, unverified bootstrap binaries, and implicit PATH resolution for security-critical tools.
- Ensure environment variables cannot redirect output or tool execution to attacker-controlled locations without validation.

### Podman and build isolation
- Prefer rootless containers with minimal mounts and capabilities. Use read-only source mounts when possible and dedicated writable build/output volumes.
- Do not expose host sockets or credentials to recipe execution. Keep network access disabled or restricted after dependencies are fetched when practical.
- Pin container images by digest for release builds. Treat caches as untrusted unless tied to verified inputs.

### Package and image construction
- Validate package metadata, file ownership, permissions, symlinks, and destination paths before creating filesystem images.
- Prevent package collisions and unintended replacement of boot-critical files. Record provenance of kernel, bootloader, initfs, and filesystem tools.
- Keep encryption and signing keys outside image layers and generated artifacts.
- Test image creation/extraction against malformed paths, oversized files, sparse files, and unexpected metadata.

### CI, release, and provenance
- Use least-privilege CI tokens and explicit workflow permissions. Separate pull-request validation from release/publish jobs.
- Never expose secrets to untrusted fork pull requests or unreviewed recipe code.
- Pin actions and external tools to reviewed versions or immutable references where feasible.
- Preserve provenance logs without printing credentials. Generate checksums and release manifests for published images.
- Verify that release artifacts correspond to intended source commit, toolchain, recipe set, and configuration.

## Cross-repository coordination

When a recipe references a component, confirm its canonical source repository and revision. Current ownership:
- Kernel-space mechanisms and interfaces: redox-os/kernel.
- Essential userspace components, userspace drivers, and driver libraries: redox-os/base, including base/drivers.
- Build system, recipes, packages, and OS integration: this repository.
- RedoxFS and bootloader: their respective maintained component repositories.

A component security finding must be fixed and tested at its source. This repository then updates the pinned revision, patches, package metadata, or integration logic. A recipe-level workaround does not prove the underlying component is fixed.

## Review checklist

- [ ] Source inputs and toolchains are pinned and verified, or gaps are documented.
- [ ] Recipes and scripts are reviewed as executable code with least privilege.
- [ ] Shell arguments, paths, temporary directories, and destructive targets are safe.
- [ ] Podman builds avoid unnecessary privileges, host mounts, and credential exposure.
- [ ] Archives and package paths are checked for traversal and symlink escapes.
- [ ] Build caches cannot silently substitute unverified artifacts.
- [ ] CI permissions are minimal and secrets are isolated from untrusted code.
- [ ] Release images have provenance manifests and checksums.
- [ ] Component vulnerabilities are fixed in the owning repository and source pins are updated here.
- [ ] Build success, emulator boot, physical hardware, and release validation are separate evidence.

## Evidence discipline

Use **implemented**, **CI-tested**, **reproducible-build-tested**, **QEMU-tested**, **physical-hardware-tested**, and **not yet validated** precisely. A successful cookbook build does not prove the resulting image is secure. A pinned dependency is not automatically trustworthy; a checksum is not a signature; a container is not a sandbox if it receives host secrets or privileged mounts.

For every finding, record the affected recipe/input, trust boundary, violated invariant, impact, reproduction, mitigation, regression check, source provenance, and remaining risk.
