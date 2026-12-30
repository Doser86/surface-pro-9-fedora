# shellcheck shell=bash
# 35-pen: Surface Slim Pen 2 top button (Bluetooth) – choose what click / double click / hold do.
mod_pen() {
  title "Pen top button"
  sudo dnf install -y --skip-unavailable kdialog playerctl >/dev/null 2>&1
  mkdir -p ~/.local/bin ~/.local/share/applications
  install -m 755 "$REPO/pen/sp9-pen-action" ~/.local/bin/sp9-pen-action
  install -m 755 "$REPO/pen/sp9-pen-settings" ~/.local/bin/sp9-pen-settings
  local a
  for a in click double hold; do
    cat > ~/.local/share/applications/sp9-pen-$a.desktop <<EOD
[Desktop Entry]
Type=Application
Name=Surface Pen: $a
Exec=$HOME/.local/bin/sp9-pen-action $a
NoDisplay=true
StartupNotify=false
X-KDE-GlobalAccel-CommandShortcut=true
EOD
  done
  cat > ~/.local/share/applications/sp9-pen-settings.desktop <<EOD
[Desktop Entry]
Type=Application
Name=Surface Pen button
Comment=Choose what the pen's top button does
Exec=$HOME/.local/bin/sp9-pen-settings
Icon=input-tablet
Categories=Settings;
EOD
  [ -f ~/.config/sp9-pen.conf ] || printf 'CLICK=screenshot\nDOUBLE=overview\nHOLD=krunner\n' > ~/.config/sp9-pen.conf
  systemctl --user stop plasma-kglobalaccel.service 2>/dev/null; sleep 1
  [ -e ~/.config/kglobalshortcutsrc ] && cp -a ~/.config/kglobalshortcutsrc ~/.config/kglobalshortcutsrc.bak-$TS
  kwriteconfig6 --file kglobalshortcutsrc --group services --group sp9-pen-click.desktop  --key _launch "Meta+F20"
  kwriteconfig6 --file kglobalshortcutsrc --group services --group sp9-pen-double.desktop --key _launch "Meta+F19"
  kwriteconfig6 --file kglobalshortcutsrc --group services --group sp9-pen-hold.desktop   --key _launch "Meta+F18"
  kbuildsycoca6 >/dev/null 2>&1
  systemctl --user start plasma-kglobalaccel.service 2>/dev/null
  ok "Top button: click = screenshot, double click = all windows, hold = search"
  ok "Change it any time: app menu → 'Surface Pen button'"
  echo "  Side button: System Settings → Drawing Tablet → Pen → buttons (right click, middle click, keys …)"
}
