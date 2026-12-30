# shellcheck shell=bash
# 35-pen: Surface Slim Pen 2 top button (Bluetooth) – choose what click / double click / hold do.
# A small user service reads the pen's button device directly (Meta+F20 / F19 / F18).
mod_pen() {
  title "Pen top button"
  sudo dnf install -y --skip-unavailable python3-pyqt6 python3-evdev playerctl >/dev/null 2>&1
  mkdir -p ~/.local/bin ~/.local/share/applications ~/.config/systemd/user
  install -m 755 "$REPO/pen/sp9-pen-action" ~/.local/bin/sp9-pen-action
  install -m 755 "$REPO/pen/sp9-pen-settings" ~/.local/bin/sp9-pen-settings
  install -m 755 "$REPO/pen/sp9-pen-daemon" ~/.local/bin/sp9-pen-daemon
  mkdir -p ~/.local/lib/sp9-pen && install -m 644 "$REPO/pen/sp9pen.py" ~/.local/lib/sp9-pen/sp9pen.py
  sudo cp "$REPO/pen/70-surface-pen-uaccess.rules" /etc/udev/rules.d/
  sudo udevadm control --reload && sudo udevadm trigger -s input && sudo udevadm trigger -s misc
  cp "$REPO/pen/sp9-pen.service" ~/.config/systemd/user/
  # older versions used desktop shortcuts – remove them so actions never fire twice
  local a
  for a in click double hold; do
    rm -f ~/.local/share/applications/sp9-pen-$a.desktop
    kwriteconfig6 --file kglobalshortcutsrc --group services --group sp9-pen-$a.desktop --key _launch --delete 2>/dev/null
  done
  local ENTRY="[Desktop Entry]
Type=Application
Name=Surface Pen
Name[nb]=Surface-penn
Comment=Choose what the pen buttons do
Comment[nb]=Velg hva knappene på pennen gjør
Exec=$HOME/.local/bin/sp9-pen-settings
Icon=input-tablet
Categories=Settings;HardwareSettings;
X-KDE-Keywords=pen,stylus,surface,button,penn,knapp,tegnebrett"
  echo "$ENTRY" > ~/.local/share/applications/sp9-pen-settings.desktop
  # also listed in System Settings → Input Devices
  mkdir -p ~/.local/share/plasma/systemsettings/externalmodules
  { echo "$ENTRY"; echo "X-KDE-System-Settings-Parent-Category=input-devices"; echo "X-KDE-Weight=90"; } \
    > ~/.local/share/plasma/systemsettings/externalmodules/sp9-pen-settings.desktop
  [ -f ~/.config/sp9-pen.conf ] || printf 'CLICK=screenshot\nDOUBLE=overview\nHOLD=krunner\n' > ~/.config/sp9-pen.conf
  kbuildsycoca6 >/dev/null 2>&1
  systemctl --user daemon-reload && systemctl --user enable sp9-pen.service >/dev/null 2>&1
  systemctl --user restart sp9-pen.service; sleep 3
  if journalctl --user -u sp9-pen -n 5 --no-pager -o cat | grep -q "listening on"; then
    ok "Pen found - top button active (click = screenshot, double = all windows, hold = search)"
  else
    warn "Pen not found yet - pair it in Bluetooth settings (or press its top button once to wake it)"
  fi
  ok "Settings: System Settings → Input Devices → Surface Pen (also in the app menu)"
}
