#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
# Fetch ov5693.c for the target linux-surface kernel, then apply the MIPI clock-lane gate.
KV="$1"
BASE="$(echo "$KV" | sed 's/-.*//')"
URL="https://raw.githubusercontent.com/linux-surface/kernel/surface/v$BASE/drivers/media/i2c/ov5693.c"
if command -v curl >/dev/null 2>&1 && curl -fsSL -m 30 -o ov5693.c.new "$URL" && [ -s ov5693.c.new ]; then
  mv ov5693.c.new ov5693.c
  echo "ov5693-surface: using ov5693.c from linux-surface v$BASE"
else
  rm -f ov5693.c.new
  echo "ov5693-surface: download failed, using bundled ov5693.c"
fi
exec python3 -I ./ov5693-fix.py ov5693.c
