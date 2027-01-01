#!/usr/bin/env bash
# Exercise the real ARMv7 graphical CLI on QEMU virt:
# VirtIO-GPU 2D -> inputd/XHCI/HID -> fbcond -> getty/login -> Ion -> Kibi.
#
# The rootfs must be built from config/armv7/cli.toml. The InitFS may include
# the opt-in drawbench smoke service; this runner validates its KMS pattern
# first, then validates interactive CLI input without Orbital.

set -euo pipefail

usage() {
    echo "Usage: $0 KERNEL_ELF BOOTLOADER_ELF INITFS_IMAGE REDOXFS_AR QEMU_LOG SCANOUT_PPM ROOTFS_DIR" >&2
    exit 2
}
[[ $# -eq 7 ]] || usage

KERNEL_ELF=$1
BOOTLOADER_ELF=$2
INITFS_IMAGE=$3
REDOXFS_AR=$4
QEMU_LOG=$5
SCANOUT_PPM=$6
ROOTFS_DIR=$7

QEMU=${QEMU:-qemu-system-arm}
QEMU_TIMEOUT=${QEMU_TIMEOUT:-300}
QMP_SOCKET=${QMP_SOCKET:-$(dirname "$QEMU_LOG")/armv7-cli-qmp.sock}
BOOT_DISK=${BOOT_DISK:-$(dirname "$QEMU_LOG")/armv7-cli-boot.img}
ROOT_DISK=${ROOT_DISK:-$(dirname "$QEMU_LOG")/armv7-cli-root.img}
CLI_SCREENSHOT=${CLI_SCREENSHOT:-${SCANOUT_PPM%.ppm}-console.ppm}
KIBI_SCREENSHOT=${KIBI_SCREENSHOT:-${SCANOUT_PPM%.ppm}-kibi.ppm}

ROOT_DIR=$(mktemp -d)
QEMU_PID=

cleanup() {
    if [[ -n "$QEMU_PID" ]] && kill -0 "$QEMU_PID" 2>/dev/null; then
        kill "$QEMU_PID" 2>/dev/null || true
        wait "$QEMU_PID" 2>/dev/null || true
    fi
    rm -rf "$ROOT_DIR"
}
trap cleanup EXIT

for file in "$KERNEL_ELF" "$BOOTLOADER_ELF" "$INITFS_IMAGE"; do
    [[ -s "$file" ]] || { echo "ERROR: missing build input: $file" >&2; exit 1; }
done
[[ -d "$ROOTFS_DIR" ]] || { echo "ERROR: missing CLI rootfs tree: $ROOTFS_DIR" >&2; exit 1; }
command -v "$QEMU" >/dev/null
command -v "$REDOXFS_AR" >/dev/null
command -v python3 >/dev/null

# Refuse a contaminated test image. The console profile must not carry a
# desktop executable or an Orbital startup unit.
for forbidden in \
    "$ROOTFS_DIR/usr/bin/orbital" \
    "$ROOTFS_DIR/usr/bin/orblogin" \
    "$ROOTFS_DIR/usr/bin/launcher" \
    "$ROOTFS_DIR/usr/lib/init.d/50_orbital.service"; do
    [[ ! -e "$forbidden" ]] || {
        echo "ERROR: CLI rootfs unexpectedly contains a desktop component: $forbidden" >&2
        exit 1
    }
done
for required in \
    "$ROOTFS_DIR/usr/bin/ion" \
    "$ROOTFS_DIR/usr/bin/kibi" \
    "$ROOTFS_DIR/usr/bin/ls" \
    "$ROOTFS_DIR/usr/bin/login"; do
    [[ -x "$required" ]] || {
        echo "ERROR: CLI rootfs is missing required executable: $required" >&2
        exit 1
    }
done

mkdir -p "$(dirname "$QEMU_LOG")" "$(dirname "$SCANOUT_PPM")"
rm -f "$QMP_SOCKET" "$BOOT_DISK" "$ROOT_DISK" "$SCANOUT_PPM" "$CLI_SCREENSHOT" "$KIBI_SCREENSHOT"

cp -a "$ROOTFS_DIR/." "$ROOT_DIR/"
# Place the test home under /opt, not /tmp: Base's 00_tmp startup script
# intentionally removes and recreates /tmp after switchroot. The passwd home
# field uses Redox's file: scheme prefix, just like the stock user account.
# This private test image makes the directories writable for UID 1000 even
# though the archive is assembled by the host runner.
python3 - "$ROOT_DIR/etc/passwd" <<'PY'
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
lines = path.read_text(encoding="utf-8").splitlines()
found = False
for index, line in enumerate(lines):
    fields = line.split(";")
    if fields[0] != "user":
        continue
    if len(fields) != 6:
        raise SystemExit(f"unexpected /etc/passwd row for user: {line!r}")
    fields[4] = "file:/opt/armv7-cli-home"
    lines[index] = ";".join(fields)
    found = True
if not found:
    raise SystemExit("configured test account 'user' is missing from /etc/passwd")
path.write_text("\n".join(lines) + "\n", encoding="utf-8")
PY

# Enable readiness markers only in this disposable guest image. The PCID
# spawner's environment is inherited by xhcid and its USB HID subdrivers.
python3 - "$ROOT_DIR/usr/lib/init.d/00_pcid-spawner.service" "$ROOT_DIR/usr/lib/init.d/getty@.service" "$ROOT_DIR/usr/lib/init.d/30_console_switch" <<'PY'
import pathlib
import sys

for raw_path in sys.argv[1:3]:
    path = pathlib.Path(raw_path)
    if not path.is_file():
        raise SystemExit(f"missing init unit required for CLI readiness gating: {path}")
    content = path.read_text(encoding="utf-8")
    if "ARMV7_CLI_SMOKE_READY" in content:
        raise SystemExit(f"CLI readiness environment already exists in {path}")
    section = "[service]\n"
    if content.count(section) != 1:
        raise SystemExit(f"expected exactly one [service] section in {path}")
    content = content.replace(
        section,
        section + 'envs = { ARMV7_CLI_SMOKE_READY = "1" }\n',
        1,
    )
    path.write_text(content, encoding="utf-8")

# Wait until the console-switch startup script has completed inputd's VT2
# assignment. Getty and HID readiness alone do not prove that inputd routes
# keyboard events to the graphical login session.
route_path = pathlib.Path(sys.argv[3])
if not route_path.is_file():
    raise SystemExit(f"missing CLI console-switch script: {route_path}")
route_content = route_path.read_text(encoding="utf-8")
route_command = "inputd -A 2"
route_marker = "ARMV7_CLI_INPUT_ROUTE_READY vt=2"
if route_marker in route_content:
    raise SystemExit(f"CLI input-route marker already exists in {route_path}")
if route_content.count(route_command) != 1:
    raise SystemExit(f"expected exactly one {route_command!r} in {route_path}")
# The Init legacy-script parser launches one process per line; keep the
# compound readiness check in a real Ion script, not inline shell syntax.
helper_path = route_path.parents[2] / "bin" / "armv7-cli-input-route"
helper_source = (
    "#!/usr/bin/ion\n"
    "test -e /scheme/fbcon.2 && inputd -A 2 && "
    "echo ARMV7_CLI_INPUT_ROUTE_READY vt=2 > /scheme/debug/no-preserve\n"
)
helper_path.parent.mkdir(parents=True, exist_ok=True)
helper_path.write_text(helper_source, encoding="utf-8")
helper_path.chmod(0o755)
if helper_source.count(route_command) != 1:
    raise SystemExit("CLI input-route helper must activate VT2 exactly once")
route_content = route_content.replace(
    route_command,
    "/usr/bin/armv7-cli-input-route",
    1,
)
route_path.write_text(route_content, encoding="utf-8")
PY

mkdir -p "$ROOT_DIR/opt/armv7-cli-home/.config/ion"
mkdir -p "$ROOT_DIR/opt/armv7-cli-home/.local/share/ion"
chmod 0777 "$ROOT_DIR/opt" "$ROOT_DIR/opt/armv7-cli-home" \
    "$ROOT_DIR/opt/armv7-cli-home/.config" \
    "$ROOT_DIR/opt/armv7-cli-home/.config/ion" \
    "$ROOT_DIR/opt/armv7-cli-home/.local" \
    "$ROOT_DIR/opt/armv7-cli-home/.local/share" \
    "$ROOT_DIR/opt/armv7-cli-home/.local/share/ion"
cat > "$ROOT_DIR/opt/armv7-cli-home/.config/ion/initrc" <<'ION'
echo ARMV7_CLI_AUTHENTICATED > /scheme/debug/no-preserve
ION
chmod 0644 "$ROOT_DIR/opt/armv7-cli-home/.config/ion/initrc"
mkdir -p "$ROOT_DIR/usr/lib/boot"
cp "$KERNEL_ELF" "$ROOT_DIR/usr/lib/boot/kernel"
cp "$INITFS_IMAGE" "$ROOT_DIR/usr/lib/boot/initfs"

# The production loader reads the boot image through VirtIO-MMIO. InitFS then
# mounts an identical PCI VirtIO-blk root image through Base's virtio-blkd.
truncate -s 1G "$BOOT_DISK"
"$REDOXFS_AR" "$BOOT_DISK" "$ROOT_DIR"
cp --reflink=auto "$BOOT_DISK" "$ROOT_DISK"
cmp -s "$BOOT_DISK" "$ROOT_DISK"
sha256sum "$BOOT_DISK" "$ROOT_DISK" | tee "${QEMU_LOG%.log}-disk-images.sha256"

# qemu-xhci + usb-kbd sends real USB HID reports through the guest's XHCI,
# usbhidd and inputd path. No synthetic serial keystrokes are used.
timeout --kill-after=5s "${QEMU_TIMEOUT}s" "$QEMU" \
    -machine virt,secure=off,virtualization=off,highmem=off \
    -global virtio-mmio.force-legacy=false \
    -cpu cortex-a7 -smp 1 -m 512M \
    -display "vnc=127.0.0.1:1" -vga none -monitor none \
    -qmp "unix:$QMP_SOCKET,server=on,wait=off" \
    -serial "file:$QEMU_LOG" -no-reboot -no-shutdown \
    -drive if=none,format=raw,file="$BOOT_DISK",id=boot-redoxfs \
    -device virtio-blk-device,drive=boot-redoxfs \
    -drive if=none,format=raw,file="$ROOT_DISK",id=root-redoxfs \
    -device virtio-blk-pci,disable-legacy=on,drive=root-redoxfs \
    -device virtio-gpu-pci,max_outputs=1,xres=720,yres=576,edid=on \
    -device qemu-xhci,id=xhci \
    -device usb-kbd,bus=xhci.0 \
    -device loader,file="$BOOTLOADER_ELF",cpu-num=0 &
QEMU_PID=$!

wait_for_marker() {
    local marker=$1
    local timeout_seconds=$2
    local deadline=$((SECONDS + timeout_seconds))
    while (( SECONDS < deadline )); do
        if grep -Fq "$marker" "$QEMU_LOG" 2>/dev/null; then
            return 0
        fi
        if ! kill -0 "$QEMU_PID" 2>/dev/null; then
            echo "ERROR: QEMU exited before marker: $marker" >&2
            cat "$QEMU_LOG" >&2 || true
            return 1
        fi
        sleep 1
    done
    echo "ERROR: timed out waiting for marker: $marker" >&2
    cat "$QEMU_LOG" >&2 || true
    return 1
}

capture_qmp() {
    local output=$1
    QMP_SOCKET="$QMP_SOCKET" SCREENSHOT="$output" python3 - <<'PY'
import json
import os
import socket
import time

sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
deadline = time.monotonic() + 20
while True:
    try:
        sock.connect(os.environ["QMP_SOCKET"])
        break
    except (FileNotFoundError, ConnectionRefusedError):
        if time.monotonic() >= deadline:
            raise SystemExit("QMP socket did not become ready")
        time.sleep(0.1)

reader = sock.makefile("r", encoding="utf-8", newline="\n")
greeting = reader.readline()
if not greeting or "QMP" not in json.loads(greeting):
    raise RuntimeError("invalid QMP greeting")

def command(name, arguments=None):
    request = {"execute": name}
    if arguments is not None:
        request["arguments"] = arguments
    sock.sendall((json.dumps(request) + "\r\n").encode())
    while True:
        line = reader.readline()
        if not line:
            raise RuntimeError("QMP connection closed")
        message = json.loads(line)
        if "return" in message:
            return message
        if "error" in message:
            raise RuntimeError(f"QMP error: {message['error']}")

command("qmp_capabilities")
command("screendump", {"filename": os.environ["SCREENSHOT"]})
sock.close()
PY
}

read_ppm() {
    local file=$1
    python3 - "$file" <<'PY'
import sys

data = open(sys.argv[1], "rb").read()
pos = 0
tokens = []
while len(tokens) < 4:
    while pos < len(data) and data[pos] in b" \t\r\n":
        pos += 1
    if pos < len(data) and data[pos] == ord("#"):
        while pos < len(data) and data[pos] not in b"\r\n":
            pos += 1
        continue
    start = pos
    while pos < len(data) and data[pos] not in b" \t\r\n#":
        pos += 1
    tokens.append(data[start:pos])
    if pos < len(data):
        pos += 1

if tokens[0] != b"P6":
    raise SystemExit(f"expected raw PPM P6, got {tokens[0]!r}")
width, height, maximum = map(int, tokens[1:])
if (width, height, maximum) != (720, 576, 255):
    raise SystemExit(f"unexpected QEMU scanout: {width}x{height}, max={maximum}")
pixels = data[pos:]
if len(pixels) != width * height * 3:
    raise SystemExit(f"bad PPM payload length: {len(pixels)}")
sys.stdout.buffer.write(pixels)
PY
}

# Phase 1: deterministic KMS scanout, captured before the drawbench oneshot
# releases the InitFS -> rootfs transition.
wait_for_marker "ARMV7: VIRTIO_GPU_SMOKE FRAME_SUBMITTED 720x576" 120
capture_qmp "$SCANOUT_PPM"
read_ppm "$SCANOUT_PPM" | python3 -c '
import sys
pixels=sys.stdin.buffer.read()
width,height=720,576
def pixel(x,y):
    off=(y*width+x)*3
    return tuple(pixels[off:off+3])
expected=[
 (255,0,0),(0,255,0),(0,0,255),(255,255,255),
 (255,255,0),(0,255,255),(255,0,255),(64,64,64)
]
for i,colour in enumerate(expected):
    actual=pixel(int((i+0.5)*width/len(expected)),height//2)
    if actual!=colour:
        raise SystemExit(f"bar {i}: expected {colour}, got {actual}")
for xy in [(4,4),(width-5,4),(4,height-5),(width-5,height-5)]:
    if pixel(*xy)!=(0,0,0):
        raise SystemExit(f"black border mismatch at {xy}: {pixel(*xy)}")
print("VIRTIO_GPU_QMP_CAPTURE_PASS")
'
echo "PASS: ARMv7 VirtIO-GPU scanout captured before rootfs startup."

# The second switchroot is emitted only after the rootfs service completed
# and Init has switched its unit/configuration view to the mounted filesystem.
# This is a real boot milestone, not a guessed delay.
wait_for_marker "init: switchroot to /usr /etc" 120

# switchroot precedes rootfs unit startup. Wait for both the VT2 login child
# and the configured USB HID input endpoint before sending the username. The
# HID marker means the input path is prepared, not that a key was received;
# the post-login Ion marker below proves the complete keyboard-to-shell path.
wait_for_marker "ARMV7_GETTY_READY tty=2" 120
wait_for_marker "ARMV7_USB_HID_READY device=" 120
wait_for_marker "ARMV7_CLI_INPUT_ROUTE_READY vt=2" 120

# Type through the emulated USB keyboard. Writing command output to the
# existing debug scheme creates serial markers that CI can assert without OCR.
QMP_SOCKET="$QMP_SOCKET" QEMU_LOG="$QEMU_LOG" \
    CLI_SCREENSHOT="$CLI_SCREENSHOT" KIBI_SCREENSHOT="$KIBI_SCREENSHOT" \
    python3 - <<'PY'
import json
import os
import socket
import time

qmp_path = os.environ["QMP_SOCKET"]
log_path = os.environ["QEMU_LOG"]

sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
deadline = time.monotonic() + 20
while True:
    try:
        sock.connect(qmp_path)
        break
    except (FileNotFoundError, ConnectionRefusedError):
        if time.monotonic() >= deadline:
            raise SystemExit("QMP socket did not become ready for keyboard input")
        time.sleep(0.1)

reader = sock.makefile("r", encoding="utf-8", newline="\n")
greeting = reader.readline()
if not greeting or "QMP" not in json.loads(greeting):
    raise RuntimeError("invalid QMP greeting")

def command(name, arguments=None):
    request = {"execute": name}
    if arguments is not None:
        request["arguments"] = arguments
    sock.sendall((json.dumps(request) + "\r\n").encode())
    while True:
        line = reader.readline()
        if not line:
            raise RuntimeError("QMP connection closed")
        message = json.loads(line)
        if "return" in message:
            return message
        if "error" in message:
            raise RuntimeError(f"QMP error: {message['error']}")

command("qmp_capabilities")

def key(*codes):
    command("send-key", {
        "keys": [{"type": "qcode", "data": code} for code in codes],
        "hold-time": 70,
    })
    time.sleep(0.1)

def text(value):
    for char in value:
        if char == " ":
            key("spc")
        elif char == "/":
            key("slash")
        elif char == "-":
            key("minus")
        elif char == ".":
            key("dot")
        elif char == ">":
            key("shift", "dot")
        elif char == "_":
            key("shift", "minus")
        elif char == "&":
            key("shift", "7")
        elif "A" <= char <= "Z":
            # QEMU qcodes use the US keyboard layout; shift the lowercase key.
            key("shift", char.lower())
        else:
            if char not in "abcdefghijklmnopqrstuvwxyz0123456789":
                raise ValueError(f"unsupported smoke-test character: {char!r}")
            key(char)

def enter():
    key("ret")
    time.sleep(0.25)

def has_marker(marker):
    try:
        return marker in open(log_path, encoding="utf-8", errors="replace").read()
    except FileNotFoundError:
        return False

def wait_marker(marker, timeout=8):
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        if has_marker(marker):
            return True
        time.sleep(0.25)
    return has_marker(marker)

def capture(path):
    command("screendump", {"filename": path})

# The test account has an empty password. Login starts Ion immediately after
# accepting the username; Ion's initrc writes the authenticated marker.
# Never send a test command until that marker is observed.
text("user")
enter()
if not wait_marker("ARMV7_CLI_AUTHENTICATED", timeout=60):
    raise SystemExit(
        "login did not reach the authenticated Ion initrc marker; "
        "no test command was sent to an unauthenticated prompt"
    )

# Exercise a real utility and make its output visible in the serial evidence.
text("ls / > /scheme/debug/no-preserve && echo RDUX_CLI_LS_PASS >> /scheme/debug/no-preserve")
enter()
if not wait_marker("RDUX_CLI_LS_PASS", timeout=8):
    raise SystemExit("ls / failed or the root filesystem was not readable through the CLI")

# Open Kibi in the actual framebuffer console, type a line, save and quit.
text("kibi /tmp/rdux-cli-smoke.txt")
enter()
time.sleep(2)
capture(os.environ["KIBI_SCREENSHOT"])
text("rdux-cli-editor-ok")
key("ret")
key("ctrl", "s")
time.sleep(0.7)
key("ctrl", "q")
time.sleep(1)

# Read the saved file back through the shell and expose its contents in the
# debug log. This proves editor write + filesystem read, not merely editor launch.
text("cat /tmp/rdux-cli-smoke.txt > /scheme/debug/no-preserve")
enter()
if not wait_marker("rdux-cli-editor-ok", timeout=8):
    raise SystemExit("Kibi save/readback failed: editor marker not found in debug log")

capture(os.environ["CLI_SCREENSHOT"])
print("RDUX_CLI_LOGIN_PASS")
print("RDUX_CLI_LS_PASS")
print("RDUX_CLI_KIBI_SAVE_READBACK_PASS")
sock.close()
PY

# Confirm the terminal console/editor replaced the initial colour-bar scanout.
read_ppm "$KIBI_SCREENSHOT" > "$ROOT_DIR/kibi.rgb"
read_ppm "$SCANOUT_PPM" > "$ROOT_DIR/scanout.rgb"
python3 - "$ROOT_DIR/scanout.rgb" "$ROOT_DIR/kibi.rgb" <<'PY'
import sys
before = open(sys.argv[1], "rb").read()
after = open(sys.argv[2], "rb").read()
width, height = 720, 576
changed = 0
for y in range(20, height, 40):
    for x in range(20, width, 40):
        offset = (y * width + x) * 3
        changed += before[offset:offset+3] != after[offset:offset+3]
if changed < 20:
    raise SystemExit(f"Kibi screen did not replace the KMS pattern: {changed} changed samples")
print(f"KIBI_FRAMEBUFFER_CAPTURE_PASS changed_samples={changed}")
PY

grep -Fq "ARMV7_CLI_AUTHENTICATED" "$QEMU_LOG"
grep -Fq "rdux-cli-editor-ok" "$QEMU_LOG"
echo "PASS: graphical CLI login, USB keyboard input, Ion command, ls, Kibi save/readback and QMP screenshots."
