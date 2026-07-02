# Architecture

```
┌─ Mac: MacDeckServer (menu-bar app) ─────────────────┐
│                                                     │
│  ScreenCaptureKit (SCStream)                        │
│   ├─ .screen → NV12 CVPixelBuffer @ ≤60fps ─┐       │
│   └─ .audio  → Float32 PCM ──────────────┐  │       │
│                                          │  │       │
│  AudioConverterPCM (→ s16be interleaved) ┘  │       │
│  VideoEncoder (VTCompressionSession, H.264, │       │
│    High profile, no B-frames, AVCC out) ────┘       │
│                    │                                │
│  ServerSession ────┤ auth state machine,            │
│   │                │ backpressure, keepalive        │
│  PeerConnection (framed TCP, TCP_NODELAY)           │
│   │        ▲                                        │
│   │        └─ input msgs → InputInjector (CGEvent)  │
│  ListenerService (NWListener + Bonjour advertise)   │
│  PinManager / TrustStore (pairing + trusted.json)   │
│  ServerController → AppState → MenuBarView (SwiftUI)│
└─────────────────────────────────────────────────────┘
                        │ one TCP connection, LAN
┌─ iPhone: MacDeckClient (SwiftUI) ───────────────────┐
│  ServerBrowser (NWBrowser, Bonjour + TXT)           │
│  ClientSession (handshake, dispatch, ping)          │
│   ├─ videoConfig/videoFrame → VideoStreamRenderer   │
│   │    SPS/PPS → CMVideoFormatDescription           │
│   │    AVCC data → CMSampleBuffer                   │
│   │    → AVSampleBufferDisplayLayer (decode+show)   │
│   ├─ audioConfig/audioFrame → AudioStreamPlayer     │
│   │    s16be → Float32 AVAudioPCMBuffer             │
│   │    → AVAudioPlayerNode (60ms prime/250ms drop)  │
│   └─ status → ClientController → SwiftUI phases     │
│  TrackpadOverlay (UIKit gestures → mouse messages)  │
│  KeyInputBridge (UIKeyInput → textInput/keyEvent)   │
│  KeychainToken (trust token per server UUID)        │
└─────────────────────────────────────────────────────┘
```

## Key design decisions

- **AVCC end-to-end.** VideoToolbox emits AVCC (length-prefixed NALUs) and
  AVSampleBufferDisplayLayer consumes AVCC. The encoder's block-buffer
  bytes ship verbatim; SPS/PPS travel in `videoConfig`. There is no
  Annex-B start-code handling anywhere in the codebase — a whole class of
  bitstream bugs designed away.
- **No B-frames** (`AllowFrameReordering=false`): decode order == display
  order, so the client displays every frame immediately
  (`kCMSampleAttachmentKey_DisplayImmediately`) with no reorder buffer.
  That, not profile choice, is the latency lever.
- **Relative input deltas.** The server owns the virtual cursor position;
  the phone sends trackpad deltas. No coordinate mapping between the
  phone's view size and the Mac's display, no drift on resolution change.
- **Raw PCM audio.** ~1.5 Mbps is nothing on a LAN; skipping AAC removes
  encoder priming latency and an entire API surface.
- **Single multiplexed TCP connection.** At LAN RTTs, head-of-line
  blocking from a keyframe is single-digit milliseconds; one connection
  means one handshake and one state machine. Backpressure is solved at
  the source: over ~2 MB unsent, the server skips frames *before* encode
  (harmless — no P-frame chain break) and forces a keyframe when drained.
- **Typed text vs key events.** Typed text is injected with
  `CGEventKeyboardSetUnicodeString` (emoji/accents work, no keymap).
  Special keys and sticky-modifier chords (⌘C…) go as real virtual key
  codes with modifier flags.

## Threading model

Everything is serial `DispatchQueue`s + one `NSLock` per stateful class —
deliberately no actors or strict concurrency (Swift 5 mode) to keep
blind-compiled delegate/callback code simple.

Server queues: `capture.video` / `capture.audio` (SCStream callbacks),
VideoToolbox's own callback thread → `PeerConnection` send (thread-safe,
counted for backpressure), `macdeck.peer.*` (receive + dispatch),
`macdeck.input` (CGEvent posting), main (UI via `DispatchQueue.main`).

Client queues: `macdeck.browser`, `macdeck.peer.client` (receive →
delegate), `macdeck.video.render` (sample-buffer construction),
`macdeck.audio.play` (scheduling), main (SwiftUI state).

## v1 limits / future work

One display (the main one), one client at a time, no clipboard sync, no
file transfer, unencrypted transport (LAN threat model; TLS-PSK derived
from pairing is the natural upgrade), free-running A/V (no PTS sync),
`qualityChange` only adjusts bitrate.
