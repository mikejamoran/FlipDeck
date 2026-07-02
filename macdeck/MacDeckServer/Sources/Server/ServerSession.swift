import Foundation
import Network
import CoreGraphics
import CoreMedia
import CoreVideo
import MacDeckKit

protocol ServerSessionDelegate: AnyObject {
    /// A new device needs pairing; show this PIN in the menu bar.
    func session(_ session: ServerSession, needsPinDisplay pin: String, deviceName: String)
    func session(_ session: ServerSession, clientAuthenticated deviceName: String)
    func sessionEnded(_ session: ServerSession)
}

/// Per-client state machine: hello → (PIN pairing) → streaming.
/// Owns the capture/encode pipeline while a client is connected.
final class ServerSession: NSObject {
    private enum Phase {
        case awaitingHello
        case awaitingPin
        case streaming
        case closed
    }

    weak var delegate: ServerSessionDelegate?

    private let peer: PeerConnection
    private let trustStore: TrustStore
    private let pinManager: PinManager
    private let inputInjector: InputInjector
    private let serverName: String

    private let captureManager = ScreenCaptureManager()
    private var encoder: VideoEncoder?

    private let lock = NSLock()
    private var phase: Phase = .awaitingHello
    private var pauseFlags: StreamPauseFlags = []
    private var deviceID: UUID?
    private var deviceName = "iPhone"
    private var skippedFramesUnderBackpressure = 0
    private var lastActivity = Date()
    private var keepaliveTimer: DispatchSourceTimer?

    /// Above this many unsent bytes, skip frames before encoding.
    static let backpressureLimit = 2 * 1024 * 1024

    init(connection: NWConnection, trustStore: TrustStore, pinManager: PinManager,
         inputInjector: InputInjector, serverName: String) {
        self.peer = PeerConnection(connection: connection, label: "server")
        self.trustStore = trustStore
        self.pinManager = pinManager
        self.inputInjector = inputInjector
        self.serverName = serverName
        super.init()
        captureManager.delegate = self
    }

    func start() {
        peer.onMessage = { [weak self] message in
            self?.handle(message)
        }
        peer.onStateChange = { [weak self] state in
            switch state {
            case .failed, .cancelled:
                self?.close(sendDisconnect: false)
            default:
                break
            }
        }
        peer.onError = { [weak self] _ in
            self?.close(sendDisconnect: false)
        }
        peer.start()
        startKeepaliveTimer()
    }

