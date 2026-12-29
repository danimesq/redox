#!/usr/bin/env python3
"""Regression-test the guarded, idempotent libunwind PT_ARM_EXIDX patch."""
from __future__ import annotations
import subprocess
import sys
import tempfile
from pathlib import Path

PATCH = Path(__file__).resolve().parents[1] / "recipes/dev/llvm-rt21/patch-armv7-elf-header.py"
FIXTURE = """#ifndef __ADDRESSSPACE_HPP__
#define __ADDRESSSPACE_HPP__
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#if defined(_LIBUNWIND_ARM_EHABI)
if (phdr->p_type == PT_ARM_EXIDX) {}
#endif
#endif
"""


def main():
    with tempfile.TemporaryDirectory() as directory:
        header = Path(directory) / "AddressSpace.hpp"
        header.write_text(FIXTURE, encoding="utf-8")
        for _ in range(2):
            subprocess.run([sys.executable, str(PATCH), str(header)], check=True, capture_output=True, text=True)
        patched = header.read_text(encoding="utf-8")
        if patched.count("#include <elf.h>") != 1 or patched.count("PT_ARM_EXIDX") != 1:
            raise SystemExit("ERROR: patch was not applied exactly once")
        if patched.index("#include <elf.h>") < patched.index("#include <string.h>"):
            raise SystemExit("ERROR: ELF header include was inserted at the wrong location")
        print("ARMV7_LIBUNWIND_PT_ARM_EXIDX_PATCH_FIXTURE_PASS")


if __name__ == "__main__":
    main()
