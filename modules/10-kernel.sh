# shellcheck shell=bash
# 10-kernel: linux-surface kernel (touch, pen, battery, cameras), keyboard at the disk-unlock prompt.
mod_kernel() {
  title "System update"
  sudo dnf upgrade -y --refresh || warn "dnf upgrade reported errors - continuing"

  title "Type Cover keyboard at the disk-encryption prompt"
  echo 'add_drivers+=" surface_aggregator surface_aggregator_registry surface_aggregator_hub surface_hid_core surface_hid intel_lpss intel_lpss_pci 8250_dw "' \
    | sudo tee /etc/dracut.conf.d/90-surface-keyboard.conf >/dev/null
  ok "Surface keyboard modules are added to the initramfs"

  title "linux-surface kernel"
  [ -f /etc/yum.repos.d/linux-surface.repo ] || sudo curl -fsSL -o /etc/yum.repos.d/linux-surface.repo \
      https://pkg.surfacelinux.com/fedora/linux-surface.repo || die "Could not add the linux-surface repository"
  ok "linux-surface repository"
  sudo dnf install -y --allowerasing kernel-surface kernel-surface-devel iptsd libwacom-surface \
    || die "kernel-surface could not be installed"
  sudo dnf install -y --skip-unavailable kernel-surface-default-watchdog >/dev/null 2>&1 || true
  local K; K="$(ls -t /boot/vmlinuz-*surface* 2>/dev/null | head -1)"
  [ -n "$K" ] || die "No surface kernel found in /boot"
  sudo grubby --set-default "$K" >/dev/null && ok "Default kernel: $(basename "$K")"
  if sb_enabled; then
    sudo dnf install -y surface-secureboot >/dev/null || die "surface-secureboot could not be installed"
    ok "Secure Boot key for the surface kernel installed (enrolled at the end)"
  else
    ok "Secure Boot is off - no key needed"
  fi
}
