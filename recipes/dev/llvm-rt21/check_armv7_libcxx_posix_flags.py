#!/usr/bin/env python3
"""Verify the effective POSIX feature macro in LLVM libc++'s chrono compile."""

from __future__ import annotations

import json
import shlex
import sys
from pathlib import Path
from typing import Any

REQUIRED_FLAG = "-D_POSIX_C_SOURCE=200809L"
CHRONO_SUFFIX = "libcxx/src/chrono.cpp"


def validate_compile_commands(document: Any) -> int:
    """Require every libc++ chrono.cpp compile command to expose POSIX.1-2008."""
    if not isinstance(document, list):
        raise ValueError("compile_commands.json must contain a JSON array")

    matches = []
    for entry in document:
        if not isinstance(entry, dict):
            continue
        source = str(entry.get("file", "")).replace("\\", "/")
        if not source.endswith(CHRONO_SUFFIX):
            continue

        arguments = entry.get("arguments")
        if isinstance(arguments, list):
            command = [str(argument) for argument in arguments]
        else:
            raw_command = entry.get("command")
            if not isinstance(raw_command, str):
                raise ValueError(f"{CHRONO_SUFFIX}: missing command/arguments")
            command = shlex.split(raw_command)

        if REQUIRED_FLAG not in command:
            raise ValueError(
                f"{CHRONO_SUFFIX}: effective compiler command is missing "
                f"{REQUIRED_FLAG}"
            )
        matches.append(source)

    if not matches:
        raise ValueError(
            f"compile_commands.json contains no {CHRONO_SUFFIX} entry"
        )
    return len(matches)


def main() -> int:
    if len(sys.argv) != 2:
        print(f"usage: {Path(sys.argv[0]).name} compile_commands.json", file=sys.stderr)
        return 2

    path = Path(sys.argv[1])
    try:
        with path.open("r", encoding="utf-8") as stream:
            count = validate_compile_commands(json.load(stream))
    except (OSError, json.JSONDecodeError, ValueError) as error:
        print(f"ARMV7_LIBCXX_POSIX_COMPILE_FAIL: {error}", file=sys.stderr)
        return 1

    print(
        "ARMV7_LIBCXX_POSIX_COMPILE_PASS: "
        f"{count} chrono.cpp compiler command(s) contain {REQUIRED_FLAG}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
