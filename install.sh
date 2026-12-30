#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# surface-pro-9-fedora installer. Run it twice:
#   1st run (normal Fedora kernel): surface kernel, camera fix, battery tweaks, optional apps, Secure Boot key.
#   reboot  -> blue "MOK" screen: Enroll MOK -> Continue -> Yes -> your one-time password -> Reboot
#   2nd run (surface kernel):       camera test + back camera, TPM disk unlock (if the disk is encrypted).
# Single parts:  ./install.sh camera | battery | pen | tpm | apps     Undo: ./uninstall.sh
set -uo pipefail
cd "$(dirname "$0")"
LOG="$HOME/surface-pro-9-fedora.log"; export LOG
exec > >(tee -a "$LOG") 2>&1
. lib/common.sh
for m in modules/*.sh; do . "$m"; done

[ "$(id -u)" -ne 0 ] || die "Run as your normal user (not with sudo) - it asks for your password itself."
grep -q '^ID=fedora' /etc/os-release || die "This is for Fedora."
[ "$(uname -m)" = x86_64 ] || die "x86_64 only (Surface Pro 9 with Intel CPU)."
PRODUCT="$(cat /sys/class/dmi/id/product_name 2>/dev/null)"
echo "Device: ${PRODUCT:-unknown}   Fedora $(rpm -E %fedora)   kernel $(uname -r)"
[[ "$PRODUCT" == "Surface Pro 9" ]] || { warn "Made and tested for the Surface Pro 9 (Intel)."; ask "Continue anyway?" || exit 0; }
curl -fsS -m 10 -o /dev/null https://pkg.surfacelinux.com || die "No internet connection."
echo "Enter your password (the one you log in with):"
sudo -v || die "sudo failed"
( while true; do sudo -n true; sleep 50; done ) 2>/dev/null & KEEP=$!; trap 'kill $KEEP 2>/dev/null' EXIT
sudo mkdir -p "$STATE"

enroll_keys() {
  sb_enabled || return 0
  title "Secure Boot keys"
  local KEYS=() C
  C="$(rpm -ql surface-secureboot 2>/dev/null | grep -Ei '\.(cer|der|crt)$' | head -1)"
  [ -n "$C" ] && ! key_enrolled "$C" && KEYS+=("$C")
  sudo test -f /var/lib/dkms/mok.pub && ! key_enrolled /var/lib/dkms/mok.pub && KEYS+=(/var/lib/dkms/mok.pub)
  if [ ${#KEYS[@]} -eq 0 ]; then ok "All keys already enrolled"; NEED_MOK=no; return 0; fi
  sudo mokutil --revoke-import >/dev/null 2>&1
  echo "  Choose a ONE-TIME password (e.g. 1234). You type it once on the blue screen after reboot:"
  sudo mokutil --import "${KEYS[@]}" || die "Key import failed"
  ok "${#KEYS[@]} key(s) waiting for enrollment"; NEED_MOK=yes
}

case "${1:-auto}" in
  camera)  if running_surface; then mod_camera_finish; else mod_camera_build; NEED_MOK=no; enroll_keys; fi; exit 0 ;;
  battery) mod_battery; exit 0 ;;
  pen)     mod_pen; exit 0 ;;
  tpm)     running_surface || die "Boot the surface kernel first."; mod_tpm; exit 0 ;;
  apps)    mod_apps; exit 0 ;;
esac

if ! running_surface; then
  echo; echo "########  STEP 1 of 2  ########"
  mod_kernel
  mod_camera_build
  mod_battery
  mod_pen
  [ -f "$STATE/apps-done" ] || { ask "Install optional apps (codecs, Chrome, Teams/Outlook, ChatGPT, Claude)?" && mod_apps; }
  NEED_MOK=no; enroll_keys
  sudo touch "$STATE/step1-done"
  echo
  echo "================================================================"
  echo "STEP 1 DONE. Reboot now."
  if [ "$NEED_MOK" = yes ]; then
    echo "  1. A BLUE screen appears right after the Surface logo - press a key IMMEDIATELY (10 s timeout)."
    echo "  2. Enroll MOK -> Continue -> Yes -> your one-time password -> Reboot."
    echo "     Missed it? Just run ./install.sh again on the normal kernel and reboot."
  fi
  echo "  3. Log in and run ./install.sh again (step 2)."
  echo "Log: $LOG"
else
  echo; echo "########  STEP 2 of 2  (surface kernel $(uname -r))  ########"
  NEED_MOK=no; enroll_keys
  if [ "$NEED_MOK" = yes ]; then
    echo "A key is still not enrolled - reboot, enroll it on the blue screen, then run ./install.sh again."; exit 0
  fi
  modinfo -n ov5693 2>/dev/null | grep -q /extra/ && ok "Fixed ov5693 driver in use" || warn "Fixed ov5693 driver not in use"
  lsmod | grep -q v4l2loopback && ok "v4l2loopback loaded" || sudo modprobe v4l2loopback || warn "v4l2loopback did not load"
  mod_camera_finish
  if lsblk -rno FSTYPE | grep -q crypto_LUKS && ask "Unlock the encrypted disk with the TPM (no passphrase at boot)?"; then mod_tpm; fi
  [ -f "$STATE/apps-done" ] || { ask "Install optional apps now?" && mod_apps; }
  echo
  echo "================================================================"
  echo "ALL DONE. Pick 'Surface front camera' in Chrome/Teams. Reboot once more to test TPM unlock."
  echo "Measure battery use any time: ./tools/sp9-diagnose.sh   Log: $LOG"
fi
