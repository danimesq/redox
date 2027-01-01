#!/usr/bin/env python3
"""Unit tests for the ARMv7 libc++ effective compile-command checker."""

import sys
from pathlib import Path

# The checker lives beside the LLVM runtime recipe, not in this test directory.
sys.path.insert(
    0,
    str(Path(__file__).resolve().parents[1] / "recipes/dev/llvm-rt21"),
)
from check_armv7_libcxx_posix_flags import validate_compile_commands

GOOD_COMMAND = (
    "clang++ --target=armv7-unknown-redox "
    "-D__redox__ -D_POSIX_C_SOURCE=200809L -std=c++23 "
    "-c /build/libcxx/src/chrono.cpp"
)


def must_reject(document, description):
    try:
        validate_compile_commands(document)
    except ValueError:
        return
    raise SystemExit(f"expected checker to reject {description}")


def main():
    # Exercise both compile_commands.json representations.
    count = validate_compile_commands([
        {
            "file": "/build/libcxx/src/chrono.cpp",
            "command": GOOD_COMMAND,
        },
        {
            "file": "libcxx/src/chrono.cpp",
            "arguments": [
                "clang++",
                "-D__redox__",
                "-D_POSIX_C_SOURCE=200809L",
                "-std=c++23",
                "-c",
                "libcxx/src/chrono.cpp",
            ],
        },
    ])
    if count != 2:
        raise SystemExit(f"expected two chrono commands, got {count}")

    must_reject(
        [{
            "file": "/build/libcxx/src/chrono.cpp",
            "command": "clang++ -D_POSIX_C_SOURCE=200809L -std=c++23 "
            "-c /build/libcxx/src/chrono.cpp",
        }],
        "chrono.cpp without the Redox target macro",
    )
    must_reject(
        [{
            "file": "/build/libcxx/src/chrono.cpp",
            "command": "clang++ -D__redox__ -std=c++23 "
            "-c /build/libcxx/src/chrono.cpp",
        }],
        "chrono.cpp without the POSIX feature macro",
    )
    must_reject(
        [{"file": "/build/libcxx/src/any.cpp", "command": GOOD_COMMAND}],
        "a compile database without chrono.cpp",
    )
    print("ARMV7_LIBCXX_TARGET_AND_POSIX_CHECKER_TEST_PASS")


if __name__ == "__main__":
    main()
