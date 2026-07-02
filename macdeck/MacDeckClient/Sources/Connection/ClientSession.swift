import Foundation
import Network
import UIKit
import MacDeckKit

protocol ClientSessionDelegate: AnyObject {
    func session(_ session: ClientSession, authResult status: AuthStatus, serverName: String)
    func session(_ session: ClientSession, pinResult status: PinStatus)
    func session(_ session: ClientSession, videoConfig width: UInt16, height: UInt16, sps: Data, pps: Data)
    func session(_ session: ClientSession, videoFrame data: Data, ptsMicros: UInt64, isKeyframe: Bool)
    func session(_ session: ClientSession, audioConfig sampleRate: UInt32, channels: UInt8)
    func session(_ session: ClientSession, audioFrame samples: Data, ptsMicros: UInt64)
    func session(_ session: ClientSession, endedWith reason: String?)
}

/// Outbound connection to a Mac: drives the handshake, dispatches stream
/// and control messages, and runs the keepalive ping.
final class ClientSession {
    weak var delegate: ClientSessionDelegate?

    let server: DiscoveredServer

    private let peer: PeerConnection
    private var pingTimer: DispatchSourceTimer?
    private var pingSeq: UInt32 = 0
    private var lastPongDate = Date()
    private var ended = false
    private let lock = NSLock()
    /// True when the server sent a deliberate disconnect (.normal /
    /// .serverShutdown) — the controller must not auto-reconnect then.
    private(set) var serverClosedIntentionally = false

    /// Stable per-install device identity presented to servers.
    static var deviceID: UUID {
        let key = "MacDeckDeviceID"
        if let stored = UserDefaults.standard.string(forKey: key), let id = UUID(uuidString: stored) {
            return id
        }
        let id = UUID()
        UserDefaults.standard.set(id.uuidString, forKey: key)
        return id
    }

    init(server: DiscoveredServer) {
        self.server = server
        self.peer = PeerConnection(endpoint: server.endpoint, label: "client")
    }

    func connect() {
        peer.onMessage = { [weak self] message in
            self?.handle(message)
        }
        peer.onStateChange = { [weak self] state in
            guard let self = self else { return }
            switch state {
            case .ready:
                self.sendHello()
                // Ping from the start: the server idle-kills silent
                // connections after 15 s, and PIN entry can take longer.
                self.startPinging()
            case .failed(let error):
                self.finish(reason: error.localizedDescription)
            case .cancelled:
                self.finish(reason: nil)
            default:
                break
            }
        }
        peer.onError = { [weak self] error in
            self?.finish(reason: error.localizedDescription)
        }
        peer.start()
    }

    func disconnect() {
        peer.send(.disconnect(reason: .normal, message: ""))
        // Capture peer strongly: the controller drops its reference to this
        // session immediately, and an NWConnection must be cancelled
        // explicitly or it leaks.
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) { [peer] in
            peer.cancel()
        }
    }

    func send(_ message: Message) {
        peer.send(message)
    }

    func submitPin(_ pin: String) {
        peer.send(.pinSubmit(pin: pin))
    }

    private func sendHello() {
        var token: Data?
        if let serverID = server.serverID {
            token = KeychainToken.token(forServer: serverID)
        }
        let name = UIDevice.current.name
        peer.send(.hello(protocolVersion: ProtocolConstants.version,
                         deviceID: ClientSession.deviceID,
                         deviceName: name,
                         token: token))
    }

    private func handle(_ message: Message) {
        switch message {
        case let .authResult(status, serverName, _, _):
            delegate?.session(self, authResult: status, serverName: serverName)
        case let .pinResult(status, token):
            if status == .ok, let token = token, let serverID = server.serverID {
                KeychainToken.save(token: token, forServer: serverID)
            }
            delegate?.session(self, pinResult: status)
        case let .videoConfig(width, height, sps, pps):
            delegate?.session(self, videoConfig: width, height: height, sps: sps, pps: pps)
        case let .videoFrame(isKeyframe, ptsMicros, data):
            delegate?.session(self, videoFrame: data, ptsMicros: ptsMicros, isKeyframe: isKeyframe)
        case let .audioConfig(sampleRate, channels):
            delegate?.session(self, audioConfig: sampleRate, channels: channels)
        case let .audioFrame(ptsMicros, samples):
            delegate?.session(self, audioFrame: samples, ptsMicros: ptsMicros)
        case let .ping(seq):
            peer.send(.pong(seq: seq))
        case .pong:
            lock.lock()
            lastPongDate = Date()
            lock.unlock()
        case let .disconnect(reason, text):
            let description: String?
            switch reason {
            case .normal, .serverShutdown:
                lock.lock()
                serverClosedIntentionally = true
                lock.unlock()
                description = nil
            default:
                description = text.isEmpty ? "Disconnected (\(reason))" : text
            }
            finish(reason: description)
        default:
            break
        }
    }

    private func startPinging() {
        guard pingTimer == nil else { return }
        lock.lock()
        lastPongDate = Date()
        lock.unlock()
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global())
        timer.schedule(deadline: .now() + ProtocolConstants.pingInterval,
                       repeating: ProtocolConstants.pingInterval)
        timer.setEventHandler { [weak self] in
            guard let self = self else { return }
            self.lock.lock()
            let silent = Date().timeIntervalSince(self.lastPongDate)
            self.lock.unlock()
            if silent > ProtocolConstants.pingTimeout {
                self.finish(reason: "Connection timed out")
                return
            }
            self.pingSeq &+= 1
            self.peer.send(.ping(seq: self.pingSeq))
        }
        timer.resume()
        pingTimer = timer
    }

    private func finish(reason: String?) {
        lock.lock()
        let alreadyEnded = ended
        ended = true
        lock.unlock()
        guard !alreadyEnded else { return }
        pingTimer?.cancel()
        pingTimer = nil
        peer.cancel()
        delegate?.session(self, endedWith: reason)
    }
}
