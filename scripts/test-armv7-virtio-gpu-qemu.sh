#!/usr/bin/env bash
# Boot a production ARMv7 loader/kernel and full Redox rootfs on QEMU virt.
# First validate the Base VirtIO-GPU 2D scanout, then validate Orbital startup.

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
DISK_IMAGE=${DISK_IMAGE:-$(dirname "$QEMU_LOG")/virtio-gpu-boot-redoxfs.img}
ROOTFS_DISK_IMAGE=${ROOTFS_DISK_IMAGE:-$(dirname "$QEMU_LOG")/virtio-gpu-pci-rootfs.img}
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
[[ -d "$ROOTFS_DIR" ]] || { echo "ERROR: missing rootfs tree: $ROOTFS_DIR" >&2; exit 1; }
command -v "$QEMU" >/dev/null
command -v "$REDOXFS_AR" >/dev/null
command -v python3 >/dev/null

mkdir -p "$(dirname "$QEMU_LOG")" "$(dirname "$SCREENSHOT")"
rm -f "$QMP_SOCKET" "$DISK_IMAGE" "$ROOTFS_DISK_IMAGE" "$SCREENSHOT" "$ORBITAL_SCREENSHOT"
cp -a "$ROOTFS_DIR/." "$ROOT_DIR/"
mkdir -p "$ROOT_DIR/usr/lib/boot"
cp "$KERNEL_ELF" "$ROOT_DIR/usr/lib/boot/kernel"
cp "$INITFS_IMAGE" "$ROOT_DIR/usr/lib/boot/initfs"

# The production loader reads this filesystem via its VirtIO-MMIO block path.
# The same RedoxFS image becomes the guest rootfs after InitFS startup.
truncate -s 1G "$DISK_IMAGE"
"$REDOXFS_AR" "$DISK_IMAGE" "$ROOT_DIR"

# The production loader reads the first image through VirtIO-MMIO. After
# handoff, userspace redoxfs discovers /scheme/disk.* devices; Base's
# virtio-blkd driver is PCI-only. Give it an identical, independent backing
# image to avoid two device models concurrently opening one block backend.
cp --reflink=auto "$DISK_IMAGE" "$ROOTFS_DISK_IMAGE"
cmp -s "$DISK_IMAGE" "$ROOTFS_DISK_IMAGE"
sha256sum "$DISK_IMAGE" "$ROOTFS_DISK_IMAGE" | tee "${QEMU_LOG%.log}-disk-images.sha256"

# Keep VirtIO-GPU on its 2D EDID path. No Virgl/Venus or host GPU is involved.
# 720x576 (576p) is the conservative baseline; higher modes are separate tests.
timeout --kill-after=5s "${QEMU_TIMEOUT}s" "$QEMU" \
    -machine virt,secure=off,virtualization=off,highmem=off \
    -global virtio-mmio.force-legacy=false \
    -cpu cortex-a7 -smp 1 -m 512M \
    -display "vnc=127.0.0.1:1" -vga none -monitor none \
    -qmp "unix:$QMP_SOCKET,server=on,wait=off" \
    -serial "file:$QEMU_LOG" -no-reboot -no-shutdown \
    -drive if=none,format=raw,file="$DISK_IMAGE",id=boot-redoxfs \
    -device virtio-blk-device,drive=boot-redoxfs \
    -drive if=none,format=raw,file="$ROOTFS_DISK_IMAGE",id=root-redoxfs \
    -device virtio-blk-pci,disable-legacy=on,drive=root-redoxfs \
    -device virtio-gpu-pci,max_outputs=1,xres=720,yres=576,edid=on \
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

# Phase 1: InitFS starts PCID/virtio-gpud and the drawbench oneshot holds the
# rootfs transition while the host captures its deterministic colour bars.
wait_for_marker "ARMV7: VIRTIO_GPU_SMOKE FRAME_SUBMITTED 720x576" "$QEMU_TIMEOUT"
capture_qmp "$SCREENSHOT"
read_ppm "$SCREENSHOT" | tee "$ROOT_DIR/initial-scanout.rgb" | python3 -c '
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
    x=int((i+0.5)*width/len(expected))
    actual=pixel(x,height//2)
    if actual!=colour:
        raise SystemExit(f"bar {i}: expected {colour}, got {actual}")
for xy in [(4,4),(width-5,4),(4,height-5),(width-5,height-5)]:
    if pixel(*xy)!=(0,0,0):
        raise SystemExit(f"black border mismatch at {xy}: {pixel(*xy)}")
print("VIRTIO_GPU_QMP_CAPTURE_PASS")
print("resolution=720x576")
print("eight_colour_bars=PASS")
print("black_border=PASS")
'
echo "PASS: production ARMv7 kernel, InitFS, PCID, virtio-gpud and deterministic KMS scanout."

# Phase 2: the InitFS oneshot exits after the capture window; Init mounts the
# full rootfs and starts Orbital with Ion as its VT1 login command.
wait_for_marker "ARMV7: ORBITAL_FIRST_FRAME_SUBMITTED" 120
capture_qmp "$ORBITAL_SCREENSHOT"
read_ppm "$ORBITAL_SCREENSHOT" | FIRST_RGB="$ROOT_DIR/initial-scanout.rgb" python3 -c '
import os
import sys
pixels=sys.stdin.buffer.read()
previous=open(os.environ["FIRST_RGB"],"rb").read()
width,height=720,576
samples=[]
changed=0
for y in range(20,height,40):
    for x in range(20,width,40):
        off=(y*width+x)*3
        current=tuple(pixels[off:off+3])
        prior=tuple(previous[off:off+3])
        samples.append(current)
        changed += current != prior
unique=len(set(samples))
nonblack=sum(pixel!=(0,0,0) for pixel in samples)
if nonblack<10 or unique<3 or changed<20:
    raise SystemExit(
        f"Orbital scanout did not replace the KMS test pattern: "
        f"nonblack={nonblack}, unique={unique}, changed={changed}"
    )
print("ORBITAL_QMP_CAPTURE_PASS")
print(f"resolution={width}x{height}")
print(f"sampled_unique_colours={unique}")
print(f"nonblack_samples={nonblack}/{len(samples)}")
print(f"changed_samples_vs_initfs_pattern={changed}/{len(samples)}")
'
echo "PASS: Orbital opened the KMS display and produced visible scanout under QEMU."
