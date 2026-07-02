import Foundation
import UIKit
import MacDeckKit

/// Owns the connection, video renderer, and audio player; publishes UI
/// state; and routes input from the trackpad overlay and keyboard bridge
/// to the wire.
final class ClientController: ObservableObject {
    @Published var phase: SessionPhase = .browsing
    @Published var keyboardActive = false
    @Published var stickyModifiers: KeyModifiers = []
    @Published var audioMuted = false

    var pointerSensitivity: Float = 2.5

    let renderer = VideoStreamRenderer()
    let audioPlayer = AudioStreamPlayer()

    private var session: ClientSession?
    private var lastServer: DiscoveredServer?
    private var reconnectAttempts = 0
    private var userInitiatedDisconnect = false
    /// True once auth succeeded on the current/last session. Drives the
    /// reconnect decision — deliberately independent of the UI `phase`,
    /// which is updated asynchronously on the main thread.
    private var streamingActive = false
    /// Invalidates queued reconnect timers when the user starts a new
    /// connection or disconnects — a stale timer must never resurrect a
    /// session to the previous Mac.
    private var sessionGeneration = 0
    /// Set on .busy / .denied / .lockedOut so the follow-up socket close
    /// doesn't clobber the error screen with .browsing.
    private var terminalFailure = false

    init() {
        renderer.onNeedsKeyframe = { [weak self] in
            self?.session?.send(.requestKeyframe)
        }
    }

    // MARK: - Connection lifecycle

    func connect(to server: DiscoveredServer) {
        userInitiatedDisconnect = false
        terminalFailure = false
        reconnectAttempts = 0
        sessionGeneration += 1
        lastServer = server
        openSession(to: server)
    }

    private func openSession(to server: DiscoveredServer) {
        setPhase(.connecting(serverName: server.name))
        let session = ClientSession(server: server)
        session.delegate = self
        self.session = session
        session.connect()
    }

    func disconnect() {
        userInitiatedDisconnect = true
        sessionGeneration += 1
        session?.disconnect()
        session = nil
        endSessionCleanup()
        setPhase(.browsing)
    }

    /// Single teardown funnel: everything that must reset when a session
    /// ends, however it ends, happens here.
    private func endSessionCleanup() {
        streamingActive = false
        audioPlayer.stop()
        renderer.detach()
        setIdleTimerDisabled(false)
        DispatchQueue.main.async {
            self.stickyModifiers = []
            self.keyboardActive = false
            self.audioMuted = false
        }
    }

    func submitPin(_ pin: String) {
        session?.submitPin(pin)
    }

    func retry() {
        if let server = lastServer {
            connect(to: server)
        } else {
            setPhase(.browsing)
        }
    }

    func backToBrowsing() {
        disconnect()
    }

    // MARK: - Input

    func handleTypedText(_ text: String) {
        // With sticky modifiers active, a single typed character becomes a
        // real key chord (⌘C, ⌘Space, …) instead of literal text.
        if !stickyModifiers.isEmpty, text.count == 1,
           let character = text.lowercased().first,
           let keyCode = KeyCodes.characterMap[character] {
            sendSpecialKey(keyCode)
            return
        }
        session?.send(.textInput(text: text))
    }

    func handleDeleteBackward() {
        sendSpecialKey(KeyCodes.delete)
    }

    /// Sends a full down+up key event with the current sticky modifiers,
    /// then clears them (one-shot, like classic sticky keys).
    func sendSpecialKey(_ keyCode: UInt16) {
        let modifiers = stickyModifiers
        session?.send(.keyEvent(keyCode: keyCode, isDown: true, modifiers: modifiers))
        session?.send(.keyEvent(keyCode: keyCode, isDown: false, modifiers: modifiers))
        if !modifiers.isEmpty {
            DispatchQueue.main.async {
                self.stickyModifiers = []
            }
        }
    }

    func toggleModifier(_ modifier: KeyModifiers) {
        if stickyModifiers.contains(modifier) {
            stickyModifiers.remove(modifier)
        } else {
            stickyModifiers.insert(modifier)
        }
    }

    func toggleMute() {
        audioMuted.toggle()
        audioPlayer.setMuted(audioMuted)
        // Also stop the server sending audio at all while muted.
        session?.send(.streamPause(flags: audioMuted ? [.audio] : []))
    }