    /// Refuse a second client while one is active.
    static func refuse(connection: NWConnection, serverName: String) {
        let peer = PeerConnection(connection: connection, label: "refuse")
        peer.onStateChange = { state in
            if case .ready = state {
                peer.send(.authResult(status: .busy, serverName: serverName, screenWidth: 0, screenHeight: 0))
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
                    peer.cancel()
                }
            }
        }
        peer.start()
    }

    func close(sendDisconnect: Bool, reason: DisconnectReason = .normal) {
        lock.lock()
        let wasClosed = phase == .closed
        phase = .closed
        lock.unlock()
        guard !wasClosed else { return }

        keepaliveTimer?.cancel()
        keepaliveTimer = nil
        if sendDisconnect {
            peer.send(.disconnect(reason: reason, message: ""))
        }
        captureManager.stop()
        lock.lock()
        let doomedEncoder = encoder
        encoder = nil
        lock.unlock()
        doomedEncoder?.invalidate()
        pinManager.clear()
        // Give the disconnect frame a moment to flush before cancelling.
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { [peer] in
            peer.cancel()
        }
        delegate?.sessionEnded(self)
    }

    // MARK: - Message handling

    private func handle(_ message: Message) {
        lock.lock()
        lastActivity = Date()
        let currentPhase = phase
        lock.unlock()

        switch (currentPhase, message) {
        case let (.awaitingHello, .hello(version, deviceID, deviceName, token)):
            handleHello(version: version, deviceID: deviceID, deviceName: deviceName, token: token)
        case let (.awaitingPin, .pinSubmit(pin)):
            handlePinSubmit(pin)
        case (.streaming, .mouseMove), (.streaming, .mouseButton),
             (.streaming, .scroll), (.streaming, .keyEvent), (.streaming, .textInput):
            inputInjector.handle(message)
        case (.streaming, .requestKeyframe):
            lock.lock()
            let currentEncoder = encoder
            lock.unlock()
            currentEncoder?.requestKeyframe()
        case let (.streaming, .qualityChange(maxBitrate, _, _)):
            rebuildEncoder(bitrate: Int(maxBitrate))
        case let (.streaming, .streamPause(flags)):
            lock.lock()
            pauseFlags = flags
            lock.unlock()
        case let (_, .ping(seq)):
            peer.send(.pong(seq: seq))
        case (_, .pong):
            break
        case (_, .disconnect):
            close(sendDisconnect: false)
        default:
            // Anything else out of phase is a protocol violation.
            close(sendDisconnect: true, reason: .error)
        }
    }

    private func handleHello(version: UInt16, deviceID: UUID, deviceName: String, token: Data?) {
        guard version == ProtocolConstants.version else {
            close(sendDisconnect: true, reason: .protocolMismatch)
            return
        }
        lock.lock()
        self.deviceID = deviceID
        self.deviceName = deviceName
        lock.unlock()

        if let token = token, trustStore.isTrusted(deviceID: deviceID, token: token) {
            peer.send(.authResult(status: .ok, serverName: serverName,
                                  screenWidth: mainScreenWidth(), screenHeight: mainScreenHeight()))
            beginStreaming()
        } else {
            if pinManager.isLockedOut(deviceID: deviceID) {
                peer.send(.pinResult(status: .lockedOut, token: nil))
                close(sendDisconnect: true, reason: .authFailure)
                return
            }
            lock.lock()
            phase = .awaitingPin
            lock.unlock()
            let pin = pinManager.generatePin()
            peer.send(.authResult(status: .pinRequired, serverName: serverName,
                                  screenWidth: mainScreenWidth(), screenHeight: mainScreenHeight()))
            delegate?.session(self, needsPinDisplay: pin, deviceName: deviceName)
        }
    }

    private func handlePinSubmit(_ pin: String) {
        guard let deviceID = deviceID else {
            close(sendDisconnect: true, reason: .error)
            return
        }
        switch pinManager.validate(pin: pin, deviceID: deviceID) {
        case .ok:
            let token = PinManager.makeToken()
            trustStore.add(deviceID: deviceID, name: deviceName, tokenHash: token.hash)
            peer.send(.pinResult(status: .ok, token: token.raw))
            beginStreaming()
        case .wrongPin:
            peer.send(.pinResult(status: .wrongPin, token: nil))
        case .lockedOut:
            peer.send(.pinResult(status: .lockedOut, token: nil))
            close(sendDisconnect: true, reason: .authFailure)
        }
    }

    // MARK: - Streaming

    private func beginStreaming() {
        lock.lock()
        phase = .streaming
        lock.unlock()
        delegate?.session(self, clientAuthenticated: deviceName)

        captureManager.start { [weak self] error in
            guard let self = self else { return }
            // The shareable-content fetch takes up to a couple of seconds;
            // the client may have vanished meanwhile. Never leave an
            // orphaned capture running.
            self.lock.lock()
            let closed = self.phase == .closed
            self.lock.unlock()
            if closed {
                self.captureManager.stop()
                return
            }
            if let error = error {
                NSLog("MacDeck: capture failed to start: \(error)")
                self.close(sendDisconnect: true, reason: .error)
                return
            }
            let encoder = VideoEncoder(width: self.captureManager.captureWidth,
                                       height: self.captureManager.captureHeight)
            encoder.delegate = self
            if encoder.prepare() {
                self.lock.lock()
                self.encoder = encoder
                self.lock.unlock()
                self.peer.send(.audioConfig(sampleRate: UInt32(ScreenCaptureManager.audioSampleRate),
                                            channels: UInt8(ScreenCaptureManager.audioChannels)))
            } else {
                self.close(sendDisconnect: true, reason: .error)
            }
        }
    }

    private func rebuildEncoder(bitrate: Int) {
        lock.lock()
        let old = encoder
        encoder = nil
        lock.unlock()
        guard let old = old else { return }
        old.invalidate()
        let clamped = min(max(bitrate, 1_000_000), 40_000_000)
        let fresh = VideoEncoder(width: captureManager.captureWidth,
                                 height: captureManager.captureHeight,
                                 bitrate: clamped)
        fresh.delegate = self
        if fresh.prepare() {
            lock.lock()
            encoder = fresh
            lock.unlock()
        } else {
            // Old encoder is already invalidated; a silent failure here
            // would freeze the stream while keepalive stays happy.
            NSLog("MacDeck: encoder rebuild failed")
            close(sendDisconnect: true, reason: .error)
        }
    }

    private func mainScreenWidth() -> UInt16 {
        UInt16(min(CGDisplayPixelsWide(CGMainDisplayID()), Int(UInt16.max)))
    }

    private func mainScreenHeight() -> UInt16 {
        UInt16(min(CGDisplayPixelsHigh(CGMainDisplayID()), Int(UInt16.max)))
    }

    // MARK: - Keepalive

    private func startKeepaliveTimer() {
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global())
        timer.schedule(deadline: .now() + ProtocolConstants.pingInterval,
                       repeating: ProtocolConstants.pingInterval)
        timer.setEventHandler { [weak self] in
            guard let self = self else { return }
            self.lock.lock()
            let idle = Date().timeIntervalSince(self.lastActivity)
            self.lock.unlock()
            if idle > ProtocolConstants.pingTimeout {
                self.close(sendDisconnect: false)
            }
        }
        timer.resume()
        keepaliveTimer = timer
    }
}

