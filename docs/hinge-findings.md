# Hinge findings (record what the real device reports)

Fill this in by running `spike/find-hinge.sh` and `spike/watch-hinge.sh`. Everything
the launcher builds on depends on these being confirmed, not assumed.

## Device / firmware

- Model: Anbernic RG Rotate
- Android version: 12 (confirm: `adb shell getprop ro.build.version.release`)
- Firmware/build: `________` (`adb shell getprop ro.build.display.id`)

## Input node

- Hinge fires on: `/dev/input/event____`
- Device name (from `getevent -lp`): `____________________`
- _(flipx assumes `event2` — confirm, since OTA builds can renumber.)_

## Key codes

| Physical action            | Key code   | Value (DOWN/UP) |
|----------------------------|------------|-----------------|
| Swivel **closed**          | `________` | `________`      |
| Swivel **open**            | `________` | `________`      |
| Wake from sleep, hinge open| `________` | `________`      |

_(flipx reports: KEY_F12 DOWN=closed / UP=open, KEY_F9 DOWN=wake-open.)_

## Behaviour notes

- Flip → event latency feels: `instant / slight lag / ____ ms`
- Does a slow/partial swivel produce bounce (multiple events)? `yes / no`
- Does stock Android auto-rotate fight a fixed-orientation app? `yes / no / n/a`
- Any other devices firing on the same swivel? `____________________`

## Decision

- [ ] Contract confirmed → safe to build the Shizuku `UserService` watcher against it.
- Debounce needed? `yes / no`, window: `____ ms`
