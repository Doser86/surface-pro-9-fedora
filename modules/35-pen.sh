# shellcheck shell=bash
# 35-pen: Surface Slim Pen 2 – choose what click / double click / hold do, on the top button (Bluetooth)
# and on the side button (screen digitizer). A small user service reads both button devices directly.
# Also makes remembered Bluetooth devices reconnect by themselves.
mod_pen() {
  title "Pen buttons"
  sudo dnf install -y --skip-unavailable python3-pyqt6 python3-evdev python3-dbus python3-gobject playerctl >/dev/null 2>&1
  mkdir -p ~/.local/bin ~/.local/share/applications ~/.config/systemd/user
  install -m 755 "$REPO/pen/sp9-pen-action" ~/.local/bin/sp9-pen-action
  install -m 755 "$REPO/pen/sp9-pen-settings" ~/.local/bin/sp9-pen-settings
  install -m 755 "$REPO/pen/sp9-pen-daemon" ~/.local/bin/sp9-pen-daemon
  mkdir -p ~/.local/lib/sp9-pen && install -m 644 "$REPO/pen/sp9pen.py" ~/.local/lib/sp9-pen/sp9pen.py
  # KWin script: tells the pen service which app is in front (own setups per app, e.g. ViddeArch)
  rm -rf ~/.local/share/kwin/scripts/sp9-pen-active; mkdir -p ~/.local/share/kwin/scripts
  cp -r "$REPO/pen/kwin-active" ~/.local/share/kwin/scripts/sp9-pen-active
  kwriteconfig6 --file kwinrc --group Plugins --key sp9-pen-activeEnabled true
  gdbus call --session --dest org.kde.KWin --object-path /KWin --method org.kde.KWin.reconfigure >/dev/null 2>&1
  sudo cp "$REPO/pen/70-surface-pen-uaccess.rules" /etc/udev/rules.d/
  sudo udevadm control --reload && sudo udevadm trigger -s input && sudo udevadm trigger -s misc
  # remembered Bluetooth devices (pen, headset …) reconnect by themselves: trust them now and at every boot
  sudo cp "$REPO/pen/btusb-no-autosuspend.conf" /etc/modprobe.d/
  sudo cp "$REPO/pen/71-bluetooth-awake.rules" /etc/udev/rules.d/
  sudo udevadm control --reload && sudo udevadm trigger -s usb -a bDeviceClass=e0
  for c in /sys/bus/usb/devices/*/bDeviceClass; do
    [ "$(cat "$c")" = e0 ] && echo on | sudo tee "${c%/*}/power/control" >/dev/null
  done
  sudo systemctl restart bluetooth; sleep 3
  sudo install -m 755 "$REPO/pen/sp9-bt-trust" /usr/local/sbin/sp9-bt-trust
  sudo cp "$REPO/pen/sp9-bt-trust.service" /etc/systemd/system/
  sudo systemctl daemon-reload && sudo systemctl enable sp9-bt-trust.service >/dev/null 2>&1
  sudo /usr/local/sbin/sp9-bt-trust
  if [ -f /etc/bluetooth/main.conf ] && grep -qE '^\s*AutoEnable\s*=\s*false' /etc/bluetooth/main.conf; then
    backup /etc/bluetooth/main.conf; sudo sed -i -E 's/^\s*AutoEnable\s*=\s*false/AutoEnable=true/' /etc/bluetooth/main.conf
  fi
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
  # older versions set the side button through KWin – remove it so a press never acts twice
  local d
  while read -r d; do [ -n "$d" ] && kwriteconfig6 --file kcminputrc --group ButtonRebinds --group TabletTool --group "$d" --key 331 --delete
  done < <(python3 -I -c 'import sys,os; sys.path.insert(0, os.path.expanduser("~/.local/lib/sp9-pen")); import sp9pen; print("\n".join(sp9pen.stylus_devices()))')
  systemctl --user restart sp9-pen.service
  local log i
  for i in $(seq 10); do
    sleep 1
    log=$(journalctl --user -u sp9-pen -n 30 --no-pager -o cat | sed -n '/^Started sp9-pen/h;/^Started sp9-pen/!H;${x;p}')
    grep -q "side button listening" <<<"$log" && break
  done
  grep -q "per-app setups unavailable" <<<"$log" && warn "Own setups per app are not available: $(grep -m1 'per-app' <<<"$log")"
  if grep -q "side button listening" <<<"$log"; then ok "Side button active (click = right click, hold = pan)"
  else warn "Side button not found yet - touch the screen with the pen once"; fi
  if grep -q "top button listening" <<<"$log"; then ok "Top button active (click = screenshot, double = all windows, hold = search)"
  else warn "Top button: pen not connected - press the top button once to wake it (pair it in Bluetooth the first time)"; fi
  ok "Settings: System Settings → Input Devices → Surface Pen (also in the app menu)"
}