// MARK: - Capture → encode, with backpressure

extension ServerSession: ScreenCaptureManagerDelegate {
    func captureManager(_ manager: ScreenCaptureManager, didCaptureVideo pixelBuffer: CVPixelBuffer, presentationTime: CMTime) {
        lock.lock()
        let paused = pauseFlags.contains(.video) || phase != .streaming
        let currentEncoder = encoder
        lock.unlock()
        guard !paused, let currentEncoder = currentEncoder else { return }

        // Skip frames *before* encoding when the socket is backed up; that
        // never breaks the P-frame chain. Force a keyframe once drained if
        // we skipped enough to leave the decoder far behind.
        // (skippedFramesUnderBackpressure is confined to this callback's
        // serial capture queue — no lock needed.)
        if peer.bytesInFlight > ServerSession.backpressureLimit {
            skippedFramesUnderBackpressure += 1
            return
        }
        if skippedFramesUnderBackpressure > 30 {
            currentEncoder.requestKeyframe()
        }
        skippedFramesUnderBackpressure = 0
        currentEncoder.encode(pixelBuffer: pixelBuffer, presentationTime: presentationTime)
    }

    func captureManager(_ manager: ScreenCaptureManager, didCaptureAudio sampleBuffer: CMSampleBuffer) {
        lock.lock()
        let paused = pauseFlags.contains(.audio) || phase != .streaming
        lock.unlock()
        guard !paused else { return }
        // Audio is tiny next to video, but under heavy backpressure stop too.
        guard peer.bytesInFlight < ServerSession.backpressureLimit else { return }
        guard let pcm = AudioConverterPCM.convert(sampleBuffer: sampleBuffer) else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let ptsMicros = pts.isNumeric ? UInt64(max(pts.seconds, 0) * 1_000_000) : 0
        peer.send(.audioFrame(ptsMicros: ptsMicros, samples: pcm))
    }

    func captureManager(_ manager: ScreenCaptureManager, didStopWithError error: Error) {
        NSLog("MacDeck: capture stopped: \(error)")
        close(sendDisconnect: true, reason: .error)
    }
}

// MARK: - Encoder → wire

extension ServerSession: VideoEncoderDelegate {
    func videoEncoder(_ encoder: VideoEncoder, didProduceParameterSets sps: Data, pps: Data, width: Int, height: Int) {
        peer.send(.videoConfig(width: UInt16(min(width, Int(UInt16.max))),
                               height: UInt16(min(height, Int(UInt16.max))),
                               sps: sps, pps: pps))
    }

    func videoEncoder(_ encoder: VideoEncoder, didEncodeFrame data: Data, ptsMicros: UInt64, isKeyframe: Bool) {
        peer.send(.videoFrame(isKeyframe: isKeyframe, ptsMicros: ptsMicros, data: data))
    }
}
