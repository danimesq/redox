#!/usr/bin/env python3
"""Build synthetic unit/rootfs fixtures and exercise both ARMv7 graph validators."""
from __future__ import annotations
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def write(path: Path, data: str, executable: bool = False):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(data, encoding="utf-8")
    if executable:
        path.chmod(0o755)




def check_cli_input_route_readiness() -> None:
    runner_path = ROOT / "scripts/test-armv7-cli-console-qemu.sh"
    source = runner_path.read_text(encoding="utf-8")
    required = (
        '"$ROOT_DIR/usr/lib/init.d/30_console_switch"',
        "for raw_path in sys.argv[1:3]:",
        "route_path = pathlib.Path(sys.argv[3])",
        "helper_path = route_path.parents[2] / \"bin\" / \"armv7-cli-input-route\"",
        "helper_source = (",
        "test -e /scheme/fbcon.2 && inputd -A 2 && ",
        "helper_path.chmod(0o755)",
        'route_command = "inputd -A 2"',
        "ARMV7_CLI_INPUT_ROUTE_READY vt=2",
        'wait_for_marker "ARMV7_CLI_INPUT_ROUTE_READY vt=2" 120',
    )
    for item in required:
        if item not in source:
            raise SystemExit(f"CLI QEMU runner is missing input-route readiness contract: {item}")
    if source.index('wait_for_marker "ARMV7_CLI_INPUT_ROUTE_READY vt=2" 120') > source.index('text("user")'):
        raise SystemExit("CLI runner sends the username before inputd confirms VT2 routing")
    print("ARMV7_CLI_INPUT_ROUTE_READINESS_CONTRACT_PASS")



