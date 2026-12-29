#!/usr/bin/env python3
"""Small host-side regression fixtures for the production ELF contract checker."""
from __future__ import annotations
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

EHDR = struct.Struct("<16sHHIIIIIHHHHHH")
PHDR = struct.Struct("<IIIIIIII")
CHECKER = Path(__file__).with_name("check-armv7-elf.py")


def make_elf(vaddr: int, paddr: int, flags: int, entry: int | None = None) -> bytes:
    data = bytearray(0x101)
    ident = b"\x7fELF" + bytes([1, 1, 1]) + bytes(9)
    data[:EHDR.size] = EHDR.pack(ident, 2, 40, 1, entry if entry is not None else vaddr,
                                  EHDR.size, 0, 0, EHDR.size, PHDR.size, 1, 0, 0, 0)
    data[EHDR.size:EHDR.size + PHDR.size] = PHDR.pack(1, 0x100, vaddr, paddr, 1, 0x100, flags, 0x100)
    data[0x100] = 0x00
    return bytes(data)


def run(path: Path, role: str, success: bool):
    result = subprocess.run([sys.executable, str(CHECKER), str(path), role],
                            capture_output=True, text=True)
    if (result.returncode == 0) != success:
        raise SystemExit(f"ELF fixture role={role}, expected success={success}: {result.stdout}{result.stderr}")


def main():
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        cases = [
            ("kernel", "kernel", make_elf(0xF0001000, 0, 5)),
            ("qemu", "qemu-loader", make_elf(0x40100000, 0x40100000, 5)),
            ("h3", "h3-loader", make_elf(0x40100000, 0x40100000, 5)),
            ("userspace", "userspace", make_elf(0x10000, 0x10000, 5)),
        ]
        for name, role, image in cases:
            path = root / f"{name}.elf"
            path.write_bytes(image)
            run(path, role, True)
        bad_wx = root / "wx.elf"
        bad_wx.write_bytes(make_elf(0x40100000, 0x40100000, 7))
        run(bad_wx, "qemu-loader", False)
        bad_entry = root / "entry.elf"
        bad_entry.write_bytes(make_elf(0x40100000, 0x40100000, 5, 0x40110000))
        run(bad_entry, "qemu-loader", False)
        print("ARMV7_ELF_CHECKER_FIXTURES_PASS")


if __name__ == "__main__":
    main()
