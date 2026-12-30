# shellcheck shell=bash
# Shared helpers for surface-pro-9-fedora.
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STATE=/var/lib/surface-pro-9-fedora
LOG="${LOG:-$HOME/surface-pro-9-fedora.log}"
TS="$(date +%Y%m%d-%H%M%S)"
ok()    { echo "  ✔ $*"; }
warn()  { echo "  ⚠ $*"; }
die()   { echo "  ✖ $*"; echo "Stopped. Log: $LOG"; exit 1; }
title() { echo; echo "=== $* ==="; }
ask()   { local a; read -r -p "  $1 [Y/n] " a </dev/tty; [[ -z "$a" || "$a" =~ ^[YyJj] ]]; }
backup(){ [ -e "$1" ] && sudo cp -a "$1" "$1.bak-$TS"; return 0; }
surface_kv() { ls -1 /lib/modules 2>/dev/null | grep surface | sort -V | tail -1; }
running_surface() { uname -r | grep -q surface; }
sb_enabled() { mokutil --sb-state 2>/dev/null | grep -qi 'enabled'; }
key_enrolled() { sudo mokutil --test-key "$1" 2>/dev/null | grep -qi 'already enrolled'; }