def check_qemu_timeout_budgets() -> None:
    gpu_path = ROOT / "scripts/test-armv7-virtio-gpu-qemu.sh"
    cli_path = ROOT / "scripts/test-armv7-cli-console-qemu.sh"
    workflow_path = ROOT / ".github/workflows/armv7-h3-userspace.yml"
    gpu = gpu_path.read_text(encoding="utf-8")
    cli = cli_path.read_text(encoding="utf-8")
    workflow = workflow_path.read_text(encoding="utf-8")

    def default_timeout(source: str) -> int:
        match = re.search(r"^QEMU_TIMEOUT=\\$\\{QEMU_TIMEOUT:-(\\d+)\\}$", source, re.MULTILINE)
        if not match:
            raise SystemExit("QEMU runner is missing its numeric default timeout")
        return int(match.group(1))

    def marker_waits(source: str) -> list[int]:
        values = [int(value) for value in re.findall(r'^wait_for_marker ".+" (\\d+)        root = Path(tmp)
        initfs = root / "initfs-units"

        units = {
            "10_inputd.service": '[service]\ncmd = "inputd"\ntype = { scheme = "input" }\n',
            "20_graphics.target": '[unit]\nrequires_weak = ["10_inputd.service"]\n',
            "40_hwd.service": '[service]\ncmd = "hwd"\ntype = "notify"\n',
            "40_pcid-spawner-initfs.service": '[service]\ncmd = "pcid-spawner"\nargs = ["--initfs", "--wait-for-storage"]\ntype = "oneshot"\n',
            "40_drivers.target": '[unit]\nrequires_weak = ["40_hwd.service", "40_pcid-spawner-initfs.service"]\n',
            "50_rootfs.service": '[unit]\nrequires = ["40_pcid-spawner-initfs.service"]\n[service]\ncmd = "redoxfs"\ntype = "oneshot"\n',
            "50_armv7-gfx-smoke.service": '[unit]\nrequires_weak = ["40_pcid-spawner-initfs.service"]\n[service]\ncmd = "drawbench"\nargs = ["--smoke"]\ntype = "oneshot"\n',
            "90_initfs.target": '[unit]\nrequires_weak = ["50_rootfs.service", "50_armv7-gfx-smoke.service"]\n',
        }
        for name, content in units.items():
            write(initfs / name, content)

        subprocess.run(
            [sys.executable, str(ROOT / "scripts/check-armv7-initfs-order.py"), str(initfs)],
            check=True,
        )

        cli = root / "cli-rootfs"
        cli_units = {
            "getty@.service": '[unit]\nrequires_weak = ["fbcond@$INSTANCE.service", "00_ptyd.service"]\n[service]\ncmd = "getty"\nargs = ["$INSTANCE"]\ntype = "oneshot_async"\n',
            "fbcond@.service": '[service]\ncmd = "fbcond"\nargs = ["$INSTANCE"]\ntype = { scheme = "fbcon.$INSTANCE" }\n',
            "00_ptyd.service": '[service]\ncmd = "ptyd"\ntype = "notify"\n',
            "30_console.target": '[unit]\nrequires_weak = ["00_base.target", "30_getty_debug.service", "getty@2.service"]\n',
            "30_getty_debug.service": '[unit]\nrequires_weak = ["00_ptyd.service"]\n[service]\ncmd = "getty"\nargs = ["/scheme/debug/no-preserve", "-J"]\ntype = "oneshot_async"\n',
            "00_base.target": '[unit]\nrequires_weak = ["00_ptyd.service"]\n',
        }
        for name, content in cli_units.items():
            write(cli / "usr/lib/init.d" / name, content)
        write(cli / "usr/lib/init.d/30_console_switch", "requires_weak 30_console.target\ninputd -A 2\n")

        for name in ("ion", "kibi", "ls", "login"):
            write(cli / "usr/bin" / name, "#!/bin/sh\n", executable=True)
        for name in ("xhcid", "usbhubd", "usbhidd"):
            write(cli / "usr/lib/drivers" / name, "#!/bin/sh\n", executable=True)
        write(cli / "usr/lib/pcid.d/xhcid.toml", '[[drivers]]\nclass = 0x0C\ninterface = 0x30\n')
        write(cli / "usr/lib/xhcid.d/drivers.toml",
              '[[drivers]]\ncommand = ["usbhubd"]\n[[drivers]]\ncommand = ["usbhidd"]\n')

        initfs_cli_units = {
            "10_inputd.service": '[service]\ncmd = "inputd"\ntype = { scheme = "input" }\n',
            "20_graphics.target": '[unit]\nrequires_weak = ["10_inputd.service"]\n',
            "40_hwd.service": '[service]\ncmd = "hwd"\ntype = "notify"\n',
            "40_pcid-spawner-initfs.service": '[service]\ncmd = "pcid-spawner"\ntype = "oneshot"\n',
            "40_drivers.target": '[unit]\nrequires_weak = ["40_hwd.service", "40_pcid-spawner-initfs.service"]\n',
        }
        for name, content in initfs_cli_units.items():
            write(root / "cli-initfs-units" / name, content)

        subprocess.run(
            [
                sys.executable,
                str(ROOT / "scripts/check-armv7-cli-rootfs.py"),
                str(cli),
                str(root / "cli-initfs-units"),
            ],
            check=True,
        )
    print("ARMV7_INITFS_AND_CLI_UNIT_FIXTURES_PASS")


if __name__ == "__main__":
    check_cli_input_route_readiness()
    check_qemu_timeout_budgets()
    main()
, source, re.MULTILINE)]
        if not values:
            raise SystemExit("QEMU runner has no bounded readiness-marker waits")
        return values

    def workflow_timeout(step_name: str) -> int:
        start = workflow.find(f"- name: {step_name}")
        if start < 0:
            raise SystemExit(f"workflow is missing QEMU step {step_name!r}")
        end = workflow.find("\\n      - name:", start + 1)
        block = workflow[start:] if end < 0 else workflow[start:end]
        match = re.search(r'QEMU_TIMEOUT:\\s*"([0-9]+)"', block)
        if not match:
            raise SystemExit(f"workflow QEMU step {step_name!r} has no numeric timeout")
        return int(match.group(1))

    gpu_default = default_timeout(gpu)
    cli_default = default_timeout(cli)
    if gpu_default != 420 or cli_default != 780:
        raise SystemExit(f"unexpected QEMU timeout defaults: GPU={gpu_default}, CLI={cli_default}")

    # Leave at least 60 seconds after all sequential marker windows for QMP
    # screenshots, the drawbench hold, keyboard injection and process teardown.
    gpu_required = sum(marker_waits(gpu)) + 60
    cli_required = sum(marker_waits(cli)) + 60
    if gpu_default < gpu_required:
        raise SystemExit(f"GPU QEMU timeout {gpu_default}s is below its {gpu_required}s marker budget")
    if cli_default < cli_required:
        raise SystemExit(f"CLI QEMU timeout {cli_default}s is below its {cli_required}s marker budget")

    workflow_gpu = workflow_timeout("Boot ARMv7 Redox with VirtIO-GPU and verify pixels")
    workflow_cli = workflow_timeout("Boot ARMv7 CLI without Orbital and verify console input")
    if workflow_gpu != gpu_default or workflow_cli != cli_default:
        raise SystemExit(
            f"workflow/script QEMU timeout mismatch: GPU={workflow_gpu}/{gpu_default}, "
            f"CLI={workflow_cli}/{cli_default}"
        )
    print("ARMV7_QEMU_TIMEOUT_BUDGET_PASS")

