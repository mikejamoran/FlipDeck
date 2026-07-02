import Foundation
import Network
import MacDeckKit

struct DiscoveredServer: Identifiable, Equatable {
    /// Stable identity for the list UI.
    let id: String
    /// Human-readable name (the Mac's computer name).
    let name: String
    let endpoint: NWEndpoint
    /// Persistent server UUID from the TXT record; keys the trust token.
    let serverID: String?
}

/// Browses for `_macdeck._tcp` Macs on the local network.
///
/// The first browse triggers iOS's Local Network permission prompt; the
/// service type must also be declared in Info.plist `NSBonjourServices`.
final class ServerBrowser: ObservableObject {
    @Published var servers: [DiscoveredServer] = []
    @Published var statusText = "Searching…"

    private var browser: NWBrowser?
    private let queue = DispatchQueue(label: "macdeck.browser")

    func start() {
        stop()
        let descriptor = NWBrowser.Descriptor.bonjourWithTXTRecord(
            type: ProtocolConstants.bonjourServiceType, domain: nil)
        let browser = NWBrowser(for: descriptor, using: .tcp)
        browser.stateUpdateHandler = { [weak self] state in
            DispatchQueue.main.async {
                switch state {
                case .ready:
                    self?.statusText = "Searching for Macs…"
                case .failed(let error):
                    self?.statusText = "Discovery failed: \(error.localizedDescription)"
                case .waiting:
                    self?.statusText = "Waiting for local network permission…"
                default:
                    break
                }
            }
        }
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            let servers = results.compactMap { ServerBrowser.server(from: $0) }
                .sorted { $0.name < $1.name }
            DispatchQueue.main.async {
                self?.servers = servers
            }
        }
        browser.start(queue: queue)
        self.browser = browser
    }

    func stop() {
        browser?.cancel()
        browser = nil
    }

    private static func server(from result: NWBrowser.Result) -> DiscoveredServer? {
        guard case let .service(name, _, _, _) = result.endpoint else { return nil }
        let serverID = txtValue(result: result, key: ProtocolConstants.TXTKey.serverID)
        return DiscoveredServer(id: serverID ?? name, name: name,
                                endpoint: result.endpoint, serverID: serverID)
    }

    private static func txtValue(result: NWBrowser.Result, key: String) -> String? {
        guard case let .bonjour(txtRecord) = result.metadata else { return nil }
        // NWTXTRecord's subscript returns the entry's string value.
        // (If the SDK in use exposes Entry? here instead, match
        // `case let .string(value)` on it — see CLAUDE.md fix spots.)
        return txtRecord[key]
    }
}
