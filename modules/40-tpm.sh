# shellcheck shell=bash
# 40-tpm: unlock the encrypted disk with the TPM (like BitLocker). Your passphrase stays as a fallback.
# Must run on the surface kernel AFTER all Secure Boot keys are enrolled (it binds to PCR 7).
mod_tpm() {
  title "TPM disk unlock"
  local LUKS UUID
  LUKS="$(lsblk -rnpo NAME,FSTYPE | awk '$2=="crypto_LUKS"{print $1}')"
  [ "$(echo "$LUKS" | grep -c .)" -eq 1 ] || { warn "No single encrypted disk found - skipped"; return 0; }
  systemd-cryptenroll --tpm2-device=list 2>/dev/null | grep -q /dev/ || { warn "No TPM found - skipped"; return 0; }
  UUID="$(sudo cryptsetup luksUUID "$LUKS")"
  echo 'add_dracutmodules+=" tpm2-tss "' | sudo tee /etc/dracut.conf.d/91-tpm2.conf >/dev/null
  backup /etc/crypttab
  echo "  Enter your DISK ENCRYPTION passphrase when asked (twice):"
  sudo systemd-cryptenroll --wipe-slot=tpm2 "$LUKS" >/dev/null 2>&1 || true
  sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 "$LUKS" || { warn "TPM enrollment failed - passphrase unchanged"; return 0; }
  sudo awk -v u="$UUID" '$0 ~ u && $0 !~ /tpm2-device=/ { if (NF>=4) $4=$4",tpm2-device=auto"; else if (NF==3) $4="tpm2-device=auto" } {print}' \
    /etc/crypttab | sudo tee /etc/crypttab.new >/dev/null
  grep -q "$UUID" /etc/crypttab.new && sudo mv /etc/crypttab.new /etc/crypttab || die "crypttab update failed (original untouched)"
  echo "  Rebuilding initramfs (1-2 min) ..."
  sudo dracut -f --regenerate-all >/dev/null 2>&1 && ok "TPM unlock ready - no passphrase at next boot" || warn "dracut reported errors"
  echo "  If you ever enroll a new Secure Boot key or change UEFI settings, run: ./install.sh tpm"
}
