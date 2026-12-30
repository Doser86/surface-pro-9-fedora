# Fedora on the Surface Pro 9 (Intel) — working camera, better battery, one installer

The Surface Pro 9 runs Fedora well with the [linux-surface](https://github.com/linux-surface/linux-surface) kernel —
except for one big thing: **the built-in camera gives no picture**. The linux-surface feature table still lists
the Surface Pro 9 cameras as not working.

This repository makes the **front camera work in every app** (Chrome, Teams, Firefox, …), adds a few
**measured battery tweaks**, and sets the whole machine up with **one script you run twice**.

> Tested on: Surface Pro 9, Intel Core i5-1245U, Fedora 45 KDE Plasma, kernel 7.3.10-surface, Secure Boot on, LUKS encrypted disk.

## Install

```bash
curl -fsSL https://github.com/Doser86/surface-pro-9-fedora/archive/refs/heads/main.tar.gz | tar xz
cd surface-pro-9-fedora-main
./install.sh
```

1. **Step 1** (on the normal Fedora kernel) installs the surface kernel, the camera fix and the battery tweaks,
   and asks whether you want optional apps. At the end it asks you to pick a **one-time password**.
2. **Reboot.** A **blue screen** appears right after the Surface logo — press a key **straight away** (10 s timeout),
   choose **Enroll MOK → Continue → Yes**, type the one-time password, **Reboot**.
3. Log in and run **`./install.sh`** again (**step 2**): it tests the camera, sets up the back camera if it works,
   and offers **TPM unlock** so you no longer type the disk passphrase at boot.

Then choose **"Surface front camera"** in your browser or video-call app.

Run single parts later with `./install.sh camera | battery | pen | tpm | apps`. Undo everything with `./uninstall.sh`.

**Before you start:** in Surface UEFI (hold *Volume Up* + power) turn **Secured-core off** and set Secure Boot to
**"Microsoft & 3rd party CA"**, otherwise the Surface will not boot Linux from USB.

## What it does

| Part | What | Status |
|---|---|---|
| Kernel | linux-surface kernel, `iptsd` (touch/pen), `libwacom-surface`, Secure Boot key | ✅ tested |
| Type Cover at disk prompt | Surface keyboard modules in the initramfs | ✅ tested |
| **Front camera** | fixed `ov5693` driver (DKMS) → libcamera → GStreamer → virtual webcam | ✅ picture in Chrome |
| On-demand camera (LED only on while used) | relay listens for v4l2loopback's client-usage event | ⚠️ new — being confirmed |
| Back camera | same path, only enabled if a test capture gives frames | ⚠️ not confirmed yet |
| Camera in Firefox | should work (normal V4L2 webcam) | ⚠️ not tested yet |
| Battery: 60 Hz on battery / 120 Hz on charger | KDE `kscreen-doctor`, switches on charger change | ✅ tested |
| Battery: PCI runtime PM (touch/pen excluded) | `sp9-power`, re-applied by udev | ⚠️ new |
| Pen top button (Bluetooth) | click / double click / hold → your choice in *System Settings → Input Devices → Surface Pen* | ✅ tested |
| Pen side button | click / double / hold, each with its own action (right click, pan, keys …) | ⚠️ new |
| Pen settings app | one window for all buttons, *start at login* on/off | ⚠️ new |
| TPM unlock | `systemd-cryptenroll` with PCR 7, passphrase kept as fallback | ✅ enrolled — boot without passphrase being confirmed |
| One combined installer | built from the steps above | ⚠️ the steps were tested one by one; the combined script is new — please report issues |
| Optional apps | codecs, Chrome, Teams & Outlook web apps, ChatGPT, Claude | ✅ tested |

## Why the camera did not work — and the fix

Three separate problems had to be solved, and they were found by measuring each layer on its own:

1. **The sensor sent no frames.** The OV5693 front sensor on IPU6 Surface devices needs its MIPI clock lane
   gated while idle (register `MIPI_CTRL00` 0x4800, bit 5). The linux-surface 7.3 kernel does not set it.
   → `camera/ov5693-dkms` rebuilds the driver with that one write. It re-downloads the matching
   `ov5693.c` from linux-surface for every kernel update and patches it, so it keeps working.
   Measured: **0 frames before, 15/15 after.**
2. **The binned sensor mode is unreliable.** At 1296×972 the stream hangs or delivers garbage; the full
   2592×1944 mode works every time. → the relay always captures full resolution and scales to 1280×960 itself.
3. **PipeWire's libcamera bridge hangs** with this setup (pipewire 1.6.12, libcamera 0.7.2), even though
   libcamera on its own delivers 30/30 frames with the exact same configuration.
   → we bypass it: a small relay (`camera/surface-camera-relay`) feeds a **v4l2loopback** virtual webcam.
   It listens for v4l2loopback's *client usage* event, so the real camera — and its privacy LED — is only on
   while an app is actually streaming. The 32 raw "Intel IPU6 ISYS Capture" nodes, which never give a picture,
   are hidden from normal apps.

## Pen

Pair the **Surface Slim Pen 2** in *System Settings → Bluetooth* (hold the top button 5–7 s until the light blinks).

Open **System Settings → Input Devices → Surface Pen** (or *Surface Pen* in the app menu) to decide what every button does.
Pick a **ready-made setup** (everyday use, drawing & CAD, presenting, notes) or choose each button yourself:

- **Top button** — *click*, *double click* and *press and hold* each get their own action: area screenshot,
  all windows, show desktop, search, play/pause, **press any key combination** (e.g. `Ctrl+Z` for undo in a
  drawing app), **open any app**, **run any command**, or nothing. A *Test* button tries it right away.
- **Side button** (along the pen, near the tip) — the same three choices: **click, click twice, press and hold**,
  with every action above plus **right click**, **middle click** and **left click** (held down while you
  hold the button – handy for panning in drawing and CAD apps). Works without Bluetooth.
- **Own setup per app** — e.g. ViddeArch: pick *Applies to → + Own setup for an app …*; when that app is in
  front the pen uses its own choices (*Same as for all apps* keeps the standard one). ViddeArch gets a
  drawing setup automatically if it is installed. A tiny KWin script reports the active app.
- **Find the button** — not sure which button is which? Turn it on and press the pen: the matching row
  lights up (nothing is run meanwhile).
- **Start the pen service when I log in** — on or off.

Changes are saved and used immediately (no Save button). Remembered Bluetooth devices – the pen,
headsets, mice – are marked *trusted* at every boot so they reconnect by themselves. Because the settings are system-wide they work in every app, drawing and CAD
programs included.

How it works: the top button sends **Meta+F20 / F19 / F18** over Bluetooth; a small user service
(`sp9-pen-daemon`) reads that device directly. The side button is the digitizer's `BTN_STYLUS` (331); the same
service times click / double / hold itself and sends mouse buttons through a virtual mouse.
*Security note:* "press keys" and mouse clicks use a virtual keyboard/mouse (`/dev/uinput`); the installer lets the logged-in user
open it, the same approach Steam Input uses.

## Battery

Idle with the screen on (16 % brightness) the test device used about **7.2 W** after the tweaks.
Measure your own with:

```bash
./tools/sp9-diagnose.sh
```

It keeps the screen on while measuring (fair numbers) and shows CPU package C-states, Panel Self Refresh,
top CPU users and wakeups. Notes:

- Fedora's `tuned` already switches to `balanced-battery` on battery — nothing to change there.
- **Hibernate is not possible** with Secure Boot on: the kernel lockdown blocks it. Only s2idle sleep is available.
- Docked all day? Surface UEFI has **Battery Limit Mode** (stops charging at 50 %) — good for battery health.
- PCIe ASPM `powersupersave` on battery is available but **off by default** (some NVMe drives dislike it):
  set `ASPM_ON_BATTERY=yes` in `/etc/sp9-power.conf` and run `sudo sp9-power`.

## Credits

Most of this stands on other people's work — see [CREDITS.md](CREDITS.md). In short:
[linux-surface](https://github.com/linux-surface/linux-surface) (kernel and tools),
the July 2026 linux-media patch series *"media: Enable the OV5693 front camera on IPU6 Surface devices"*
and linux-surface PR #2171 (the register fix),
[v4l2loopback](https://github.com/umlaeute/v4l2loopback), libcamera, GStreamer, PipeWire,
[claude-desktop-debian](https://github.com/aaddrick/claude-desktop-debian) and Fedora / RPM Fusion.

## License

GPL-2.0 (the camera driver is derived from the Linux kernel). See [LICENSE](LICENSE).

---

### 🇳🇴 Kort på norsk

Fedora på Surface Pro 9 med **fungerende kamera**, bedre batteri og ett installasjonsskript. Kjør `./install.sh`,
start på nytt (godkjenn nøkkelen på den blå skjermen), og kjør `./install.sh` en gang til. Velg så
«Surface front camera» i Chrome eller Teams.
