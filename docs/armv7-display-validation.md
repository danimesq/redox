# ARMv7 display validation: deterministic virtual GPU and Allwinner H3

## Scope and claims

There are two different display-validation targets:

1. A **generic ARMv7 Redox display stack** running under QEMU `virt`, with
   QEMU's PCI VirtIO-GPU 2D device. This validates Redox PCI discovery,
   `virtio-gpud`, KMS/DRM scheme registration, EDID/modes, framebuffer
   allocation, scanout, and Orbital. It does not emulate H3 display registers.
2. An **Allwinner H3 display pipeline** on QEMU's `orangepi-pc` machine.
   QEMU currently models the H3 board's CPU/peripheral path but has no
   implemented H3 DE2/TCON/HDMI scanout device. A faithful display test here
   requires a QEMU board/device-model contribution or a physical Orange Pi
   acceptance run.

Do not treat either result as proof of the other.

## Existing Redox graphics pieces

The Base revision pinned by the ARMv7 recipe,
`d084ea2191c8e5c6ec54634772a37bd61d066494` (the head of
[danimesq/base#15](https://github.com/danimesq/base/pull/15)), contains the
following existing production pieces plus the new opt-in smoke test:

- `drivers/pcid` and `pcid-spawner` for PCI enumeration and driver startup.
- `drivers/virtio-core` for the PCI VirtIO transport and split virtqueues.
- `drivers/graphics/virtio-gpud` for the VirtIO-GPU 2D protocol.
- `drivers/graphics/driver-graphics` for the DRM/KMS-like connector, CRTC,
  plane, framebuffer and property scheme.
- `drivers/graphics/graphics-ipc` for display IPC consumed by Orbital.
- An initfs PCI driver table entry for vendor `0x1AF4`, device `0x1050`,
  which starts `virtio-gpud`.
- An initfs driver list that builds and packages `virtio-gpud`.

The existing VirtIO-GPU adapter negotiates EDID when offered, reports
connectors/modes, creates 2D BGRX resources, attaches guest RAM backing,
transfers damage to the host, sets scanout and flushes regions. It does not
currently negotiate the Virgl 3D feature. This is useful: the first
deterministic Orbital lane needs only 2D scanout and does not depend on the
host's physical GPU or graphics driver.

## Lane A: deterministic 2D display CI on QEMU virt

Use the existing ARMv7 production bootloader/kernel path for QEMU `virt`,
but add a PCI GPU device:

```sh
qemu-system-arm \
  -machine virt,secure=off,virtualization=off,highmem=off \
  -cpu cortex-a7 -smp 1 -m 512M \
  -device virtio-gpu-pci,max_outputs=1,xres=720,yres=576,edid=on \
  -display vnc=127.0.0.1:1
```

The real integration job must boot the full Redox initfs and rootfs, not the
small hand-written userspace smoke image. Required runtime observations:

1. `pcid` enumerates PCI vendor/device `1AF4:1050`.
2. `pcid-spawner` matches the initfs driver table and starts `virtio-gpud`.
3. `virtio-gpud` negotiates VirtIO features and registers its graphics scheme.
4. The connector reports a stable 720x576 mode from QEMU's configured
   `xres=720,yres=576,edid=on` output. Pin the QEMU build and save the EDID
   bytes/hash emitted by that exact version as test evidence. If the EDID
   bytes change, the test should fail visibly rather than silently accepting
   a different host-window size. QEMU 11 also supports a per-output
   `outputs` configuration; the initial lane should use the older root
   `xres/yres` properties for compatibility with the pinned CI QEMU.
5. The opt-in Base `drawbench --smoke` service allocates an ARGB8888 dumb
   buffer, paints eight fixed colour bars and an 8-pixel black border, then
   submits the full-frame damage through the same inputd VT consumer and KMS
   scheme used by the desktop.
6. Its InitFS unit is a blocking oneshot with a bounded 15-second capture
   window. CI waits for the serial submission marker, uses QMP
   `screendump` to save a raw PPM, and checks the exact RGB sample at the
   centre of each bar plus the four border corners. Only after the smoke
   service exits does Init continue to the rootfs.
7. The rootfs then starts Orbital on VT1 with Ion as its login command.
   Orbital emits a serial marker only after `Orbital::open_display` succeeds.
   CI waits for that marker, captures a second PPM and verifies the display
   contains a non-empty, non-uniform rendered scene.

Determinism controls:

- Pin the QEMU release/package and command-line options. QEMU's generic
  `virt` machine is versioned; pin a versioned `virt-<version>` board where
  compatible with the loader's FDT expectations.
- Use VirtIO-GPU **2D only**; do not use `virtio-gpu-gl`, Virgl, Venus,
  vhost-user GPU, host OpenGL, or host Vulkan for the required CI gate.
- Pin the resolution, pixel format, stride, EDID bytes, cursor state and
  test-scene content.
- Keep the pixel pattern and QMP samples independent of the host GPU and
  window system. The smoke hold is a bounded service handoff window; the
  acceptance itself is driven by serial markers and QMP commands rather than
  arbitrary frame-rate sleeps.
- Normalize or mask pixels that are explicitly undefined by the protocol;
  keep the expected image hash and test inputs in the repository.
- Keep a separate optional accelerated-3D lane. It must never gate the
  deterministic 2D result.

This lane proves that Redox's generic ARMv7 PCI/KMS/display path and Orbital
work against a virtual display device. It does not prove any Allwinner H3
register, clock, PHY or HDMI signal behavior.

## Lane B: H3 register-accurate display model

The H3 display path is not one monolithic GPU block. The software and QEMU
model need distinct devices/functions with explicit interfaces:

1. **DE2.0 display engine / mixer**: framebuffer layer fetch, pixel formats,
   layer position/size, alpha blending, z-order, scaling and output selection.
2. **TCON0**: horizontal/vertical timing generation and pixel clock domain
   feeding the HDMI path.
3. **DesignWare HDMI 1.4 TX controller**: HDMI mode setup, packet/audio/CEC
   state as required, interrupt/status registers and connection state.
4. **Allwinner H3 HDMI PHY**: the H3-specific PHY register interface and
   enable/lock state. The PHY is not interchangeable with the generic
   DesignWare controller.
5. **CCU and reset controls**: PLL_VIDEO and relevant module clocks, bus
   gates, TCON/HDMI clocks and reset deassertion in a valid dependency order.
6. **DDC/TWI, EDID and HPD**: deterministic EDID bytes, I2C read behaviour,
   hot-plug state and connection interrupts.
7. **Memory/interrupt integration**: DE2 DMA reads from guest RAM, MBUS
   arbitration assumptions, memory bounds, cache/DMA coherency and vblank
   interrupts routed through the H3 interrupt controller.

The initial QEMU model should implement only the path required for one fixed
mode and one primary plane. It should reject unsupported formats, addresses,
clock rates and register combinations deterministically. Add QTest cases for
clock/reset prerequisites, register side effects, DMA bounds, pixel-format
conversion, layer composition, vblank and interrupt acknowledgement.

Start with fixed EDID and one conservative 720x576@50 (576p) mode, but only
when the monitor/EDID advertises that timing and the model validates its pixel
clock. Add higher modes such as 1280x720@60 only as separate, EDID-gated tests.
A test should feed a fixed framebuffer and compare a software-computed scanout
hash or a headless QEMU capture with a golden image.

The Linux H3/H5 device tree gives the concrete register/IRQ/clock map:

- DE2 display clock/reset block at `0x01000000`; mixer0 at
  `0x01100000`, connected to TCON0.
- TCON0 at `0x01c0c000`, `GIC_SPI 86`, with AHB and TCON clocks/resets.
- HDMI controller at `0x01ee0000`, `GIC_SPI 88`, compatible
  `allwinner,sun8i-h3-dw-hdmi`, bus/DDC/TMDS/CEC clocks and controller reset.
- HDMI PHY at `0x01ef0000`, with bus/DDC/PLL_VIDEO clocks and its own reset.
- The DE2 mixer depends on the display clock/reset block; TCON0 connects
  mixer0 output to the HDMI input endpoint. The DMA controller is at
  `0x01c02000`, `GIC_SPI 50`.

Treat that DTS as the resource/IRQ/clock/reset/topology oracle and the Linux
sun4i DRM, TCON and DesignWare HDMI drivers as behavioural references. The H3
datasheet lists DE2.0 and HDMI 1.4 as separate display-subsystem blocks, and
lists Mali-400 MP2 separately in the SoC block diagram. The PHY must be
modelled as the H3-specific block, not as a generic DesignWare HDMI PHY.

## Mali-400 is a separate optional milestone

Mali-400 MP2 is the H3's 3D GPU. It is not the DE2 display controller and is
not required for the first Orbital 2D compositor. The first H3 Orbital port
should render/composite in software on Cortex-A7 and submit a framebuffer to
DE2/TCON/HDMI. Do not block initial desktop output on a Mali driver.

A future hardware-accelerated lane would need a Lima-compatible Mali-400
driver, job-slot/MMU/IRQ support and Mesa integration. A deterministic QEMU
Mali-400 model would be a separate, much larger device-emulation project. It
must not be conflated with the DE2/HDMI model.

## Physical HDMI acceptance

Even a register-accurate QEMU model cannot prove the electrical TMDS signal,
PHY analog characteristics, connector wiring or monitor interoperability.
The final Orange Pi One acceptance must test, on real hardware:

- HPD detection and EDID reads from more than one sink.
- 720x576@50 (576p) as the baseline when advertised by EDID; never force an
  unsupported mode. Keep 1280x720@60 as an optional higher-mode test only
  when the monitor advertises it.
- stable link after cold boot, warm reboot and repeated modeset.
- framebuffer colour bars, text, alpha composition and cursor movement.
- hot unplug/replug recovery, suspend/resume if supported, and audio/CEC
  only if those capabilities are actually implemented.

Record the board revision, SoC variant, kernel/driver commit, monitor model,
captured EDID, selected pixel clock and mode, and serial logs for each run.

## Reference sources

- [QEMU ARM virt machine](https://www.qemu.org/docs/master/system/arm/virt.html)
  documents PCI/PCIe support and the generic virtual board model.
- [QEMU VirtIO-GPU](https://www.qemu.org/docs/master/system/devices/virtio/virtio-gpu.html)
  documents the 2D backend and the separate accelerated backends.
- [QEMU QMP `screendump`](https://qemu.readthedocs.io/en/master/interop/qemu-qmp-ref.html)
  is the deterministic framebuffer capture endpoint (when QEMU is built with
  Pixman).
- [Linux H3/H5 device tree](https://kernel.googlesource.com/pub/scm/linux/kernel/git/torvalds/linux.git/+/master/arch/arm/boot/dts/allwinner/sunxi-h3-h5.dtsi)
  supplies the DE2/mixer/TCON/HDMI/PHY resources and graph endpoints.
- [Linux sun8i DesignWare HDMI driver](https://github.com/torvalds/linux/blob/master/drivers/gpu/drm/sun4i/sun8i_dw_hdmi.c)
  is a behavioural reference for the controller side.
- [Allwinner H3 datasheet v1.2](https://linux-sunxi.org/images/4/4b/Allwinner_H3_Datasheet_V1.2.pdf)
  documents the DE2.0 and HDMI 1.4 capability blocks.

## Current QEMU acceptance implementation

The /redox branch now contains
scripts/test-armv7-virtio-gpu-qemu.sh and calls it after building the source
prefix, full minimal rootfs, production ARMv7 kernel and production loader.
The script performs two sequential captures:

- InitFS marker VIRTIO_GPU_SMOKE FRAME_SUBMITTED 720x576: exact colour-bar
  and black-border checks.
- Rootfs marker ORBITAL_DISPLAY_OPENED: capture after Orbital has opened
  its KMS display and started the Ion login command; require a visible,
  non-uniform scene.

The Base smoke unit is packaged only when ARMV7_GFX_SMOKE=1; standard Base
images remain unchanged. The Base revision is pinned to the exact PR #15
head, and the Orbital recipe installs its smoke session unit only for ARMv7.

The QEMU guest uses two independent copies of the same RedoxFS image:
- VirtIO-MMIO block device for the existing production loader's boot-time
  reads of `usr/lib/boot/kernel` and `usr/lib/boot/initfs`.
- Modern PCI VirtIO block device (`1AF4:1042`) for Base's existing
  `virtio-blkd` driver and the userspace RedoxFS mount. The image bytes and
  hashes are compared before QEMU starts, but separate backing files prevent
  the bootloader transport and runtime block driver from sharing one QEMU
  block backend.

In the opt-in test InitFS, `pcid-spawner --wait-for-storage` waits up to 60
seconds for a real `disk.*` scheme after spawning the PCI class 01:00 driver.
The rootfs unit has a strong dependency on that oneshot service, so the
RedoxFS UUID scan cannot race ahead of `virtio-blkd` scheme registration.
The production InitFS remains asynchronous unless the smoke variable is set.

The first KMS capture checks all eight RGB bars and border corners exactly.
After the rootfs is mounted, the Orbital capture must differ from the first
capture at a minimum number of sampled points; retaining the InitFS test
pattern cannot pass as evidence that Orbital rendered a frame.

This acceptance path has been implemented but is **not yet green**. Compilation
of the driver, initfs packaging, production boot and both QMP captures must
all pass before GFX-1/GFX-2 can be marked accepted.

## Acceptance gates

| Gate | Environment | Proof |
| --- | --- | --- |
| GFX-1 | QEMU virt + VirtIO-GPU 2D | PCI enumeration, driver spawn, KMS scheme, 720x576 mode and exact colour-bar/border capture |
| GFX-2 | QEMU virt + full rootfs + Orbital | Orbital open marker and second visible scanout capture |
| H3-1 | QEMU orangepi-pc + H3 display model | H3 DE2/TCON/HDMI register-model QTests and deterministic frame output |
| H3-2 | QEMU orangepi-pc + Redox | actual H3 display driver, connector and Orbital path |
| HW-1 | Orange Pi One | physical HPD/EDID/TMDS and monitor interoperability |

No gate is considered passed by compilation alone.