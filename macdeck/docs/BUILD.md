# Building and running MacDeck

Assumptions: Xcode 15 or newer on macOS 14+, an iPhone on iOS 16+, an
Apple ID (a free personal team works), both devices on the same Wi-Fi.

## 1. Generate and compile

```sh
./scripts/bootstrap.sh   # installs XcodeGen via Homebrew, generates MacDeck.xcodeproj
./scripts/build.sh       # MacDeckKit tests + both apps, signing disabled
```

If `build.sh` reports compile errors: this scaffold was authored without a
Swift toolchain available, so small API mismatches are expected. Run
`claude` in this directory and ask it to make `./scripts/build.sh` pass —
`CLAUDE.md` lists the likely fix spots.

## 2. Signing

Open `MacDeck.xcodeproj` in Xcode and set your Team on **both** targets
(target → Signing & Capabilities → Team). A free personal team is fine.

To make it survive regeneration, instead add to `project.yml` under
`settings.base`:

```yaml
    DEVELOPMENT_TEAM: <your team id>
```

and re-run `xcodegen generate`.

The bundle IDs (`com.macdeck.server` / `com.macdeck.client`) may collide
with someone else's free-team provisioning; if Xcode complains, change
`PRODUCT_BUNDLE_IDENTIFIER` in project.yml to something personal and
regenerate.

## 3. Run the server (Mac)

Select the **MacDeckServer** scheme, destination **My Mac**, Run.

A menu-bar icon appears (no Dock icon). Its popover shows a permission
checklist:

1. **Screen Recording** — a system prompt appears on first launch (or use
   the popover's "Open Settings" button). After granting, **quit and
   relaunch the app** — macOS requires it.
2. **Accessibility** — same drill, no relaunch needed.

When both are green the popover shows "Advertising as <your Mac's name>".

If the macOS firewall prompts "Allow incoming connections?" — click Allow.

## 4. Run the client (iPhone)

Plug the iPhone in the first time. Select the **MacDeckClient** scheme and
your phone, Run.

- Free Apple ID: on the phone, Settings → General → VPN & Device
  Management → trust your developer certificate. (Free-team installs
  expire after 7 days; re-run from Xcode to refresh.)
- Accept the **Local Network** permission prompt in the app — discovery is
  dead without it.

Tap your Mac in the list, type the 6-digit code from the Mac's menu bar,
and you're in. Landscape gives the most useful view of a widescreen Mac.

## Controls

| Gesture | Action |
|---|---|
| One-finger drag | Move cursor |
| Tap | Click (rapid taps = double/triple click) |
| Two-finger tap | Right click |
| Long-press, then drag | Drag (haptic confirms) |
| Two-finger drag | Scroll |
| Triple-tap | Show/hide toolbar |
| Toolbar keyboard button | System keyboard + ⌘⇧⌥⌃/esc/tab/arrows bar |

Sticky modifiers are one-shot: tap ⌘, then type `c` → ⌘C is sent.

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| Mac never appears in the list | Local Network permission denied (Settings → Privacy → Local Network → MacDeck); Wi-Fi network has client isolation (common on guest/hotel networks — use your home network); macOS firewall blocked the listener; `NSBonjourServices` missing (rebuild after project.yml changes) |
| Connects, then black screen | Screen Recording not granted, or granted without relaunching the server app |
| Video but input does nothing | Accessibility permission not granted to MacDeckServer |
| "Another device is already connected" | One client at a time in v1 — disconnect the other phone (or use the menu-bar Disconnect button) |
| Pairing PIN never appears | Look at the Mac's menu-bar popover (click the MacDeck icon); the PIN renders there, not as a notification |
| Choppy video on 2.4 GHz Wi-Fi | Expected — the default is ~15 Mbps; get both devices on 5 GHz, or lower the bitrate via a `qualityChange` (future toolbar setting) |
| App rebuilds keep re-prompting Screen Recording | TCC ties the grant to the binary's signature; remove and re-add MacDeck in System Settings → Privacy & Security → Screen Recording, and keep a stable signing identity |
