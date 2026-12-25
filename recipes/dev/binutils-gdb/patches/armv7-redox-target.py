#!/usr/bin/env python3
"""Register the ARMv7 Redox ELF target in the Binutils target tables."""

from __future__ import annotations

import re
import sys
from pathlib import Path


def insert_before(path: Path, marker: str, stanza: str, description: str) -> None:
    text = path.read_text(encoding="utf-8")
    first_line = stanza.strip().splitlines()[0].strip()
    if re.search(r"(?m)^\\s*" + re.escape(first_line), text):
        return
    if marker not in text:
        raise SystemExit(f"missing {description} insertion point in {path}")
    text = text.replace(marker, stanza + marker, 1)
    path.write_text(text, encoding="utf-8")


def insert_regex_before(path: Path, pattern: str, stanza: str, description: str) -> None:
    text = path.read_text(encoding="utf-8")
    first_line = stanza.strip().splitlines()[0].strip()
    if re.search(r"(?m)^\\s*" + re.escape(first_line), text):
        return
    match = re.search(pattern, text, flags=re.MULTILINE)
    if match is None:
        raise SystemExit(f"missing {description} insertion point in {path}")
    indent = match.group(1)
    block = "\\n".join(indent + line if line else "" for line in stanza.splitlines()) + "\\n"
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
        "  armv7-*-redox*)\\n"
        "    # Redox ARMv7 uses little-endian AArch32 EABI ELF.\\n"
        "    targ_defvec=arm_elf32_le_vec\\n"
        "    targ_selvecs=arm_elf32_be_vec\\n"
        "    ;;\\n",
        "BFD ARM target",
    )

    # GAS canonicalizes armv7 to cpu_type=arm before matching generic_target.
    insert_regex_before(
        gas,
        r"^([ \\t]*)arm-\\*-kaos\\*)",
        "arm-*-redox*) fmt=elf em=armeabi ;;",
        "GAS ARM target",
    )

    # LD and BFD match the original target triple, so retain the armv7 prefix.
    insert_regex_before(
        ld,
        r"^([ \\t]*)arm-\\*-kaos\\*)",
        "armv7-*-redox*) targ_emul=armelf ;;",
        "LD ARM target",
    )

    checks = {
        bfd: (
            "armv7-*-redox*)",
            "targ_defvec=arm_elf32_le_vec",
            "targ_selvecs=arm_elf32_be_vec",
        ),
        gas: ("arm-*-redox*) fmt=elf em=armeabi ;;",),
        ld: ("armv7-*-redox*) targ_emul=armelf ;;",),
    }
    for path, expected_items in checks.items():
        content = path.read_text(encoding="utf-8")
        for expected in expected_items:
            if expected not in content:
                raise SystemExit(f"failed to register {expected} in {path}")
        print(f"[armv7-binutils] registered {', '.join(expected_items)} in {path.relative_to(root)}")


if __name__ == "__main__":
    main()
