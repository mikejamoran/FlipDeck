# Permissions

## macOS (MacDeckServer)

Two TCC permissions, both surfaced as a checklist in the menu-bar popover
with "Open Settings" buttons:

| Permission | Why | How it's requested |
|---|---|---|
| **Screen Recording** | ScreenCaptureKit display + system-audio capture | System prompt on first launch (`CGRequestScreenCaptureAccess`). **The app must be relaunched after granting** — capture silently produces nothing until then. |
| **Accessibility** | Posting CGEvents (mouse/keyboard injection) | System prompt on first launch (`AXIsProcessTrustedWithOptions`). |

Notes:

- No microphone permission is needed — ScreenCaptureKit system audio is
  covered by Screen Recording.
- TCC ties grants to the app's code signature. During development,
  rebuilds can silently invalidate the Screen Recording grant; fix by
  removing and re-adding the app in System Settings → Privacy & Security →
  Screen Recording. Keeping a stable signing identity (a real Team set on
  the target) minimizes this.
- The app is **not sandboxed** (self-built LAN tool, not for the App
  Store): sandboxing complicates event posting for no benefit here.
  Hardened runtime stays on.
- The macOS firewall may prompt to allow incoming connections on first
  listen — click Allow.

## iOS (MacDeckClient)

| Key / permission | Why |
|---|---|
| `NSLocalNetworkUsageDescription` | iOS shows the Local Network prompt on the first Bonjour browse; denial = no discovery, ever, until re-enabled in Settings → Privacy → Local Network. |
| `NSBonjourServices` = `_macdeck._tcp` | **Mandatory** on iOS 14+. Browsing a service type not listed here fails silently — the #1 "why can't I see my Mac" cause. |

No multicast entitlement is needed: Bonjour browsing of declared service
types is exempt.

The trust token lives in the iOS Keychain (`kSecClassGenericPassword`,
service `macdeck.token`, account = the server's UUID), accessible after
first unlock.
