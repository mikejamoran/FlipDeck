#!/usr/bin/env bash
#
# find-hinge.sh — discover which input device + key codes the Anbernic RG Rotate's
# hinge Hall sensor reports.
#
# Run from a computer with `adb` and the device connected (USB debugging or
# Wireless debugging). No root required: adb's shell uid can read /dev/input.
#
# On-device with no PC? Start Shizuku and run the getevent commands shown below
# inside its `rish` shell instead.
#
set -euo pipefail

ADB="${ADB:-adb}"

if ! command -v "$ADB" >/dev/null 2>&1; then
  echo "error: '$ADB' not found. Install Android platform-tools, or set ADB=/path/to/adb." >&2
  exit 1
fi

echo "== FlipDeck hinge discovery =="
echo "device: $($ADB get-state 2>/dev/null || echo 'NOT CONNECTED — check USB/Wireless debugging')"
echo

echo "[1/2] Input devices (look for a name like 'gpio-keys' / 'hall', and note its"
echo "      /dev/input/eventN path; flipx reports the hinge on event2):"
echo "------------------------------------------------------------------------------"
# -l: human-readable labels, -p: print device capabilities instead of streaming.
# Show device add lines, names, and any F9/F12 key capabilities.
$ADB shell getevent -lp 2>/dev/null \
  | grep -iE "add device|name:|KEY_F12|KEY_F9|gpio|hall" || true
echo

echo "[2/2] Live event watch across ALL devices. Now SLOWLY swivel the screen open"
echo "      and closed a few times. Expected (per flipx, unconfirmed on this unit):"
echo "        KEY_F12 DOWN = closed,  KEY_F12 UP = open"
echo "        KEY_F9  DOWN = woke from sleep with hinge open"
echo "      Note the eventN path and key codes that fire. Ctrl-C when done."
echo "------------------------------------------------------------------------------"
# -l: labels, -t: timestamps. Watch everything so we don't miss it if the hinge
# is not on event2 on your firmware.
exec "$ADB" shell getevent -lt
