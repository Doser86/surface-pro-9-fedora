# shellcheck shell=bash
# 20-camera: front (and back, if it works) camera as normal webcams for every app.
#   ov5693 driver + MIPI clock-lane gate (DKMS) -> libcamera -> GStreamer -> v4l2loopback, on demand.
V4L2LOOPBACK_VERSION=0.15.4

mod_camera_build() {
  local KV; KV="$(surface_kv)"; [ -n "$KV" ] || die "No surface kernel modules found - run the kernel step first"
  title "Camera: tools"
  sudo dnf install -y dkms gcc make python3 curl libcamera libcamera-tools gstreamer1-plugins-base gstreamer1-plugins-good >/dev/null \
    || die "Could not install build tools"
  if ! ls /usr/lib64/gstreamer-1.0/libgstlibcamera.so >/dev/null 2>&1; then
    local PK; PK="$(dnf repoquery -q --whatprovides '*/gstreamer-1.0/libgstlibcamera.so' --qf '%{name}\n' 2>/dev/null | head -1)"
    [ -n "$PK" ] && sudo dnf install -y "$PK" >/dev/null 2>&1
  fi
  ls /usr/lib64/gstreamer-1.0/libgstlibcamera.so >/dev/null 2>&1 || die "GStreamer libcamera plugin missing"
  ok "dkms, libcamera and GStreamer ready"

  title "Camera: ov5693 driver with the IPU6 fix (DKMS, kernel $KV)"
  sudo dkms remove ov5693-surface/1.0 --all >/dev/null 2>&1 || true
  [ -d /usr/src/ov5693-surface-1.0 ] && sudo mv /usr/src/ov5693-surface-1.0 "/usr/src/ov5693-surface-1.0.bak-$TS"
  sudo cp -r "$REPO/camera/ov5693-dkms" /usr/src/ov5693-surface-1.0
  sudo dkms install ov5693-surface/1.0 -k "$KV" || die "ov5693 build failed"
  ok "ov5693 rebuilt with the clock-lane gate (rebuilds itself on kernel updates)"

  title "Camera: v4l2loopback $V4L2LOOPBACK_VERSION (DKMS)"
  if ! sudo dkms status "v4l2loopback/$V4L2LOOPBACK_VERSION" 2>/dev/null | grep -q "$KV.*installed"; then
    local T; T="$(mktemp -d)"
    curl -fsSL -o "$T/l.tgz" "https://codeload.github.com/umlaeute/v4l2loopback/tar.gz/refs/tags/v$V4L2LOOPBACK_VERSION" \
      && tar xzf "$T/l.tgz" -C "$T" || die "Could not download v4l2loopback"
    [ -d "/usr/src/v4l2loopback-$V4L2LOOPBACK_VERSION" ] && sudo mv "/usr/src/v4l2loopback-$V4L2LOOPBACK_VERSION" "/usr/src/v4l2loopback-$V4L2LOOPBACK_VERSION.bak-$TS"
    sudo cp -r "$T/v4l2loopback-$V4L2LOOPBACK_VERSION" /usr/src/
    sudo dkms install "v4l2loopback/$V4L2LOOPBACK_VERSION" -k "$KV" || die "v4l2loopback build failed"
  fi
  sudo cp "$REPO/camera/v4l2loopback-surface.conf" /etc/modprobe.d/v4l2loopback-surface.conf
  echo v4l2loopback | sudo tee /etc/modules-load.d/v4l2loopback-surface.conf >/dev/null
  ok "Virtual webcams /dev/video50 (front) and /dev/video51 (back) load at boot"

  title "Camera: relay service, device cleanup, PipeWire"
  sudo install -m 755 "$REPO/camera/surface-camera-relay" /usr/local/bin/surface-camera-relay
  sudo cp "$REPO/camera/surface-camera-relay.service" /etc/systemd/system/
  [ -f /etc/surface-camera-relay.conf ] || echo "FRONT_SIZE=2584x1944" | sudo tee /etc/surface-camera-relay.conf >/dev/null
  sudo cp "$REPO/camera/70-hide-ipu6-raw.rules" /etc/udev/rules.d/
  sudo systemctl daemon-reload && sudo systemctl enable surface-camera-relay.service >/dev/null 2>&1
  mkdir -p ~/.config/wireplumber/wireplumber.conf.d
  cp "$REPO/camera/60-no-libcamera.conf" ~/.config/wireplumber/wireplumber.conf.d/
  chrome_pipewire_flag_off
  ok "Relay enabled, raw IPU6 nodes hidden, PipeWire's libcamera bridge disabled"
}

chrome_pipewire_flag_off() {
  local LS="$HOME/.config/google-chrome/Local State"
  [ -f "$LS" ] || return 0
  pgrep -x chrome >/dev/null && { warn "Close Chrome so its camera setting can be reset"; read -r -p "  Press Enter when Chrome is closed " _ </dev/tty; }
  cp -a "$LS" "$LS.bak-$TS"
  python3 -I - "$LS" <<'PY'
import json, sys
p = sys.argv[1]; d = json.load(open(p, encoding="utf-8"))
l = d.get("browser", {}).get("enabled_labs_experiments", [])
n = [x for x in l if not x.startswith("enable-webrtc-pipewire-camera")]
if n != l:
    d["browser"]["enabled_labs_experiments"] = n
    json.dump(d, open(p, "w", encoding="utf-8"))
    print("  ✔ Chrome: PipeWire camera flag reset to default")
PY
}

mod_camera_finish() {
  title "Camera: back camera"
  sudo systemctl stop surface-camera-relay.service 2>/dev/null
  local OUT N SZ NAME=""
  OUT="$(sudo timeout 15 cam -c 2 --capture=10 2>&1)"
  N="$(echo "$OUT" | grep -c 'seq:')"
  SZ="$(echo "$OUT" | grep -oE 'configuring streams: \(0\) [0-9]+x[0-9]+' | grep -oE '[0-9]+x[0-9]+$' | tail -1)"
  if [ "${N:-0}" -gt 0 ] && [ -n "$SZ" ]; then
    for C in '\\_SB_.PC00.I2C2.CAMR' '\_SB_.PC00.I2C2.CAMR'; do
      sudo timeout 15 gst-launch-1.0 -q libcamerasrc camera-name="$C" ! "video/x-raw,width=${SZ%x*},height=${SZ#*x}" ! fakesink num-buffers=5 >/dev/null 2>&1 && { NAME="$C"; break; }
    done
  fi
  { echo "FRONT_SIZE=2584x1944"; [ -n "$NAME" ] && { echo "BACK_SIZE=$SZ"; echo "BACK_NAME=$NAME"; }; } \
    | sudo tee /etc/surface-camera-relay.conf >/dev/null
  [ -n "$NAME" ] && ok "Back camera works ($SZ) - shown as 'Surface back camera'" || warn "Back camera gave no frames - only the front camera is set up"
  sudo systemctl restart surface-camera-relay.service; sleep 3
  systemctl --user restart pipewire wireplumber 2>/dev/null; sleep 2

  title "Camera: test"
  if timeout 25 gst-launch-1.0 -q v4l2src device=/dev/video50 num-buffers=90 ! fakesink >/dev/null 2>&1; then
    ok "Front camera delivers frames to apps"
  else
    warn "Front camera test failed:"; sudo journalctl -u surface-camera-relay -n 8 --no-pager -o cat | sed 's/^/    /'
  fi
}
