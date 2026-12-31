#!/usr/bin/env python3
"""Idempotently include Relibc's ELF constants for ARM EHABI libunwind."""
from __future__ import annotations

import sys
from pathlib import Path

ANCHOR = "#include <string.h>\n"
BLOCK = "#if defined(_LIBUNWIND_ARM_EHABI) && defined(__ELF__)\n#include <elf.h>\n#endif\n"


def patch(path: Path) -> None:
    source = path.read_text(encoding="utf-8")
    if BLOCK in source:
        print(f"ARMV7_LIBUNWIND_ELF_HEADER_ALREADY_PATCHED: {path}")
        return
    if source.count(ANCHOR) != 1:
        raise SystemExit(f"ERROR: expected one {ANCHOR.strip()} anchor in {path}")
    if "PT_ARM_EXIDX" not in source:
        raise SystemExit(f"ERROR: {path} no longer references PT_ARM_EXIDX; review upstream before patching")
    path.write_text(source.replace(ANCHOR, ANCHOR + BLOCK, 1), encoding="utf-8")
    print(f"ARMV7_LIBUNWIND_ELF_HEADER_PATCHED: {path}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: patch-armv7-elf-header.py LIBUNWIND_ADDRESS_SPACE_HPP")
    patch(Path(sys.argv[1]))
