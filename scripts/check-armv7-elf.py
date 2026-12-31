#!/usr/bin/env python3
"""Validate ELF32/ARM headers, PT_LOAD ranges, permissions and platform windows."""
from __future__ import annotations
import argparse
import json
import struct
import sys
from pathlib import Path

EHDR = struct.Struct("<16sHHIIIIIHHHHHH")
PHDR = struct.Struct("<IIIIIIII")
PT_LOAD, ET_EXEC, ET_DYN, EM_ARM = 1, 2, 3, 40
PF_X, PF_W, PF_R = 1, 2, 4
PAGE, U32_END = 0x1000, 1 << 32


def fail(message: str) -> None:
    raise SystemExit("ERROR: " + message)


def validate(path: Path, role: str) -> dict:
    raw = path.read_bytes()
    if len(raw) < EHDR.size:
        fail(f"{path}: truncated ELF header")
    (ident, e_type, machine, version, entry, phoff, _shoff, _flags,
     ehsize, phentsize, phnum, _shentsize, _shnum, _shstrndx) = EHDR.unpack_from(raw)
    if ident[:4] != b"\x7fELF":
        fail(f"{path}: invalid ELF magic")
    if ident[4] != 1 or ident[5] != 1 or ident[6] != 1:
        fail(f"{path}: expected ELF32 little-endian current-version image")
    if machine != EM_ARM:
        fail(f"{path}: expected EM_ARM, got e_machine={machine}")
    if version != 1 or ehsize != EHDR.size or phentsize != PHDR.size:
        fail(f"{path}: unsupported ELF/header/program-header layout")
    allowed_types = (ET_EXEC, ET_DYN) if role == "userspace" else (ET_EXEC,)
    if e_type not in allowed_types:
        fail(f"{path}: ELF type {e_type} is invalid for role {role}")
    if phnum == 0 or phnum > 256 or phoff < ehsize or phoff + phnum * phentsize > len(raw):
        fail(f"{path}: invalid or out-of-bounds program-header table")

    loads = []
    for index in range(phnum):
        p_type, off, va, pa, filesz, memsz, flags, align = PHDR.unpack_from(raw, phoff + index * phentsize)
        if p_type != PT_LOAD:
            continue
        if not memsz or filesz > memsz or off + filesz > len(raw):
            fail(f"{path}: PT_LOAD[{index}] has an invalid file/memory range")
        if va + memsz > U32_END:
            fail(f"{path}: PT_LOAD[{index}] virtual range overflows AArch32")
        load_address = pa if pa else va
        if load_address + memsz > U32_END:
            fail(f"{path}: PT_LOAD[{index}] load range overflows AArch32")
        if align not in (0, 1):
            if align & (align - 1):
                fail(f"{path}: PT_LOAD[{index}] p_align is not a power of two")
            if va % align != off % align:
                fail(f"{path}: PT_LOAD[{index}] violates p_vaddr/p_offset congruence")
            check_align = min(align, PAGE)
            if load_address % check_align != off % check_align:
                fail(f"{path}: PT_LOAD[{index}] load address is not congruent with p_offset")
        if not flags & PF_R:
            fail(f"{path}: PT_LOAD[{index}] is not readable")
        if flags & PF_W and flags & PF_X:
            fail(f"{path}: PT_LOAD[{index}] is writable and executable (W+X)")
        loads.append({"index": index, "offset": off, "vaddr": va, "paddr": pa,
                      "load_address": load_address, "filesz": filesz,
                      "memsz": memsz, "flags": flags, "align": align})
    if not loads:
        fail(f"{path}: no PT_LOAD segments")

    def reject_overlap(ranges, label):
        ordered = sorted(ranges)
        for left, right in zip(ordered, ordered[1:]):
            if right[0] < left[1]:
                fail(f"{path}: PT_LOAD[{left[2]}] overlaps PT_LOAD[{right[2]}] in {label}")

    reject_overlap([(x["vaddr"], x["vaddr"] + x["memsz"], x["index"]) for x in loads], "virtual memory")
    if role != "kernel":
        reject_overlap([(x["load_address"], x["load_address"] + x["memsz"], x["index"]) for x in loads], "load memory")

    exec_loads = [x for x in loads if x["flags"] & PF_X]
    if entry and not any(x["vaddr"] <= entry < x["vaddr"] + x["memsz"] for x in exec_loads):
        fail(f"{path}: entry 0x{entry:08x} is not inside an executable PT_LOAD")
    if role != "userspace" and not entry:
        fail(f"{path}: zero entry point is invalid for a production ELF")

    if role == "kernel":
        first_page = min(x["vaddr"] & ~(PAGE - 1) for x in loads)
        if first_page != 0xF0001000:
            fail(f"{path}: first page-rounded PT_LOAD must be 0xF0001000, got 0x{first_page:08x}")
        if any(x["vaddr"] < 0xF0000000 for x in loads):
            fail(f"{path}: kernel PT_LOAD escaped the 0xF0000000 high-half window")
    elif role in ("qemu-loader", "h3-loader"):
        start, end = (0x40100000, 0x48000000) if role == "qemu-loader" else (0x40100000, 0x42000000)
        for x in loads:
            for label, address in (("VMA", x["vaddr"]), ("load", x["load_address"])):
                if address < start or address + x["memsz"] > end:
                    fail(f"{path}: PT_LOAD[{x['index']}] {label} interval is outside {role} RAM")
    elif role == "userspace":
        if any(x["vaddr"] >= 0x80000000 for x in loads):
            fail(f"{path}: userspace PT_LOAD escaped lower-half address space")
    else:
        fail("unknown ELF role: " + role)

    return {"file": str(path), "role": role, "class": "ELF32", "machine": "ARM",
            "entry": f"0x{entry:08x}", "segments": loads,
            "executable_segments": len(exec_loads), "wx_segments": 0}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("elf", type=Path)
    parser.add_argument("role", choices=("kernel", "qemu-loader", "h3-loader", "userspace"))
    parser.add_argument("--evidence", type=Path)
    args = parser.parse_args()
    if not args.elf.is_file() or not args.elf.stat().st_size:
        fail(f"missing or empty ELF: {args.elf}")
    result = validate(args.elf, args.role)
    output = json.dumps(result, indent=2, sort_keys=True) + "\n"
    if args.evidence:
        args.evidence.write_text(output, encoding="utf-8")
    print(f"ARMV7_ELF_CONTRACT_PASS role={args.role} entry={result['entry']} PT_LOAD={len(result['segments'])} W+X=0")


if __name__ == "__main__":
    try:
        main()
    except (OSError, struct.error, ValueError) as exc:
        fail(str(exc))
