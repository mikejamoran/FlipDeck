# MacDeck

Control your Mac from your iPhone over your home network — like Microsoft
Remote Desktop, but Mac→iPhone and fully native.

- **Full-motion video**: the Mac's screen streamed at up to 60 fps
  (ScreenCaptureKit → hardware H.264 → AVSampleBufferDisplayLayer).
- **System audio** streamed alongside (raw PCM — LAN bandwidth is free,
  latency is not).
- **Trackpad-style control**: the phone screen is a trackpad — drag to
  move the cursor, tap to click, two-finger tap for right-click,
  long-press to drag, two-finger pan to scroll. The system keyboard types
  into the Mac, with ⌘/⇧/⌥/⌃ sticky-modifier chips for shortcuts.
- **LAN-only, no cloud**: discovery via Bonjour, a single TCP connection,
  nothing leaves your network.
- **PIN pairing**: first connect shows a 6-digit code in the Mac's menu
  bar; after that the phone is trusted (token in the iOS Keychain).

Two apps + one shared package, all Swift:

| Piece | What it is |
|---|---|
| `MacDeckServer` | macOS 13+ menu-bar app: capture, encode, input injection |
| `MacDeckClient` | iOS 16+ SwiftUI app: decode/display, trackpad, keyboard |
| `Packages/MacDeckKit` | Shared wire protocol (framed binary over TCP) |

## Quickstart

On your Mac (needs Xcode 15+ and [Homebrew](https://brew.sh)):

```sh
git clone -b claude/mac-remote-access-iphone-r8x9sd <this-repo-url>
cd <repo>/macdeck
./scripts/bootstrap.sh      # installs XcodeGen, generates MacDeck.xcodeproj
./scripts/build.sh          # tests + compile-check both apps (no signing needed)
```

> **Note:** this scaffold was authored in an environment without a Swift
> toolchain, so the first `./scripts/build.sh` may surface small compile
> errors. The fastest path is to run `claude` in this directory and ask it
> to make the build pass — `CLAUDE.md` gives it the exact loop and the
> likely fix spots.

Then follow **[docs/BUILD.md](docs/BUILD.md)** to sign, run the server on
your Mac, install the client on your iPhone, and pair.

## Docs

- [docs/BUILD.md](docs/BUILD.md) — build, run, troubleshoot
- [docs/PERMISSIONS.md](docs/PERMISSIONS.md) — the two macOS permissions and iOS local-network permission
- [docs/PROTOCOL.md](docs/PROTOCOL.md) — wire protocol spec
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — components, data flow, threading

## v1 scope

One display, one client at a time. Future work: multi-display selection,
clipboard sync, file transfer, TLS-PSK transport encryption, AAC/Opus
audio, PTS-based A/V sync, absolute-touch input mode, Wake-on-LAN.
