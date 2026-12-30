# Credits

## Work by others that this repository uses

| Project | What we use | License |
|---|---|---|
| [linux-surface](https://github.com/linux-surface/linux-surface) | `kernel-surface`, `iptsd`, `libwacom-surface`, `surface-secureboot`, Fedora repository, the `ov5693.c` driver source from [linux-surface/kernel](https://github.com/linux-surface/kernel) | GPL-2.0 / MIT |
| *"media: Enable the OV5693 front camera on IPU6 Surface devices"* (linux-media, July 2026, [patchew](https://patchew.org/linux/20260717132021.18034-1-fernandorimoli11@gmail.com/)) | Identified that the OV5693 needs the MIPI clock lane gated (0x4800, bit 5) on IPU6. Our DKMS fix applies only that register write. | GPL-2.0 |
| linux-surface PR #2171 (Arsalan Naeem) | Original discovery of the 0x4800 register write, credited in the patch series above | GPL-2.0 |
| [v4l2loopback](https://github.com/umlaeute/v4l2loopback) (IOhannes m zmölnig and contributors) | Virtual webcam devices and the client-usage event | GPL-2.0 |
| [libcamera](https://libcamera.org), [GStreamer](https://gstreamer.freedesktop.org), [PipeWire](https://pipewire.org) | Camera stack | LGPL / MIT |
| [claude-desktop-debian](https://github.com/aaddrick/claude-desktop-debian) | `.rpm` repackaging of Anthropic's official Linux build (optional app) | see project |
| [Fedora](https://fedoraproject.org), [RPM Fusion](https://rpmfusion.org), systemd, tuned, KDE Plasma | Everything else | various |

## Done in this repository

- Packaging the OV5693 register fix as a **DKMS module that re-fetches and re-patches the matching driver
  source on every kernel update**.
- Finding that the **binned sensor mode (1296×972) is unreliable** on the Surface Pro 9 and that the full
  mode works every time, and using it as the workaround.
- Finding that **PipeWire's libcamera bridge hangs** while libcamera itself works, and bypassing it with an
  **on-demand v4l2loopback relay** (`camera/surface-camera-relay`) that only turns the camera on while an app streams.
- Hiding the raw IPU6 capture nodes from apps with a udev rule.
- Enrolling **all Secure Boot keys in one MOK step**, TPM unlock with the Surface keyboard working at the disk prompt.
- Battery: measured on the device, 60/120 Hz switching on charger change, PCI runtime PM excluding touch/pen,
  and a diagnose tool.