def main():
    with tempfile.TemporaryDirectory(prefix="armv7-unit-contract-") as tmp:
        root = Path(tmp)
        initfs = root / "initfs-units"

        units = {
            "10_inputd.service": '[service]\ncmd = "inputd"\ntype = { scheme = "input" }\n',
            "20_graphics.target": '[unit]\nrequires_weak = ["10_inputd.service"]\n',
            "40_hwd.service": '[service]\ncmd = "hwd"\ntype = "notify"\n',
            "40_pcid-spawner-initfs.service": '[service]\ncmd = "pcid-spawner"\nargs = ["--initfs", "--wait-for-storage"]\ntype = "oneshot"\n',
            "40_drivers.target": '[unit]\nrequires_weak = ["40_hwd.service", "40_pcid-spawner-initfs.service"]\n',
            "50_rootfs.service": '[unit]\nrequires = ["40_pcid-spawner-initfs.service"]\n[service]\ncmd = "redoxfs"\ntype = "oneshot"\n',
            "50_armv7-gfx-smoke.service": '[unit]\nrequires_weak = ["40_pcid-spawner-initfs.service"]\n[service]\ncmd = "drawbench"\nargs = ["--smoke"]\ntype = "oneshot"\n',
            "90_initfs.target": '[unit]\nrequires_weak = ["50_rootfs.service", "50_armv7-gfx-smoke.service"]\n',
        }
        for name, content in units.items():
            write(initfs / name, content)

        subprocess.run(
            [sys.executable, str(ROOT / "scripts/check-armv7-initfs-order.py"), str(initfs)],
            check=True,
        )

        cli = root / "cli-rootfs"
        cli_units = {
            "getty@.service": '[unit]\nrequires_weak = ["fbcond@$INSTANCE.service", "00_ptyd.service"]\n[service]\ncmd = "getty"\nargs = ["$INSTANCE"]\ntype = "oneshot_async"\n',
            "fbcond@.service": '[service]\ncmd = "fbcond"\nargs = ["$INSTANCE"]\ntype = { scheme = "fbcon.$INSTANCE" }\n',
            "00_ptyd.service": '[service]\ncmd = "ptyd"\ntype = "notify"\n',
            "30_console.target": '[unit]\nrequires_weak = ["00_base.target", "30_getty_debug.service", "getty@2.service"]\n',
            "30_getty_debug.service": '[unit]\nrequires_weak = ["00_ptyd.service"]\n[service]\ncmd = "getty"\nargs = ["/scheme/debug/no-preserve", "-J"]\ntype = "oneshot_async"\n',
            "00_base.target": '[unit]\nrequires_weak = ["00_ptyd.service"]\n',
        }
        for name, content in cli_units.items():
            write(cli / "usr/lib/init.d" / name, content)
        write(cli / "usr/lib/init.d/30_console_switch", "requires_weak 30_console.target\ninputd -A 2\n")

        for name in ("ion", "kibi", "ls", "login"):
            write(cli / "usr/bin" / name, "#!/bin/sh\n", executable=True)
        for name in ("xhcid", "usbhubd", "usbhidd"):
            write(cli / "usr/lib/drivers" / name, "#!/bin/sh\n", executable=True)
        write(cli / "usr/lib/pcid.d/xhcid.toml", '[[drivers]]\nclass = 0x0C\ninterface = 0x30\n')
        write(cli / "usr/lib/xhcid.d/drivers.toml",
              '[[drivers]]\ncommand = ["usbhubd"]\n[[drivers]]\ncommand = ["usbhidd"]\n')

        initfs_cli_units = {
            "10_inputd.service": '[service]\ncmd = "inputd"\ntype = { scheme = "input" }\n',
            "20_graphics.target": '[unit]\nrequires_weak = ["10_inputd.service"]\n',
            "40_hwd.service": '[service]\ncmd = "hwd"\ntype = "notify"\n',
            "40_pcid-spawner-initfs.service": '[service]\ncmd = "pcid-spawner"\ntype = "oneshot"\n',
            "40_drivers.target": '[unit]\nrequires_weak = ["40_hwd.service", "40_pcid-spawner-initfs.service"]\n',
        }
        for name, content in initfs_cli_units.items():
            write(root / "cli-initfs-units" / name, content)

        subprocess.run(
            [
                sys.executable,
                str(ROOT / "scripts/check-armv7-cli-rootfs.py"),
                str(cli),
                str(root / "cli-initfs-units"),
            ],
            check=True,
        )
    print("ARMV7_INITFS_AND_CLI_UNIT_FIXTURES_PASS")


if __name__ == "__main__":
    check_cli_input_route_readiness()
    main()
