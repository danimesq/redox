#!/usr/bin/env bash
# Boot a production ARMv7 loader/kernel and the real Base InitFS on QEMU virt.
# Require the VirtIO-GPU PCI driver to publish a deterministic 2D scanout,
# then validate the host-visible pixels through QMP screendump.

set -euo pipefail

usage() {
    echo "Usage: $0 KERNEL_ELF BOOTLOADER_ELF INITFS_IMAGE REDOXFS_AR QEMU_LOG SCREENSHOT ROOTFS_DIR" >&2
    exit 2
}
[[ $# -eq 7 ]] || usage

KERNEL_ELF=$1
BOOTLOADER_ELF=$2
INITFS_IMAGE=$3
REDOXFS_AR=$4
QEMU_LOG=$5
SCREENSHOT=$6
ROOTFS_DIR=$7
ORBITAL_SCREENSHOT=${SCREENSHOT%.ppm}-orbital.ppm
QEMU=${QEMU:-qemu-system-arm}
QEMU_TIMEOUT=${QEMU_TIMEOUT:-180}
QMP_SOCKET=${QMP_SOCKET:-$(dirname "$QEMU_LOG")/virtio-gpu-qmp.sock}
DISK_IMAGE=${DISK_IMAGE:-$(dirname "$QEMU_LOG")/virtio-gpu-redoxfs.img}
ROOT_DIR=$(mktemp -d)

cleanup() {
    if [[ -n "${QEMU_PID:-}" ]] && kill -0 "$QEMU_PID" 2>/dev/null; then
        kill "$QEMU_PID" 2>/dev/null || true
        wait "$QEMU_PID" 2>/dev/null || true
    fi
    rm -rf "$ROOT_DIR"
}
trap cleanup EXIT

for file in "$KERNEL_ELF" "$BOOTLOADER_ELF" "$INITFS_IMAGE"; do
    [[ -s "$file" ]] || { echo "ERROR: missing build input: $file" >&2; exit 1; }
done
command -v "$QEMU" >/dev/null
command -v "$REDOXFS_AR" >/dev/null
command -v python3 >/dev/null

mkdir -p "$(dirname "$QEMU_LOG")" "$(dirname "$SCREENSHOT")"
rm -f "$QMP_SOCKET" "$DISK_IMAGE" "$SCREENSHOT" "$ORBITAL_SCREENSHOT" "$ORBITAL_SCREENSHOT"
[[ -d "$ROOTFS_DIR" ]] || { echo "ERROR: missing rootfs tree: $ROOTFS_DIR" >&2; exit 1; }
cp -a "$ROOTFS_DIR/." "$ROOT_DIR/"
[[ -d "$ROOTFS_DIR" ]] || { echo "ERROR: missing rootfs tree: $ROOTFS_DIR" >&2; exit 1; }
cp -a "$ROOTFS_DIR/." "$ROOT_DIR/"
mkdir -p "$ROOT_DIR/usr/lib/boot"
cp "$KERNEL_ELF" "$ROOT_DIR/usr/lib/boot/kernel"
cp "$INITFS_IMAGE" "$ROOT_DIR/usr/lib/boot/initfs"

# The production loader reads this RedoxFS image and transfers the real kernel
# and InitFS. The smoke service is packaged in InitFS and does not need rootfs.
truncate -s 64M "$DISK_IMAGE"
"$REDOXFS_AR" "$DISK_IMAGE" "$ROOT_DIR"

# Keep the PCI GPU on its 2D EDID path. No Virgl/Venus or host GPU is involved.
timeout --kill-after=5s "${QEMU_TIMEOUT}s" "$QEMU" \
    -machine virt,secure=off,virtualization=off,highmem=off \
    -global virtio-mmio.force-legacy=false \
    -cpu cortex-a7 -smp 1 -m 512M \
    -display "vnc=127.0.0.1:1" -vga none -monitor none \
    -qmp "unix:$QMP_SOCKET,server=on,wait=off" \
    -serial "file:$QEMU_LOG" -no-reboot -no-shutdown \
    -drive if=none,format=raw,file="$DISK_IMAGE",id=redoxfs \
    -device virtio-blk-device,drive=redoxfs \
    -device virtio-gpu-pci,max_outputs=1,xres=1280,yres=720,edid=on \
    -device loader,file="$BOOTLOADER_ELF",cpu-num=0 &
QEMU_PID=$!

deadline=$((SECONDS + QEMU_TIMEOUT))
while (( SECONDS < deadline )); do
    if grep -Fq "ARMV7: VIRTIO_GPU_SMOKE FRAME_SUBMITTED 1280x720" "$QEMU_LOG" 2>/dev/null; then
        break
    fi
    if ! kill -0 "$QEMU_PID" 2>/dev/null; then
        echo "ERROR: QEMU exited before the VirtIO-GPU smoke marker" >&2
        cat "$QEMU_LOG" >&2 || true
        exit 1
    fi
    sleep 1
done

if ! grep -Fq "ARMV7: VIRTIO_GPU_SMOKE FRAME_SUBMITTED 1280x720" "$QEMU_LOG"; then
    echo "ERROR: timed out waiting for the production userspace scanout marker" >&2
    cat "$QEMU_LOG" >&2 || true
    exit 1
fi

# QMP's screendump captures the actual QEMU display surface. Decode PPM and
# compare pixel values, not PNG/PPM file compression or metadata.
QMP_SOCKET="$QMP_SOCKET" SCREENSHOT="$SCREENSHOT" python3 - <<'PY'
import json
import os
import socket
import time

sock_path = os.environ["QMP_SOCKET"]
screenshot = os.environ["SCREENSHOT"]

deadline = time.monotonic() + 20
sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
while True:
    try:
        sock.connect(sock_path)
        break
    except (FileNotFoundError, ConnectionRefusedError):
        if time.monotonic() >= deadline:
            raise SystemExit("QMP socket did not become ready")
        time.sleep(0.1)

reader = sock.makefile("r", encoding="utf-8", newline="\n")

def read_message():
    while True:
        line = reader.readline()
        if not line:
            raise RuntimeError("QMP connection closed")
        message = json.loads(line)
        if "return" in message:
            return message
        if "error" in message:
            raise RuntimeError(f"QMP error: {message['error']}")
        # Ignore asynchronous QMP events.

def command(name, arguments=None):
    request = {"execute": name}
    if arguments is not None:
        request["arguments"] = arguments
    sock.sendall((json.dumps(request) + "\r\n").encode())
    return read_message()

greeting_line = reader.readline()
if not greeting_line or "QMP" not in json.loads(greeting_line):
    raise RuntimeError("invalid QMP greeting")
command("qmp_capabilities")
command("screendump", {"filename": screenshot, "format": "ppm"})
sock.close()

with open(screenshot, "rb") as f:
    data = f.read()

# Parse P6 PPM header, including comments and arbitrary whitespace.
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
    if pos < len(data) and data[pos] == ord("#"):
        continue
    if pos < len(data):
        pos += 1

if tokens[0] != b"P6":
    raise SystemExit(f"expected raw PPM P6, got {tokens[0]!r}")
width, height, maximum = map(int, tokens[1:])
if (width, height, maximum) != (1280, 720, 255):
    raise SystemExit(f"unexpected QEMU scanout: {width}x{height}, max={maximum}")
pixels = data[pos:]
if len(pixels) != width * height * 3:
    raise SystemExit(f"bad PPM payload length: {len(pixels)}")

def pixel(x, y):
    off = (y * width + x) * 3
    return tuple(pixels[off:off + 3])

expected = [
    (255, 0, 0),
    (0, 255, 0),
    (0, 0, 255),
    (255, 255, 255),
    (255, 255, 0),
    (0, 255, 255),
    (255, 0, 255),
    (64, 64, 64),
]
# Sample inside each bar, away from boundaries and the cursor plane.
samples = []
for i, colour in enumerate(expected):
    x = int((i + 0.5) * width / len(expected))
    actual = pixel(x, height // 2)
    samples.append(actual)
    if actual != colour:
        raise SystemExit(
            f"bar {i} mismatch at ({x},{height // 2}): expected {colour}, got {actual}"
        )

for xy in [(4, 4), (width - 5, 4), (4, height - 5), (width - 5, height - 5)]:
    actual = pixel(*xy)
    if actual != (0, 0, 0):
        raise SystemExit(f"black border mismatch at {xy}: got {actual}")

print("VIRTIO_GPU_QMP_CAPTURE_PASS")
print(f"resolution={width}x{height}")
for i, sample in enumerate(samples):
    print(f"bar[{i}]={sample}")
print("black_border=PASS")
PY

grep -Fq "ARMV7: VIRTIO_GPU_SMOKE FRAME_SUBMITTED 1280x720" "$QEMU_LOG"
echo "PASS: production ARMv7 kernel booted the Base InitFS, PCID spawned virtio-gpud, and QMP scanout matched the deterministic 2D pattern."

# The drawbench InitFS service is a oneshot with a bounded hold time. It
# finishes only after the first capture, allowing Init to continue to rootfs.
deadline=$((SECONDS + 120))
while (( SECONDS < deadline )); do
    if grep -Fq "ARMV7: ORBITAL_DISPLAY_OPENED" "$QEMU_LOG" 2>/dev/null; then
        break
    fi
    if ! kill -0 "$QEMU_PID" 2>/dev/null; then
        echo "ERROR: QEMU exited before Orbital opened the display" >&2
        cat "$QEMU_LOG" >&2 || true
        exit 1
    fi
    sleep 1
done
if ! grep -Fq "ARMV7: ORBITAL_DISPLAY_OPENED" "$QEMU_LOG"; then
    echo "ERROR: timed out waiting for Orbital to open the display scheme" >&2
    cat "$QEMU_LOG" >&2 || true
    exit 1
fi

# Capture Orbital's own scanout after its display setup and Ion login command.
QMP_SOCKET="$QMP_SOCKET" SCREENSHOT="$ORBITAL_SCREENSHOT" python3 - <<'PY'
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
            raise SystemExit("QMP socket did not become ready for Orbital capture")
        time.sleep(0.1)
reader = sock.makefile("r", encoding="utf-8", newline="\\n")
greeting = reader.readline()
if not greeting or "QMP" not in json.loads(greeting):
    raise RuntimeError("invalid QMP greeting for Orbital capture")

def command(name, arguments=None):
    request = {"execute": name}
    if arguments is not None:
        request["arguments"] = arguments
    sock.sendall((json.dumps(request) + "\\r\\n").encode())
    while True:
        line = reader.readline()
        if not line:
            raise RuntimeError("QMP closed during Orbital capture")
        message = json.loads(line)
        if "return" in message:
            return message
        if "error" in message:
            raise RuntimeError(f"QMP error: {message['error']}")

command("qmp_capabilities")
command("screendump", {"filename": os.environ["SCREENSHOT"], "format": "ppm"})
sock.close()

data = open(os.environ["SCREENSHOT"], "rb").read()
pos = 0
tokens = []
while len(tokens) < 4:
    while pos < len(data) and data[pos] in b" \\t\\r\\n":
        pos += 1
    if pos < len(data) and data[pos] == ord("#"):
        while pos < len(data) and data[pos] not in b"\\r\\n":
            pos += 1
        continue
    start = pos
    while pos < len(data) and data[pos] not in b" \\t\\r\\n#":
        pos += 1
    tokens.append(data[start:pos])
    if pos < len(data):
        pos += 1
if tokens[0] != b"P6":
    raise SystemExit("Orbital capture is not P6 PPM")
width, height, maximum = map(int, tokens[1:])
if (width, height, maximum) != (1280, 720, 255):
    raise SystemExit(f"Orbital scanout has unexpected geometry: {width}x{height}")
pixels = data[pos:]
if len(pixels) != width * height * 3:
    raise SystemExit("Orbital capture has invalid pixel payload")

sampled = []
for y in range(20, height, 40):
    for x in range(20, width, 40):
        off = (y * width + x) * 3
        sampled.append(tuple(pixels[off:off + 3]))
unique = len(set(sampled))
nonblack = sum(pixel != (0, 0, 0) for pixel in sampled)
if nonblack < 10 or unique < 2:
    raise SystemExit(
        f"Orbital produced no visible scene: nonblack={nonblack}, unique={unique}"
    )
print("ORBITAL_QMP_CAPTURE_PASS")
print(f"resolution={width}x{height}")
print(f"sampled_unique_colours={unique}")
print(f"nonblack_samples={nonblack}/{len(sampled)}")
PY

echo "PASS: Orbital opened the display scheme and produced a visible QEMU scanout."

# The deterministic initfs oneshot holds rootfs startup until the first
# screenshot has been captured. Once it exits, the rootfs Orbital unit starts.
deadline=$((SECONDS + 120))
while (( SECONDS < deadline )); do
    if grep -Fq "ARMV7: ORBITAL_DISPLAY_OPENED" "$QEMU_LOG" 2>/dev/null; then
        break
    fi
    if ! kill -0 "$QEMU_PID" 2>/dev/null; then
        echo "ERROR: QEMU exited before Orbital opened the display" >&2
        cat "$QEMU_LOG" >&2 || true
        exit 1
    fi
    sleep 1
done
if ! grep -Fq "ARMV7: ORBITAL_DISPLAY_OPENED" "$QEMU_LOG"; then
    echo "ERROR: timed out waiting for Orbital to open the display scheme" >&2
    cat "$QEMU_LOG" >&2 || true
    exit 1
fi

QMP_SOCKET="$QMP_SOCKET" SCREENSHOT="$ORBITAL_SCREENSHOT" python3 - <<'PY'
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
            raise SystemExit("QMP socket did not become ready for Orbital capture")
        time.sleep(0.1)
reader = sock.makefile("r", encoding="utf-8", newline="\\n")
greeting = reader.readline()
if not greeting or "QMP" not in json.loads(greeting):
    raise RuntimeError("invalid QMP greeting for Orbital capture")

def command(name, arguments=None):
    request = {"execute": name}
    if arguments is not None:
        request["arguments"] = arguments
    sock.sendall((json.dumps(request) + "\\r\\n").encode())
    while True:
        line = reader.readline()
        if not line:
            raise RuntimeError("QMP closed during Orbital capture")
        message = json.loads(line)
        if "return" in message:
            return message
        if "error" in message:
            raise RuntimeError(f"QMP error: {message['error']}")

command("qmp_capabilities")
command("screendump", {"filename": os.environ["SCREENSHOT"], "format": "ppm"})
sock.close()

data = open(os.environ["SCREENSHOT"], "rb").read()
pos = 0
tokens = []
while len(tokens) < 4:
    while pos < len(data) and data[pos] in b" \\t\\r\\n":
        pos += 1
    if pos < len(data) and data[pos] == ord("#"):
        while pos < len(data) and data[pos] not in b"\\r\\n":
            pos += 1
        continue
    start = pos
    while pos < len(data) and data[pos] not in b" \\t\\r\\n#":
        pos += 1
    tokens.append(data[start:pos])
    if pos < len(data):
        pos += 1
if tokens[0] != b"P6":
    raise SystemExit("Orbital capture is not a P6 PPM image")
width, height, maximum = map(int, tokens[1:])
if (width, height, maximum) != (1280, 720, 255):
    raise SystemExit(f"Orbital scanout has unexpected geometry: {width}x{height}")
pixels = data[pos:]
if len(pixels) != width * height * 3:
    raise SystemExit("Orbital capture has an invalid pixel payload")
samples = []
for y in range(20, height, 40):
    for x in range(20, width, 40):
        offset = (y * width + x) * 3
        samples.append(tuple(pixels[offset:offset + 3]))
nonblack = sum(sample != (0, 0, 0) for sample in samples)
unique = len(set(samples))
if nonblack < 10 or unique < 2:
    raise SystemExit(f"Orbital produced no visible scene: nonblack={nonblack}, unique={unique}")
print("ORBITAL_QMP_CAPTURE_PASS")
print(f"resolution={width}x{height}")
print(f"sampled_unique_colours={unique}")
print(f"nonblack_samples={nonblack}/{len(samples)}")
PY

echo "PASS: Orbital opened the KMS display, started its login command, and produced a non-empty QEMU scanout."
