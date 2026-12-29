#!/usr/bin/env python3
"""Verify generated InitFS unit dependencies and effective graphics/rootfs order."""
from __future__ import annotations
import sys
import tomllib
from pathlib import Path


def load_units(directory: Path) -> dict:
    if not directory.is_dir():
        raise SystemExit(f"ERROR: missing generated unit directory: {directory}")
    result = {}
    for path in sorted(directory.iterdir()):
        if path.is_file() and path.suffix in (".service", ".target"):
            try:
                result[path.name] = tomllib.loads(path.read_text(encoding="utf-8"))
            except (OSError, tomllib.TOMLDecodeError) as exc:
                raise SystemExit(f"ERROR: invalid unit {path}: {exc}")
    return result


def require(condition: bool, message: str):
    if not condition:
        raise SystemExit("ERROR: " + message)


def main():
    if len(sys.argv) != 2:
        raise SystemExit("Usage: check-armv7-initfs-order.py GENERATED_INITFS_UNIT_DIR")
    units = load_units(Path(sys.argv[1]))
    names = ("40_pcid-spawner-initfs.service", "50_rootfs.service",
             "50_armv7-gfx-smoke.service", "90_initfs.target")
    require(all(name in units for name in names), "one or more graphics/rootfs units are missing")
    pcid = units[names[0]].get("service", {})
    require(pcid.get("cmd") == "pcid-spawner", "InitFS PCI spawner command is not pcid-spawner")
    require("--wait-for-storage" in pcid.get("args", []), "PCI spawner does not wait for storage readiness")

    rootfs = units[names[1]]
    root_unit = rootfs.get("unit", {})
    require(rootfs.get("service", {}).get("cmd") == "redoxfs", "rootfs unit does not launch redoxfs")
    require(names[0] in root_unit.get("requires", []), "rootfs lacks a strong PCI/storage readiness dependency")
    require(names[0] not in root_unit.get("requires_weak", []), "rootfs PCI dependency was weakened")

    smoke = units[names[2]]
    require(smoke.get("service", {}).get("cmd") == "drawbench", "graphics smoke does not run drawbench")
    require(smoke.get("service", {}).get("args") == ["--smoke"], "graphics smoke args changed")
    require(smoke.get("service", {}).get("type") == "oneshot", "graphics smoke must be a blocking oneshot")
    require(names[0] in smoke.get("unit", {}).get("requires_weak", []),
            "graphics smoke is not ordered behind PCI driver startup")

    weak = units[names[3]].get("unit", {}).get("requires_weak", [])
    expected = [names[1], names[2]]
    require(weak == expected, f"90_initfs.target weak-dependency declaration changed: {weak!r}")
    # Base's UnitStore reverses declaration order when sequencing weak edges.
    effective = list(reversed(weak))
    require(effective.index(names[2]) < effective.index(names[1]),
            "drawbench would execute after the rootfs transition")
    print("ARMV7_INITFS_DEPENDENCY_GRAPH_PASS: pcid-spawner(storage-ready) -> drawbench(oneshot) -> rootfs -> initfs-finalized")
    print("effective_90_initfs_order=" + " -> ".join(effective))


if __name__ == "__main__":
    main()
