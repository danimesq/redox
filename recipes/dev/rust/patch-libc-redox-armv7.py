#!/usr/bin/env python3
"""Hide unsupported Redox ARM32 ucontext declarations without inventing an ABI."""
from __future__ import annotations
import json, os, shlex, subprocess, sys
from pathlib import Path

ALIAS = "pub type ucontext_t = ucontext;"
STRUCT = "    pub struct ucontext {"
CFG = '#[cfg(not(target_arch = "arm"))]'
COMMENT = ("// Redox ARMv7 has no published POSIX ucontext/mcontext ABI. The kernel's\n"
           "// InterruptStack is an internal exception frame, not a ucontext_t layout.\n")


def patch_module(path: Path) -> bool:
    lines = path.read_text(encoding="utf-8").splitlines(keepends=True)
    if sum(ALIAS in line for line in lines) != 1 or sum(STRUCT in line for line in lines) != 1:
        raise ValueError(f"unexpected Redox ucontext declarations in {path}")

    def guarded(index: int) -> bool:
        i = index - 1
        while i >= 0 and lines[i].lstrip().startswith("//"):
            i -= 1
        return i >= 0 and lines[i].strip() == CFG

    ai = next(i for i, line in enumerate(lines) if ALIAS in line)
    si = next(i for i, line in enumerate(lines) if STRUCT in line)
    ag, sg = guarded(ai), guarded(si)
    if ag != sg:
        raise ValueError(f"partial ucontext patch already present in {path}")
    if ag:
        print(f"ARMV7_REDOX_LIBC_UCONTEXT_ALREADY_PATCHED: {path}")
        return False
    lines.insert(ai, COMMENT + CFG + "\n")
    si += 1
    lines.insert(si, COMMENT + CFG + "\n")
    path.write_text("".join(lines), encoding="utf-8")
    print(f"ARMV7_REDOX_LIBC_UCONTEXT_DISABLED: {path}")
    return True


def locate_libc(source: Path) -> Path:
    """Resolve exactly the locked libc crate selected for the Rust sysroot."""
    manifest = source / "library/sysroot/Cargo.toml"
    if not manifest.is_file():
        raise FileNotFoundError(f"missing Rust sysroot manifest: {manifest}")
    cargo = shlex.split(os.environ.get("CARGO", "cargo"))
    cargo_toolchain = os.environ.get("ARMV7_RUST_CARGO_TOOLCHAIN", "nightly-2026-05-24")
    # Force the pinned host Cargo. The build environment's RUSTUP_TOOLCHAIN can
    # point at the incomplete ARM prefix, causing the rustup shim to fall back
    # to stable Cargo, which rejects the sysroot's public-dependency feature.
    # The integration workflow installs this exact nightly before the prefix build.
    #
    # Do not pass --filter-platform: Cargo implements that option by querying
    # rustc --print=cfg for the requested target. Stage 0 predates
    # armv7-unknown-redox and would fail before this source patch can run.
    # Without the filter, metadata includes packages from all target platforms.
    command = cargo + [f"+{cargo_toolchain}", "metadata", "--format-version", "1",
                       "--locked", "--manifest-path", str(manifest)]
    print(f"ARMV7_REDOX_LIBC_CARGO_TOOLCHAIN: {cargo_toolchain}")
    print("ARMV7_REDOX_LIBC_METADATA: resolving locked sysroot dependencies across all target platforms")
    result = subprocess.run(command, cwd=source, check=True, stdout=subprocess.PIPE,
                            text=True, encoding="utf-8")
    metadata = json.loads(result.stdout)
    matches = [p for p in metadata.get("packages", [])
               if p.get("name") == "libc" and p.get("version") == "0.2.192"
               and str(p.get("source", "")).startswith("registry+")]
    if len(matches) != 1:
        raise RuntimeError(f"expected one registry libc 0.2.192; found {len(matches)}")
    module = Path(matches[0]["manifest_path"]).resolve().parent / "src/unix/redox/mod.rs"
    if not module.is_file():
        raise FileNotFoundError(f"resolved libc Redox module is missing: {module}")
    print(f"ARMV7_REDOX_LIBC_RESOLVED: {module}")
    return module


def main() -> int:
    if len(sys.argv) != 2:
        print(f"usage: {Path(sys.argv[0]).name} RUST_SOURCE_ROOT", file=sys.stderr)
        return 2
    try:
        patch_module(locate_libc(Path(sys.argv[1]).resolve()))
    except (OSError, RuntimeError, ValueError, json.JSONDecodeError,
            subprocess.CalledProcessError) as error:
        print(f"ARMV7_REDOX_LIBC_UCONTEXT_PATCH_FAIL: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
