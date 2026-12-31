#!/usr/bin/env python3
"""Test the target-scoped libc++ POSIX flags and ARM EHABI header patch."""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RECIPE = ROOT / "recipes/dev/llvm-rt21/recipe.toml"
PATCHER = ROOT / "recipes/dev/llvm-rt21/patch-armv7-elf-header.py"


def check_recipe() -> None:
    text = RECIPE.read_text(encoding="utf-8")
    guard = 'if [ "${TARGET}" = "armv7-unknown-redox" ]; then'
    if text.count(guard) < 2:
        raise SystemExit("expected ARMv7 guards for EHABI patching and libc++ feature flags")
    required_flags = (
        '-DLIBCXX_ADDITIONAL_COMPILE_FLAGS="-D__redox__;-D_POSIX_C_SOURCE=200809L"',
        "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON",
    )
    flag_start = text.rfind(guard)
    build_call = text.find("cookbook_cmake", flag_start)
    if build_call < 0:
        raise SystemExit("cookbook_cmake must follow the ARMv7 libc++ feature-flag guard")
    flag_guard = text[flag_start:build_call]
    for flag in required_flags:
        if flag not in flag_guard:
            raise SystemExit(f"ARMv7 libc++ flag guard is missing: {flag}")
    if "libcxx/src/chrono.cpp" in flag_guard:
        raise SystemExit("do not hard-code a single source file into the build flags")
    print("ARMV7_LIBCXX_POSIX_RECIPE_PASS")


def check_patch_idempotency() -> None:
    if not PATCHER.is_file():
        raise SystemExit("missing ARMv7 EHABI ELF-header patch helper")
    with tempfile.TemporaryDirectory(prefix="armv7-ehabi-patch-") as temporary:
        fixture = Path(temporary) / "AddressSpace.hpp"
        fixture.write_text(
            "#include <string.h>\n"
            "constexpr unsigned int arm_exidx = PT_ARM_EXIDX;\n",
            encoding="utf-8",
        )
        subprocess.run([sys.executable, str(PATCHER), str(fixture)], check=True)
        patched = fixture.read_text(encoding="utf-8")
        expected = (
            "#if defined(_LIBUNWIND_ARM_EHABI) && defined(__ELF__)\n"
            "#include <elf.h>\n"
            "#endif\n"
        )
        if patched.count(expected) != 1:
            raise SystemExit("EHABI patch did not add exactly one conditional elf.h include")
        subprocess.run([sys.executable, str(PATCHER), str(fixture)], check=True)
        if fixture.read_text(encoding="utf-8") != patched:
            raise SystemExit("EHABI patch is not idempotent")
    print("ARMV7_LIBUNWIND_ELF_HEADER_IDEMPOTENCY_PASS")


if __name__ == "__main__":
    check_recipe()
    check_patch_idempotency()
