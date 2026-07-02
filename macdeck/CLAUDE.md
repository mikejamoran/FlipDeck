# MacDeck — instructions for Claude Code

MacDeck is a native LAN remote desktop: a macOS menu-bar app
(**MacDeckServer**) streams the screen (H.264) + system audio to an iOS app
(**MacDeckClient**) that also sends back trackpad/keyboard input. Shared
wire-protocol code lives in the local SPM package **Packages/MacDeckKit**.

This codebase was written in a Linux container that could not compile
Swift, so **your first job on a Mac is to make it build**:

## Build loop

```sh
./scripts/bootstrap.sh   # installs XcodeGen if needed, generates MacDeck.xcodeproj
./scripts/build.sh       # MacDeckKit tests + both app targets, signing disabled
```

Run `./scripts/build.sh` and fix compile errors until all three steps pass.
Expect the errors to be small API-signature mismatches, not design
problems. Rules while fixing:

- Fix errors minimally and idiomatically; do NOT restructure or change the
  architecture, threading model, or wire protocol without asking.
- Stay in Swift 5 language mode (no strict-concurrency annotations).
- After edits to `project.yml`, re-run `xcodegen generate`.
- The wire protocol (MacDeckKit + docs/PROTOCOL.md) is shared by both apps;
  if you must change a message, change encode/decode/tests together.

### Known likely fix spots (in blind-compile risk order)

1. `MacDeckServer/Sources/Capture/VideoEncoder.swift` — the
   `VTCompressionSessionCreate` C output callback signature and property
   keys.
2. `MacDeckClient/Sources/Video/VideoStreamRenderer.swift` —
   `CMVideoFormatDescriptionCreateFromH264ParameterSets` /
   `CMBlockBufferCreateWithMemoryBlock` / `CMSampleBufferCreateReady`
   parameter labels.
3. `MacDeckClient/Sources/Discovery/ServerBrowser.swift` — `NWTXTRecord`
   entry access in `txtValue(result:key:)` (subscript may return
   `Entry?` vs `String?` depending on SDK).
4. `MacDeckServer/Sources/Capture/ScreenCaptureManager.swift` —
   `SCStreamFrameInfo`/`SCFrameStatus` attachment casting and
   `SCStreamConfiguration` property availability.
5. `project.yml` — XcodeGen schema details (entitlements `properties`,
   `info` merging).

## Running it (after it builds)

Signing: open `MacDeck.xcodeproj`, set the Team on both targets (Signing &
Capabilities), or set `DEVELOPMENT_TEAM` in project.yml and regenerate.
Then:

- Run **MacDeckServer** (My Mac). Grant Screen Recording → **relaunch the
  app** (required by TCC), grant Accessibility. Menu-bar popover shows a
  permission checklist.
- Run **MacDeckClient** on a real iPhone (simulator can't do Bonjour to
  the LAN reliably and has no cameras/haptics; use hardware). Accept the
  Local Network prompt.
- Both devices on the same Wi-Fi; tap the Mac in the list; enter the PIN
  from the Mac's menu bar.

Troubleshooting is in `docs/BUILD.md`; permissions detail in
`docs/PERMISSIONS.md`; protocol spec in `docs/PROTOCOL.md`; component/
threading overview in `docs/ARCHITECTURE.md`.

## Layout

- `Packages/MacDeckKit` — protocol constants, binary codec, framing,
  `PeerConnection` (NWConnection wrapper). Platform-neutral; has tests.
- `MacDeckServer/Sources` — menu-bar app: `ServerController` wires
  `ListenerService` (Bonjour) → `ServerSession` (auth/streaming state
  machine) → capture (`ScreenCaptureManager`), encode (`VideoEncoder`),
  audio (`AudioConverterPCM`), input (`InputInjector`), pairing
  (`PinManager`/`TrustStore`).
- `MacDeckClient/Sources` — SwiftUI app: `ClientController` wires
  `ServerBrowser` → `ClientSession` → `VideoStreamRenderer` +
  `AudioStreamPlayer`, with `TrackpadOverlay`/`KeyInputBridge` for input.
