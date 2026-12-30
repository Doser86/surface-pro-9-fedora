#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Removes the camera fix, battery tweaks and app policy installed by install.sh.
# Keeps the surface kernel and the TPM token unless you say yes.
set -uo pipefail
cd "$(dirname "$0")"; . lib/common.sh
echo "Enter your password:"; sudo -v || exit 1
title "Camera"
sudo systemctl disable --now surface-camera-relay.service 2>/dev/null
sudo rm -f /etc/systemd/system/surface-camera-relay.service /usr/local/bin/surface-camera-relay /etc/surface-camera-relay.conf \
  /etc/udev/rules.d/70-hide-ipu6-raw.rules /etc/modprobe.d/v4l2loopback-surface.conf /etc/modules-load.d/v4l2loopback-surface.conf
sudo dkms remove ov5693-surface/1.0 --all >/dev/null 2>&1; sudo dkms remove v4l2loopback/0.15.4 --all >/dev/null 2>&1
rm -f ~/.config/wireplumber/wireplumber.conf.d/60-no-libcamera.conf
ok "Camera parts removed (the kernel's own ov5693 driver is used again)"
title "Battery"
sudo systemctl disable --now sp9-power.service 2>/dev/null
sudo rm -f /etc/systemd/system/sp9-power.service /usr/local/sbin/sp9-power /etc/udev/rules.d/99-sp9-power.rules
systemctl --user disable --now sp9-refresh-rate.service 2>/dev/null
rm -f ~/.config/systemd/user/sp9-refresh-rate.service ~/.local/bin/sp9-refresh-rate
ok "Battery tweaks removed"
systemctl --user disable --now sp9-pen.service 2>/dev/null; rm -f ~/.config/systemd/user/sp9-pen.service ~/.local/bin/sp9-pen-* ~/.local/share/applications/sp9-pen-*.desktop ~/.local/share/plasma/systemsettings/externalmodules/sp9-pen-settings.desktop; rm -rf ~/.local/lib/sp9-pen ~/.local/share/kwin/scripts/sp9-pen-active; kwriteconfig6 --file kwinrc --group Plugins --key sp9-pen-activeEnabled --delete; sudo rm -f /etc/udev/rules.d/70-surface-pen-uaccess.rules; sudo systemctl disable sp9-bt-trust.service 2>/dev/null; sudo rm -f /etc/systemd/system/sp9-bt-trust.service /usr/local/sbin/sp9-bt-trust /etc/modprobe.d/btusb-no-autosuspend.conf /etc/udev/rules.d/71-bluetooth-awake.rules
ok "Pen button setup removed"
sudo rm -f /etc/opt/chrome/policies/managed/surface-m365-apps.json
sudo systemctl daemon-reload; sudo udevadm control --reload; sudo udevadm trigger -s video4linux
if ask "Also remove the TPM unlock (passphrase at every boot again)?"; then
  L="$(lsblk -rnpo NAME,FSTYPE | awk '$2=="crypto_LUKS"{print $1}' | head -1)"
  [ -n "$L" ] && sudo systemd-cryptenroll --wipe-slot=tpm2 "$L" && ok "TPM token removed"
fi
if ask "Also remove the surface kernel (you will boot the normal Fedora kernel)?"; then
  sudo dnf remove -y kernel-surface kernel-surface-devel iptsd libwacom-surface surface-secureboot && ok "Surface kernel removed"
fi
echo "Done. Reboot."
