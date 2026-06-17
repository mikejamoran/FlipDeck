# FlipDeck

A flip-reactive custom launcher + music player for the **Anbernic RG Rotate**.

The RG Rotate is a square-screen (720×720) Android 12 handheld whose panel sits on
a 90° swivel hinge. Closed, it reads like a little MP3 player; swivel it open and a
full set of game controls is revealed. FlipDeck's goal is to lean into that:

- **Closed → Music face.** Full-screen now-playing / library / transport.
- **Open → Launcher face.** Your grid of games, apps and emulators.

Music keeps playing across the flip — it's a background media session — so the flip
is purely a *view* change, switched **in real time** off the hinge sensor.

---

## How the hinge surfaces to the OS (the thing everything depends on)

Two independent signals reach Android:

1. **Swivel position → Hall (magnetic) sensor → kernel `gpio-keys` → `/dev/input`.**
   This is a clean, debounced, discrete *"is it flipped?"* signal, independent of how
   you hold the device. This is what FlipDeck keys off of.
   Reported (per the [`flipx`](https://github.com/jlgrimes/flipx) project, which does
   exactly this on this device) as key events on `/dev/input/event2`:
   - `KEY_F12` **DOWN = closed**, **UP = open**
   - `KEY_F9` **DOWN = woke from sleep with hinge open**
2. **Device orientation in space → six-axis gyro/accelerometer.** Drives standard
   Android auto-rotate. This tells you *how the device is tilted*, **not** the swivel
   state — wrong signal for our purposes. We ignore it.

The `shell` user can read `/dev/input`, so no root is needed: at runtime the real app
will run the watcher as `shell` via [Shizuku](https://shizuku.rikka.app/) (the same
mechanism `flipx` uses). For this spike we validate the contract with plain `getevent`.

> ⚠️ Anbernic sometimes shuffles event indices between OTA firmware builds, and the
> keycode mapping is reported, not yet confirmed on *our* unit. **That is the entire
> point of this spike.** Don't write app code against `event2`/`KEY_F12` until the
> scripts below print them on your actual device.

---

## The spike: confirm the hinge contract (no build, no APK)

You need a shell running as the `shell` uid (it can read `/dev/input`). Two ways:

- **From a PC** with the device connected: USB + USB debugging, or Wireless debugging.
  Uses `adb`. (Install Android platform-tools.)
- **On-device, no PC:** install [Shizuku](https://shizuku.rikka.app/), start it, then
  use its `rish` shell. Run the same `getevent` commands inside `rish`.

### Step 1 — discover the node + keycodes

```sh
cd flipdeck/spike
./find-hinge.sh           # uses `adb` by default
```

It lists candidate input devices, then live-watches **all** events with labels +
timestamps. **Slowly swivel the screen open and closed a few times** and read off:

- which `/dev/input/eventN` the hinge fires on, and
- which `KEY_*` codes appear, and their `DOWN`/`UP` values for closed vs open.

Record what you see in [`docs/hinge-findings.md`](docs/hinge-findings.md).

### Step 2 — human-readable OPEN/CLOSED monitor

Once you know the node (default assumes `event2`):

```sh
EVENT=/dev/input/event2 ./watch-hinge.sh
```

Flip the device; it should print `HINGE: OPEN` / `HINGE: CLOSED` and the wake event,
with timestamps so you can eyeball latency.

### On-device variant (Shizuku `rish`, no PC)

```sh
rish -c "getevent -lt"                       # discovery
rish -c "getevent -l /dev/input/event2"      # watch one node
```

---

## What "done" looks like for the spike

- [ ] Confirmed the exact `/dev/input/eventN` the hinge reports on.
- [ ] Confirmed the keycode(s) and their DOWN/UP meaning for open vs closed.
- [ ] Confirmed the wake-from-sleep event.
- [ ] Eyeballed flip→event latency (does it feel instant?).
- [ ] Findings written down in `docs/hinge-findings.md`.

Only then is it worth building the runtime watcher (Shizuku `UserService` running
`getevent`) and the two-face launcher UI.

## The app scaffold (`android/`)

A Kotlin + Jetpack Compose launcher scaffold lives in [`android/`](android/). Open
that folder in **Android Studio** (Giraffe+) — it will fetch Gradle 8.7 and sync.
(The Gradle wrapper jar isn't committed; Android Studio regenerates it, or run
`gradle wrapper` once.)

What's wired:

- **HOME-role launcher** (`MainActivity`, HOME + LAUNCHER intent filter), locked to
  `nosensor` so the square layout doesn't fight auto-rotate.
- **Two faces with a real-time crossfade** (`ui/FlipDeckApp`):
  - **Open → emulation frontend** (`ui/OpenFace`): systems carousel + per-system
    game grid, EmulationStation/Daijishō style, on sample data for now.
  - **Closed → music/ambient face** (`ui/ClosedFace`): now-playing + transport
    placeholder (Media3 wired in a later step).
- **Hinge abstraction** (`hinge/Hinge.kt`): a `HingeSource` interface with a
  `ManualHingeSource` (tap to flip — so it runs on an emulator today) and a
  `ShizukuHingeSource` skeleton whose `getevent` line parsing is implemented and
  the process binding is the remaining TODO, gated on the spike.

See [`docs/concept.md`](docs/concept.md) for the full design.

## Status

- Shell spike: runnable, **not yet validated on hardware** (that's its job).
- App scaffold: structured to compile in Android Studio; **not built/run here.**
  Flip detection uses the manual source until the spike confirms the contract.
