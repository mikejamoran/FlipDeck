#!/usr/bin/env bash
#
# watch-hinge.sh — human-readable OPEN / CLOSED monitor, once find-hinge.sh has
# told you which node and key codes the hinge uses.
#
# Usage:
#   ./watch-hinge.sh                              # defaults to /dev/input/event2
#   EVENT=/dev/input/event5 ./watch-hinge.sh      # override the node
#   ADB=/path/to/adb ./watch-hinge.sh             # override adb
#
# If your unit reports different key codes, edit the KEY_* cases below.
#
set -euo pipefail

ADB="${ADB:-adb}"
EVENT="${EVENT:-/dev/input/event2}"

if ! command -v "$ADB" >/dev/null 2>&1; then
  echo "error: '$ADB' not found. Install platform-tools or set ADB=/path/to/adb." >&2
  exit 1
fi

echo "Watching $EVENT — swivel the device. Ctrl-C to stop."
echo "----------------------------------------------------"

# getevent -l on a single device prints columns: TYPE  CODE  VALUE
# e.g.   EV_KEY       KEY_F12              DOWN
$ADB shell getevent -l "$EVENT" | while read -r _type code value _rest; do
  ts="$(date +%T)"
  case "$code" in
    KEY_F12)
      case "$value" in
        DOWN) echo "$ts  HINGE: CLOSED" ;;
        UP)   echo "$ts  HINGE: OPEN" ;;
      esac
      ;;
    KEY_F9)
      [ "$value" = "DOWN" ] && echo "$ts  WAKE:  opened from sleep"
      ;;
  esac
done
