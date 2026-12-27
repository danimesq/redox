#!/usr/bin/env python3
"""Add missing ARMv7 Redox target cases to the pinned GCC 13.2.0 source.

The Redox GCC branch already has generic *-*-redox* handling, but its
architecture-specific dispatch lacks ARMv7. Keep this source patch local to
the reproducible Cookbook recipe and make it safe to apply repeatedly.
"""

from __future__ import annotations

import sys
from pathlib import Path


GCC_MARKER = (
    'aarch64-*-redox*)\n'
    '\ttm_file="${tm_file} elfos.h aarch64/aarch64-elf.h '
    'aarch64/aarch64-elf-raw.h redox.h newlib-stdint.h"'
)
GCC_BLOCK = """armv7-*-redox*)
\ttm_file="elfos.h arm/unknown-elf.h arm/elf.h arm/bpabi.h arm/aout.h arm/arm.h redox.h arm/redox.h newlib-stdint.h"
\ttmake_file="${tmake_file} arm/t-arm arm/t-arm-elf arm/t-bpabi"
\ttarget_cpu_cname="generic-armv7-a"
\tuse_gcc_stdint=wrap
\t;;
"""

ARMV7_REDOX_HEADER = """/* The AAPCS32 language mapping defines long double as binary64. */
#undef LONG_DOUBLE_TYPE_SIZE
#define LONG_DOUBLE_TYPE_SIZE 64
"""


def write_once(path: Path, expected: str, label: str) -> bool:
    """Create a generated target header, rejecting unexpected existing content."""
    if path.exists():
        current = path.read_text(encoding="utf-8")
        if current != expected:
            raise RuntimeError(
                f"{label}: existing target header differs from the ARMv7 ABI contract"
            )
        print(f"{label}: ARMv7 long-double ABI header already present")
        return False

    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(expected, encoding="utf-8")
    print(f"{label}: created ARMv7 long-double ABI header")
    return True


LIBGCC_MARKER = (
    'aarch64-*-redox*)\n'
    '\textra_parts="$extra_parts crtfastmath.o"'
)
LIBGCC_BLOCK = """armv7-*-redox*)
\ttmake_file="${tmake_file} arm/t-arm arm/t-elf t-fixedpoint-gnu-prefix"
\ttmake_file="${tmake_file} arm/t-bpabi t-crtfm"
\ttmake_file="${tmake_file} t-softfp-sfdf t-softfp-excl arm/t-softfp t-softfp"
\ttm_file="${tm_file} arm/bpabi-lib.h"
\tunwind_header=config/arm/unwind-arm.h
\textra_parts="${extra_parts} crtfastmath.o"
\t;;
"""


def insert_once(path: Path, marker: str, block: str, label: str) -> bool:
    """Insert a target stanza once; reject unexpected source layouts."""
    source = path.read_text(encoding="utf-8")
    target_pattern = "armv7-*-redox*)"
    if target_pattern in source:
        if block.rstrip() not in source:
            raise RuntimeError(
                f"{label}: an ARMv7 Redox stanza exists but differs from this patch"
            )
        print(f"{label}: ARMv7 Redox stanza already present")
        return False

    count = source.count(marker)
    if count != 1:
        raise RuntimeError(
            f"{label}: expected exactly one insertion marker, found {count}: {path}"
        )

    path.write_text(source.replace(marker, block + marker, 1), encoding="utf-8")
    print(f"{label}: added ARMv7 Redox stanza")
    return True


def main() -> int:
    if len(sys.argv) != 2:
        print(f"usage: {Path(sys.argv[0]).name} GCC_SOURCE_DIR", file=sys.stderr)
        return 2

    root = Path(sys.argv[1]).resolve()
    gcc_config = root / "gcc/config.gcc"
    libgcc_config = root / "libgcc/config.host"
    if not gcc_config.is_file() or not libgcc_config.is_file():
        print(f"not a GCC source tree: {root}", file=sys.stderr)
        return 2

    changed = False
    changed |= insert_once(gcc_config, GCC_MARKER, GCC_BLOCK, "gcc/config.gcc")
    changed |= insert_once(
        libgcc_config, LIBGCC_MARKER, LIBGCC_BLOCK, "libgcc/config.host"
    )
    changed |= write_once(
        root / "gcc/config/arm/redox.h", ARMV7_REDOX_HEADER, "gcc/config/arm/redox.h"
    )
    print("GCC ARMv7 Redox target patch " + ("applied" if changed else "already applied"))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
