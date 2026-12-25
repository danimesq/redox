#!/usr/bin/env python3
"""Add the ARMv7 Redox ELF target to the three Binutils target tables."""

from __future__ import annotations

import re
import sys
from pathlib import Path


def insert_before(path: Path, marker: str, stanza: str, description: str) -> None:
    text = path.read_text(encoding="utf-8")
    first_line = stanza.strip().splitlines()[0].strip()
    if re.search(r"(?m)^\s*" + re.escape(first_line), text):
        return
    if marker not in text:
        raise SystemExit(f"missing {description} insertion point in {path}")
    text = text.replace(marker, stanza + marker, 1)
    path.write_text(text, encoding="utf-8")


def insert_regex_before(path: Path, pattern: str, stanza: str, description: str) -> None:
    text = path.read_text(encoding="utf-8")
    if re.search(r"(?m)^\s*" + re.escape(stanza.strip().splitlines()[0].strip()), text):
        return
    match = re.search(pattern, text, flags=re.MULTILINE)
    if match is None:
        raise SystemExit(f"missing {description} insertion point in {path}")
    indent = match.group(1)
    block = "\n".join(indent + line if line else "" for line in stanza.splitlines()) + "\n"
    text = text[:match.start()] + block + text[match.start():]
    path.write_text(text, encoding="utf-8")


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: armv7-redox-target.py BINUTILS_SOURCE")
    root = Path(sys.argv[1])
    bfd = root / "bfd/config.bfd"
    gas = root / "gas/configure.tgt"
    ld = root / "ld/configure.tgt"

    insert_before(
        bfd,
        "  arm-*-kaos*)",
        "  armv7-*-redox*)\n"
        "    # Redox ARMv7 uses little-endian AArch32 EABI ELF.\n"
        "    targ_defvec=bfd_elf32_littlearm_vec\n"
        "    targ_selvecs=bfd_elf32_bigarm_vec\n"
        "    ;;\n",
        "BFD ARM target",
    )

    insert_regex_before(
        gas,
        r"^([ \t]*)arm-\*-elf\).*fmt=elf.*;;",
        "armv7-*-redox*) fmt=elf em=armeabi ;;",
        "GAS ARM target",
    )

    insert_regex_before(
        ld,
        r"^([ \t]*)arm-\*-elf\s*\|\s*arm\*-\*-eabi\*\)",
        "armv7-*-redox*) targ_emul=armelf ;;",
        "LD ARM target",
    )

    checks = {
        bfd: "armv7-*-redox*)",
        gas: "armv7-*-redox*)",
        ld: "armv7-*-redox*)",
    }
    for path, expected in checks.items():
        content = path.read_text(encoding="utf-8")
        if expected not in content:
            raise SystemExit(f"failed to register {expected} in {path}")
        print(f"[armv7-binutils] registered {expected} in {path.relative_to(root)}")


if __name__ == "__main__":
    main()
