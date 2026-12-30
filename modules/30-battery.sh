# shellcheck shell=bash
# 30-battery: power tweaks measured on a Surface Pro 9 (i5-1245U).
mod_battery() {
  title "Battery"
  sudo install -m 755 "$REPO/power/sp9-power" /usr/local/sbin/sp9-power
  [ -f /etc/sp9-power.conf ] || sudo cp "$REPO/power/sp9-power.conf" /etc/sp9-power.conf
  sudo cp "$REPO/power/99-sp9-power.rules" /etc/udev/rules.d/
  sudo cp "$REPO/power/sp9-power.service" /etc/systemd/system/
  sudo systemctl daemon-reload && sudo systemctl enable --now sp9-power.service >/dev/null 2>&1
  sudo udevadm control --reload
  ok "PCI runtime power management on (touch/pen excluded), re-applied on charger change"
  if command -v kscreen-doctor >/dev/null; then
    mkdir -p ~/.local/bin ~/.config/systemd/user
    install -m 755 "$REPO/power/sp9-refresh-rate" ~/.local/bin/sp9-refresh-rate
    cp "$REPO/power/sp9-refresh-rate.service" ~/.config/systemd/user/
    systemctl --user daemon-reload && systemctl --user enable --now sp9-refresh-rate.service >/dev/null 2>&1
    ok "Display: 60 Hz on battery, 120 Hz on the charger"
  else
    warn "kscreen-doctor not found (not KDE?) - refresh-rate switching skipped"
  fi
  ok "Camera relay idles at 1 placeholder frame per second (built in)"
}
