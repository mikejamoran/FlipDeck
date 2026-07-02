# MacDeck wire protocol (version 1)

One TCP connection per session, multiplexing control, video, audio, and
input as typed, length-prefixed frames. TCP_NODELAY is enabled on both
ends. The Mac advertises `_macdeck._tcp` over Bonjour with a TXT record:
`id=<server UUID>`, `v=<protocol version>`.

## Framing

All integers are big-endian.

```
+----------------+-----------+------------------+
| length: UInt32 | type: U8  | payload bytes    |
+----------------+-----------+------------------+
```

`length` = 1 + payload byte count. Frames larger than 16 MiB indicate
desync; the receiver closes the connection.

Field encodings within payloads:

- **string** — UInt16 byte count + UTF-8 bytes
- **data** — UInt32 byte count + raw bytes
- **uuid** — 16 raw bytes
- **f32** — IEEE-754 bit pattern as UInt32
- **optional token** — U8 presence flag (0/1), then a `data` if 1

## Messages

| Type | Name | Direction | Payload |
|---|---|---|---|
| 0x01 | hello | C→S | protoVersion u16, deviceID uuid, deviceName string, token optional |
| 0x02 | authResult | S→C | status u8 (0 ok, 1 pinRequired, 2 denied, 3 busy), serverName string, screenW u16, screenH u16 |
| 0x03 | pinSubmit | C→S | pin string |
| 0x04 | pinResult | S→C | status u8 (0 ok, 1 wrongPin, 2 lockedOut), token optional |
| 0x10 | videoConfig | S→C | width u16, height u16, sps data, pps data |
| 0x11 | videoFrame | S→C | flags u8 (bit0 keyframe), ptsMicros u64, avccData data |
| 0x12 | requestKeyframe | C→S | (empty) |
| 0x13 | qualityChange | C→S | maxBitrate u32, maxLongEdge u16, maxFPS u8 |
| 0x20 | audioConfig | S→C | sampleRate u32, channels u8 |
| 0x21 | audioFrame | S→C | ptsMicros u64, samples data (interleaved s16be) |
| 0x22 | streamPause | C→S | flags u8 (bit0 audio paused, bit1 video paused) |
| 0x30 | mouseMove | C→S | dx f32, dy f32 (trackpad deltas, pre-scaled) |
| 0x31 | mouseButton | C→S | button u8 (0 left, 1 right), action u8 (0 up, 1 down), clickCount u8 |
| 0x32 | scroll | C→S | dx f32, dy f32 (pixels, natural direction) |
| 0x33 | keyEvent | C→S | keyCode u16 (macOS virtual key), down u8, modifiers u32 (bit0 ⌘, 1 ⇧, 2 ⌥, 3 ⌃, 4 fn) |
| 0x34 | textInput | C→S | text string (injected as unicode, no keycodes) |
| 0x50 | ping | both | seq u32 |
| 0x51 | pong | both | seq u32 |
| 0x5F | disconnect | both | reason u8 (0 normal, 1 protocolMismatch, 2 authFailure, 3 serverShutdown, 4 replaced, 5 error), message string |

## Handshake

```
Client                                   Server
  | TCP connect (Bonjour endpoint)         |
  |---- hello(v1, devID, name, token?) --->|
  |                          token valid?  |
  |<--- authResult(ok) --------------------|   trusted path
  |            — or —                      |
  |<--- authResult(pinRequired) -----------|   PIN appears in Mac menu bar
  |---- pinSubmit("482913") -------------->|
  |<--- pinResult(ok, token) --------------|   client stores token in Keychain
  |                                        |   server starts capture pipeline
  |<--- audioConfig -----------------------|
  |<--- videoConfig(SPS/PPS) --------------|   (with first keyframe)
  |<--- videoFrame / audioFrame … ---------|   continuous
  |---- mouseMove/scroll/keyEvent/… ------>|   continuous
  |<--------------- ping/pong ------------>|   every 5 s, 15 s timeout
```

Rules:

- Server closes with `disconnect(protocolMismatch)` on a version mismatch.
- Any out-of-phase message (e.g. input before auth) is a protocol
  violation; the server closes with `disconnect(error)`.
- Wrong PIN: up to 5 attempts, then `pinResult(lockedOut)` + close, with a
  60 s per-device lockout.
- `videoConfig` may be re-sent mid-stream (e.g. display resolution
  changed); the client rebuilds its decoder format and waits for the next
  keyframe.
- Video is H.264 in **AVCC** framing (4-byte NALU length prefixes) —
  exactly what VideoToolbox emits and AVSampleBufferDisplayLayer consumes;
  SPS/PPS travel only in `videoConfig`, never inline.
- Audio is raw interleaved big-endian Int16 PCM, 48 kHz stereo (~1.5 Mbps).
- The client sends `requestKeyframe` after decoder failures or when its
  display layer (re)attaches; the server responds by forcing an IDR frame.
- Backpressure: the server tracks unsent bytes; above ~2 MB it skips
  frames *before* encoding (never dropping already-encoded P-frames) and
  forces a keyframe once drained.

## Trust model

Pairing issues a random 32-byte token: the raw token goes to the client
(iOS Keychain, keyed by server UUID); the server stores only its SHA-256
in `~/Library/Application Support/MacDeck/trusted.json`. Traffic is
unencrypted in v1 — the threat model is "my home Wi-Fi". The natural
hardening step is TLS-PSK derived during pairing (future work).
