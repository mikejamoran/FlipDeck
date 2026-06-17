# FlipDeck — concept

> Status: spike + scaffold in progress. Living design doc.
> Consolidates the voice brainstorm captured on the AWS session branch
> `claude/anbernic-android-launcher-lxlgua` with the decisions made since.

## What it is

A custom **Android launcher for the Anbernic RG Rotate**, focused on **retro game
emulation** (think EmulationStation / Daijishō / Cocoon), with **integrated music
playback**. Its defining trait is that it reacts to the hinge: the two physical
states of the device drive two different software faces.

## Why this device

Two hardware facts drive every idea:

1. **Square (1:1) 720×720 screen.** No portrait/landscape bias — grids, coverflow
   and clock-face layouts feel native, and content rotates with zero letterboxing.
2. **The screen physically swivels 90° to reveal the controls.** The device has two
   distinct physical states, and — crucially — the launcher *can know which one it's
   in*. This is the one thing no generic Android launcher can copy, because it's
   tied to this exact hardware.

## How the hinge surfaces to the OS (confirmed mechanism)

- Swivel position → **Hall (magnetic) sensor** → kernel **gpio-keys** → input
  events on **`/dev/input/event2`**: `KEY_F12` DOWN=closed / UP=open, `KEY_F9`
  DOWN=wake-from-sleep open. This is the discrete, debounced "is it flipped?"
  signal we key off of. Readable by the `shell` uid → reachable via **Shizuku, no
  root** (the [flipx](https://github.com/jlgrimes/flipx) project does exactly this).
- Device orientation in space → six-axis gyro/accel (standard auto-rotate). *Wrong*
  signal for the flip; ignored.
- ⚠️ Node index / key codes are reported, not yet confirmed on our unit — the spike
  under [`../spike`](../spike) exists to confirm them before app code depends on them.

## The spine: hinge as mode switch

The physical swivel is a genuine context switch between two faces:

- **Closed → Music / ambient face.** Device looks like an MP3 player: now-playing,
  transport, glanceable clock / battery. Music keeps playing across the flip (it's a
  background media session), so the flip is a *view* change, not a playback change.
- **Open → Emulation launcher face.** Controls are exposed → EmulationStation-style
  systems carousel + per-system game grid with box art. This is the heart of the app.

The crossfade between faces fires in real time off the Hall event.

## Ideas parked from the AWS brainstorm (not yet scheduled)

- **Rotate *is* the unlock.** Make the physical swivel-open the unlock gesture;
  closed = ambient/locked, opening = "powering on the console" (BIOS/cartridge-boot
  animation). Needs research into whether a third-party app can own the keyguard.
- **Keypad-era input when open:** T9 fuzzy app/game search; speed-dial favorites on
  the face buttons; a hacker-aesthetic command launcher.
- **Ambient "cartridge" face when closed:** pixel-art clock, now-playing, retro
  battery bar — Game Boy boot aesthetic.

## Open questions

- Can a third-party launcher own the **lock screen** here, or only layer on the
  system keyguard? (Decides the whole lock-screen direction.)
- ROM/library source: scan storage directly, or integrate with an existing
  frontend's database (Daijishō)? Do we *launch into* RetroArch/standalone cores,
  or embed?
- Coexistence with `flipx` — FlipDeck *is* the launcher and watches the hinge
  itself, so it replaces flipx rather than running alongside (both want the HOME
  role + event2).

## Build order

1. **Spike (done, needs hardware run):** confirm node + key codes via `getevent`.
2. **Scaffold (this commit):** HOME-role launcher, two-face crossfade, manual hinge
   source, emulation frontend with sample data, music face placeholder.
3. Wire **ShizukuHingeSource** to the confirmed contract (real flip detection).
4. **Media3** playback on the closed face.
5. Real **ROM/library** scanning + launch intents into emulators.
6. Lock-screen exploration (parked ideas above).
