# shellcheck shell=bash
# 50-apps: optional everyday apps. Each one is asked separately.
mod_apps() {
  title "Optional apps"
  if ask "Video/audio codecs (RPM Fusion, full ffmpeg, Intel video acceleration)?"; then
    local FV; FV="$(rpm -E %fedora)"
    rpm -q rpmfusion-free-release >/dev/null 2>&1 || sudo dnf install -y \
      "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$FV.noarch.rpm" \
      "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$FV.noarch.rpm" >/dev/null 2>&1
    sudo dnf swap -y ffmpeg-free ffmpeg --allowerasing >/dev/null 2>&1 || true
    sudo dnf install -y --skip-unavailable intel-media-driver >/dev/null 2>&1 || true
    rpm -q ffmpeg >/dev/null 2>&1 && ok "Codecs" || warn "Codecs: full ffmpeg not installed"
  fi
  if ask "Google Chrome?"; then
    sudo dnf install -y https://dl.google.com/linux/direct/google-chrome-stable_current_x86_64.rpm >/dev/null && ok "Chrome"
  fi
  if command -v google-chrome >/dev/null && ask "Microsoft Teams and Outlook as desktop apps (Chrome web apps)?"; then
    sudo mkdir -p /etc/opt/chrome/policies/managed
    printf '%s\n' '{"WebAppInstallForceList":[{"url":"https://teams.microsoft.com/v2/","default_launch_container":"window","create_desktop_shortcut":true,"fallback_app_name":"Teams"},{"url":"https://outlook.office.com/mail/","default_launch_container":"window","create_desktop_shortcut":true,"fallback_app_name":"Outlook"}]}' \
      | sudo tee /etc/opt/chrome/policies/managed/surface-m365-apps.json >/dev/null
    ok "Teams and Outlook appear in the app menu after Chrome's next start (sign in once in each)"
  fi
  if ask "ChatGPT desktop app (official OpenAI .rpm, preview)?"; then
    sudo dnf install -y https://persistent.oaistatic.com/codex-app-prod/linux/rpm/latest/chatgpt.x86_64.rpm >/dev/null && ok "ChatGPT"
  fi
  if ask "Claude desktop app (Anthropic's official Linux build, repackaged as .rpm by claude-desktop-debian)?"; then
    sudo curl -fsSL https://pkg.claude-desktop-debian.dev/rpm/claude-desktop-unofficial.repo -o /etc/yum.repos.d/claude-desktop-unofficial.repo \
      && sudo dnf install -y claude-desktop-unofficial >/dev/null && ok "Claude"
  fi
  sudo touch "$STATE/apps-done"
}
