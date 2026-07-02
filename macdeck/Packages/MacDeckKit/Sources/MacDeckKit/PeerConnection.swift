#if canImport(Network)
import Foundation
import Network

/// Wraps an `NWConnection` with MacDeck framing. Used identically by the
/// Mac server (for accepted connections) and the iOS client (for outbound
/// connections).
public final class PeerConnection {
    public let connection: NWConnection

    /// Called for every decoded message. Invoked on the receive queue.
    public var onMessage: ((Message) -> Void)?
    /// Called on connection state changes. Invoked on the receive queue.
    public var onStateChange: ((NWConnection.State) -> Void)?
    /// Called when the stream fails or desyncs beyond recovery.
    public var onError: ((Error) -> Void)?

    private let queue: DispatchQueue
    private let assembler = FrameAssembler()
    /// Bytes handed to NWConnection but not yet acknowledged as sent.
    /// Used by the server for backpressure-based frame dropping.
    private let inFlightBytes = AtomicCounter()

    public init(connection: NWConnection, label: String) {
        self.connection = connection
        self.queue = DispatchQueue(label: "macdeck.peer.\(label)")
    }

    public convenience init(endpoint: NWEndpoint, label: String) {
        let params = NWParameters.tcp
        if let tcp = params.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options {
            tcp.noDelay = true
        }
        self.init(connection: NWConnection(to: endpoint, using: params), label: label)
    }

    public var bytesInFlight: Int {
        inFlightBytes.value
    }

    public func start() {
        connection.stateUpdateHandler = { [weak self] state in
            self?.onStateChange?(state)
        }
        receiveLoop()
        connection.start(queue: queue)
    }

    public func send(_ message: Message) {
        let frame = FrameCodec.encodeFrame(message)
        inFlightBytes.add(frame.count)
        connection.send(content: frame, completion: .contentProcessed { [weak self] error in
            self?.inFlightBytes.add(-frame.count)
            if let error = error {
                self?.onError?(error)
            }
        })
    }

    public func cancel() {
        connection.cancel()
    }

    private func receiveLoop() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }
            if let data = data, !data.isEmpty {
                do {
                    let frames = try self.assembler.append(data)
                    for frame in frames {
                        let message = try Message.decode(type: frame.type, payload: frame.payload)
                        self.onMessage?(message)
                    }
                } catch {
                    self.onError?(error)
                    self.connection.cancel()
                    return
                }
            }
            if let error = error {
                self.onError?(error)
                return
            }
            if isComplete {
                self.onStateChange?(.cancelled)
                return
            }
            self.receiveLoop()
        }
    }
}

/// Minimal lock-protected counter (Swift 5 mode; no Atomics dependency).
final class AtomicCounter {
    private var _value = 0
    private let lock = NSLock()

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return _value
    }

    func add(_ delta: Int) {
        lock.lock()
        _value += delta
        lock.unlock()
    }
}
#endif
