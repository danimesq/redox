#!/usr/bin/env python3
"""Verify CLI rootfs executables and effective getty/fbcond/PTY/input prerequisites."""
from __future__ import annotations
import sys
import tomllib
from pathlib import Path


def units_at(directory: Path) -> dict:
    if not directory.is_dir():
        raise SystemExit(f"ERROR: missing unit directory: {directory}")
    units = {}
    for path in sorted(directory.iterdir()):
        if path.is_file() and path.suffix in (".service", ".target"):
            try:
                units[path.name] = tomllib.loads(path.read_text(encoding="utf-8"))
            except (OSError, tomllib.TOMLDecodeError) as exc:
                raise SystemExit(f"ERROR: invalid unit {path}: {exc}")
    return units


def require(ok: bool, message: str):
    if not ok:
        raise SystemExit("ERROR: " + message)


def main():
    if len(sys.argv) != 3:
        raise SystemExit("Usage: check-armv7-cli-rootfs.py CLI_ROOTFS_DIR INITFS_UNIT_DIR")
    root = Path(sys.argv[1])
    root_units = units_at(root / "usr/lib/init.d")
    initfs_units = units_at(Path(sys.argv[2]))

    for binary in ("ion", "kibi", "ls", "login"):
        path = root / "usr/bin" / binary
        require(path.is_file() and bool(path.stat().st_mode & 0o111), f"missing CLI executable {path}")
    for binary in ("orbital", "orblogin", "launcher"):
        require(not (root / "usr/bin" / binary).exists(), f"desktop binary {binary} is present")
    require("50_orbital.service" not in root_units, "Orbital startup unit is present in CLI profile")

    # QEMU's usb-kbd is attached to XHCI; verify the guest-side driver chain.
    for binary in ("xhcid", "usbhubd", "usbhidd"):
        path = root / "usr/lib/drivers" / binary
        require(path.is_file() and bool(path.stat().st_mode & 0o111),
                f"missing executable USB driver {path}")
    xhci_pci_table = root / "usr/lib/pcid.d/xhcid.toml"
    require(xhci_pci_table.is_file(), "XHCI PCI matching table is missing")
    xhci_pci_source = xhci_pci_table.read_text(encoding="utf-8")
    require("class = 0x0C" in xhci_pci_source and "interface = 0x30" in xhci_pci_source,
            "XHCI PCI class/interface match is missing")
    xhci_usb_table = root / "usr/lib/xhcid.d/drivers.toml"
    require(xhci_usb_table.is_file(), "XHCI USB interface driver table is missing")
    xhci_usb_source = xhci_usb_table.read_text(encoding="utf-8")
    require('"usbhubd"' in xhci_usb_source and '"usbhidd"' in xhci_usb_source,
            "XHCI does not have both hub and HID interface drivers")

    for name in ("getty@.service", "fbcond@.service", "00_ptyd.service",
                 "30_console.target", "30_getty_debug.service", "00_base.target"):
        require(name in root_units, f"missing rootfs startup unit {name}")
    console_target = root_units["30_console.target"].get("unit", {}).get("requires_weak", [])
    require("getty@2.service" in console_target, "console target does not schedule the graphical VT2 getty")
    require("30_getty_debug.service" in console_target, "console target does not schedule the debug getty")
    require("00_base.target" in console_target, "console target is missing base service readiness")
    base_target = root_units["00_base.target"].get("unit", {}).get("requires_weak", [])
    require("00_ptyd.service" in base_target, "base target does not schedule the PTY daemon")
    debug_getty = root_units["30_getty_debug.service"]
    require(debug_getty.get("service", {}).get("cmd") == "getty", "debug console does not launch getty")
    require(debug_getty.get("service", {}).get("args") == ["/scheme/debug/no-preserve", "-J"],
            "debug getty command arguments changed")
    require(debug_getty.get("service", {}).get("type") == "oneshot_async",
            "debug getty service type changed")
    switch_script = root / "usr/lib/init.d/30_console_switch"
    require(switch_script.is_file(), "minimal CLI console-switch startup script is missing")
    switch_source = switch_script.read_text(encoding="utf-8")
    require("requires_weak 30_console.target" in switch_source,
            "console-switch script does not load 30_console.target")
    require("inputd -A 2" in switch_source,
            "console-switch script does not route input to the graphical VT2")
    getty = root_units["getty@.service"]
    getty_unit, getty_service = getty.get("unit", {}), getty.get("service", {})
    weak = getty_unit.get("requires_weak", [])
    require("fbcond@$INSTANCE.service" in weak, "getty lacks its fbcond instance dependency")
    require("00_ptyd.service" in weak, "getty lacks PTY daemon dependency")
    require(getty_service.get("cmd") == "getty" and getty_service.get("args") == ["$INSTANCE"],
            "getty command or instance arguments changed")
    require(getty_service.get("type") == "oneshot_async", "getty service type changed")

    fbcond = root_units["fbcond@.service"].get("service", {})
    require(fbcond.get("cmd") == "fbcond" and fbcond.get("args") == ["$INSTANCE"],
            "fbcond command or instance arguments changed")
    require(fbcond.get("type") == {"scheme": "fbcon.$INSTANCE"},
            "fbcond no longer publishes the per-instance fbcon scheme")
    ptyd = root_units["00_ptyd.service"].get("service", {})
    require(ptyd.get("cmd") == "ptyd" and ptyd.get("type") == "notify",
            "PTY daemon must signal readiness through notify")

    for name in ("10_inputd.service", "20_graphics.target", "40_pcid-spawner-initfs.service"):
        require(name in initfs_units, f"missing InitFS input/graphics prerequisite {name}")
    inputd = initfs_units["10_inputd.service"].get("service", {})
    require(inputd.get("cmd") == "inputd" and inputd.get("type") == {"scheme": "input"},
            "InitFS inputd does not publish the input scheme")
    graphics_weak = initfs_units["20_graphics.target"].get("unit", {}).get("requires_weak", [])
    require("10_inputd.service" in graphics_weak, "graphics target no longer includes inputd")
    require(initfs_units["40_pcid-spawner-initfs.service"].get("service", {}).get("cmd") == "pcid-spawner",
            "InitFS PCI spawner command changed")
    print("ARMV7_CLI_STARTUP_GRAPH_PASS: inputd + fbcond + ptyd -> getty/login -> Ion -> Kibi")
    print("CLI desktop exclusions and generated unit dependencies validated")


if __name__ == "__main__":
    main()
