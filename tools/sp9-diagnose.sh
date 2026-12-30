#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# sp9-diagnose: measure Surface Pro 9 power use and show what keeps it awake. Changes nothing.
# Unplug the charger, close other apps, don't touch the device while it measures (~3 min).
set -uo pipefail
if [ -z "${SP9_INHIBITED:-}" ] && command -v kde-inhibit >/dev/null; then
  SP9_INHIBITED=1 exec kde-inhibit --power --screenSaver "$0" "$@"   # keep the screen on: fair numbers
fi
OUT="$HOME/sp9-diagnose-$(date +%Y%m%d-%H%M).txt"; exec > >(tee "$OUT") 2>&1
t(){ echo; echo "=== $* ==="; }; r(){ cat "$1" 2>/dev/null; }
B="$(ls -d /sys/class/power_supply/BAT* | head -1)"
watts(){ local S=0 N=0 P; for i in $(seq 1 "$1"); do P="$(r $B/power_now)"; [ -z "$P" ] && P=$(( $(r $B/current_now) * $(r $B/voltage_now) / 1000000 )); S=$((S+P)); N=$((N+1)); sleep 5; done; echo $((S/N)); }
fmt(){ echo "$(($1/1000000)).$(( ($1/100000)%10 )) W"; }

t "Battery"
echo "Status $(r $B/status), $(r $B/capacity)%, health $(( $(r $B/energy_full)*100/$(r $B/energy_full_design) ))%, cycles $(r $B/cycle_count)"
[ "$(r $B/status)" = Discharging ] || { echo "Unplug the charger and run again."; exit 1; }
echo "Enter your password if asked (for C-state and PSR readings):"; sudo -v

t "Idle power, screen on (60 s)"
P1="$(watts 12)"; echo "  $(fmt "$P1")  ->  about $(( $(r $B/energy_full) / P1 )) h on a full battery"

t "CPU package C-states (30 s) - high Pkg%pc8/pc10 is good"
command -v turbostat >/dev/null || sudo dnf install -y kernel-tools >/dev/null 2>&1
sudo turbostat --quiet --show Pkg%pc2,Pkg%pc3,Pkg%pc6,Pkg%pc8,Pkg%pc10,PkgWatt --interval 30 --num_iterations 1 2>/dev/null | tail -2

t "Panel Self Refresh (display idles without the GPU)"
sudo sh -c 'cat /sys/kernel/debug/dri/*/i915_edp_psr_status 2>/dev/null | grep -E "Status|enabled|PSR mode" | head -4' || echo "  not readable"

t "Profiles"
echo "  tuned: $(tuned-adm active 2>/dev/null | sed 's/.*: //')   EPP: $(r /sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference)"
echo "  display: $(kscreen-doctor -o 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g' | grep -oE '[0-9]+x[0-9]+@[0-9.]+\*' | head -1)"

t "Top CPU users (10 s)"
LC_ALL=C top -b -d 10 -n 2 | awk '/^ *PID/{b++} b==2 && $9+0>0.3 {printf "  %5s%%  %s\n",$9,$12}' | head -10

t "Wakeups (powertop, 20 s)"
command -v powertop >/dev/null || sudo dnf install -y powertop >/dev/null 2>&1
sudo powertop --time=20 --csv=/tmp/pt.csv >/dev/null 2>&1 && sed -n '/Overview of Software Power Consumers/,/^$/p' /tmp/pt.csv | head -14
echo; echo "Saved: $OUT"
