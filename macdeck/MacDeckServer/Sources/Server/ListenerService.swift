import Foundation
import Network
import MacDeckKit

protocol ListenerServiceDelegate: AnyObject {
    func listener(_ service: ListenerService, didAccept connection: NWConnection)
    func listener(_ service: ListenerService, didChangeState description: String)
}

/// Listens on an ephemeral TCP port and advertises it over Bonjour as
/// `_macdeck._tcp`, with the persistent server UUID in the TXT record so
/// clients can look up their stored trust token before connecting.
final class ListenerService {
    weak var delegate: ListenerServiceDelegate?

    let serverID: UUID
    let serviceName: String

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "macdeck.listener")

    init() {
        let defaults = UserDefaults.standard
        if let stored = defaults.string(forKey: "MacDeckServerID"), let id = UUID(uuidString: stored) {
            serverID = id
        } else {
            serverID = UUID()
            defaults.set(serverID.uuidString, forKey: "MacDeckServerID")
        }
        serviceName = Host.current().localizedName ?? "Mac"
    }

    func start() {
        stop()
        let params = NWParameters.tcp
        if let tcp = params.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options {
            tcp.noDelay = true
        }
        do {
            let listener = try NWListener(using: params)
            listener.service = NWListener.Service(
                name: serviceName,
                type: ProtocolConstants.bonjourServiceType,
                domain: nil,
                txtRecord: ListenerService.txtRecordData([
                    ProtocolConstants.TXTKey.serverID: serverID.uuidString,
                    ProtocolConstants.TXTKey.protocolVersion: String(ProtocolConstants.version),
                ])
            )
            listener.stateUpdateHandler = { [weak self] state in
                guard let self = self else { return }
                switch state {
                case .ready:
                    self.delegate?.listener(self, didChangeState: "Advertising as \(self.serviceName)")
                case .failed(let error):
                    self.delegate?.listener(self, didChangeState: "Listener failed: \(error.localizedDescription)")
                    // Retry after a beat; Bonjour hiccups happen on network changes.
                    self.queue.asyncAfter(deadline: .now() + 2) {
                        self.start()
                    }
                case .cancelled:
                    self.delegate?.listener(self, didChangeState: "Stopped")
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                guard let self = self else { return }
                self.delegate?.listener(self, didAccept: connection)
            }
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            delegate?.listener(self, didChangeState: "Listener error: \(error.localizedDescription)")
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    /// Standard DNS TXT record encoding: length-prefixed "key=value" entries.
    /// Built by hand to avoid depending on NWTXTRecord API surface.
    static func txtRecordData(_ entries: [String: String]) -> Data {
        var data = Data()
        for (key, value) in entries.sorted(by: { $0.key < $1.key }) {
            let entry = Data("\(key)=\(value)".utf8)
            guard entry.count <= 255 else { continue }
            data.append(UInt8(entry.count))
            data.append(entry)
        }
        return data
    }
}