    // MARK: - Helpers

    private func setPhase(_ newPhase: SessionPhase) {
        DispatchQueue.main.async {
            self.phase = newPhase
        }
    }

    private func setIdleTimerDisabled(_ disabled: Bool) {
        DispatchQueue.main.async {
            UIApplication.shared.isIdleTimerDisabled = disabled
        }
    }
}

// MARK: - Trackpad input

extension ClientController: TrackpadInputHandler {
    func trackpadSend(_ message: Message) {
        session?.send(message)
    }
}

// MARK: - Session events

extension ClientController: ClientSessionDelegate {
    func session(_ session: ClientSession, authResult status: AuthStatus, serverName: String) {
        switch status {
        case .ok:
            reconnectAttempts = 0
            streamingActive = true
            setPhase(.streaming(serverName: serverName))
            setIdleTimerDisabled(true)
        case .pinRequired:
            setPhase(.pinEntry(serverName: serverName, errorText: nil))
        case .denied:
            terminalFailure = true
            setPhase(.failed(message: "The Mac denied the connection."))
        case .busy:
            terminalFailure = true
            setPhase(.failed(message: "Another device is already connected to this Mac."))
        }
    }

    func session(_ session: ClientSession, pinResult status: PinStatus) {
        switch status {
        case .ok:
            reconnectAttempts = 0
            streamingActive = true
            setPhase(.streaming(serverName: session.server.name))
            setIdleTimerDisabled(true)
        case .wrongPin:
            setPhase(.pinEntry(serverName: session.server.name,
                               errorText: "Wrong code — check the Mac's menu bar and try again."))
        case .lockedOut:
            terminalFailure = true
            setPhase(.failed(message: "Too many wrong codes. Wait a minute and try again."))
        }
    }

    func session(_ session: ClientSession, videoConfig width: UInt16, height: UInt16, sps: Data, pps: Data) {
        renderer.handleConfig(sps: sps, pps: pps)
    }

    func session(_ session: ClientSession, videoFrame data: Data, ptsMicros: UInt64, isKeyframe: Bool) {
        renderer.handleFrame(data: data, isKeyframe: isKeyframe)
    }

    func session(_ session: ClientSession, audioConfig sampleRate: UInt32, channels: UInt8) {
        audioPlayer.configure(sampleRate: sampleRate, channels: channels)
    }

    func session(_ session: ClientSession, audioFrame samples: Data, ptsMicros: UInt64) {
        audioPlayer.handleFrame(samples: samples)
    }

    func session(_ session: ClientSession, endedWith reason: String?) {
        guard self.session === session else { return }
        self.session = nil
        // Capture before cleanup resets it. Any drop after auth succeeded —
        // including a clean TCP EOF (server quit, Mac slept) — is unexpected
        // unless the user initiated it.
        let wasStreaming = streamingActive
        endSessionCleanup()

        if userInitiatedDisconnect {
            setPhase(.browsing)
            return
        }
        // A terminal auth failure (.busy/.denied/.lockedOut) already set a
        // .failed phase; the server closing the socket right after must not
        // clobber that screen.
        if terminalFailure {
            return
        }
        // The Mac deliberately ended the session (menu-bar Disconnect,
        // server quit) — respect it, don't auto-reconnect.
        if session.serverClosedIntentionally {
            setPhase(.browsing)
            return
        }
        // Keep the retry chain alive across failed reconnect attempts
        // (auth never succeeds on those, so wasStreaming alone isn't enough).
        let reconnecting = wasStreaming || reconnectAttempts > 0
        if reconnecting, reconnectAttempts < 3, let server = lastServer {
            reconnectAttempts += 1
            let delay = pow(2.0, Double(reconnectAttempts - 1))
            let generation = sessionGeneration
            DispatchQueue.global().asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self = self,
                      !self.userInitiatedDisconnect,
                      self.sessionGeneration == generation,
                      self.session == nil else { return }
                self.openSession(to: server)
            }
            setPhase(.connecting(serverName: server.name))
            return
        }
        if reconnecting {
            setPhase(.failed(message: reason ?? "Connection lost"))
        } else if let reason = reason {
            setPhase(.failed(message: reason))
        } else {
            setPhase(.browsing)
        }
    }
}
