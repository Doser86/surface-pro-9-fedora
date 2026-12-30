#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Shows what the screen and Bluetooth see from the Surface pen. Changes nothing.
echo "Pen service: $(systemctl --user is-active sp9-pen.service)"
journalctl --user -u sp9-pen -n 4 --no-pager -o cat
echo
echo ">>> Put the pen TIP ON THE SCREEN (like drawing). While it touches, press the SIDE button 3 times."
echo ">>> Then lift the pen and press the TOP button once. You have 15 seconds."
python3 -I - <<'PY'
import glob, os, select, struct, time
EV = struct.Struct("llHHi"); fds = {}
for ev in glob.glob("/sys/class/input/event*/device"):
    try:
        n = open(ev + "/name").read().strip()
        if n.startswith("sp9-pen"): continue
        if "Stylus" in n or n == "Surface Slim Pen 2 Keyboard":
            fds[os.open("/dev/input/" + ev.split("/")[4], os.O_RDONLY | os.O_NONBLOCK)] = n
    except OSError as e: print("cannot open", ev, e)
NAMES = {320: "pen near screen", 330: "tip touches", 331: "SIDE button", 332: "second side button", 321: "eraser",
         190: "TOP click", 189: "TOP double", 188: "TOP hold"}
cnt = {}; end = time.time() + 15
while time.time() < end and fds:
    r, _, _ = select.select(list(fds), [], [], 0.5)
    for fd in r:
        try: data = os.read(fd, EV.size * 256)
        except OSError: continue
        for i in range(0, len(data) - EV.size + 1, EV.size):
            _, _, typ, code, val = EV.unpack_from(data, i)
            if typ == 1 and val == 1:
                k = f"{fds[fd]}: {NAMES.get(code, 'key ' + str(code))}"
                cnt[k] = cnt.get(k, 0) + 1
                if code not in (320, 330): print("  ", k, flush=True)
for k, v in sorted(cnt.items()): print(f"  {v:4d} x  {k}")
print("RESULT:", "side button seen" if any("SIDE" in k or "second side" in k or "eraser" in k for k in cnt) else "side button NOT seen",
      "|", "top button seen" if any("TOP" in k for k in cnt) else "top button NOT seen (Bluetooth)")
PY
bluetoothctl devices Paired | grep -i pen | while read -r _ mac _; do bluetoothctl info "$mac" | grep -E "^\s*Connected"; done
journalctl --user -u sp9-pen -n 3 --no-pager -o cat | grep -i reconnect
