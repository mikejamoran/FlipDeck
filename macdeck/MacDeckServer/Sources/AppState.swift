import Foundation
import Combine

/// Observable UI state for the menu-bar popover. Mutated on the main
/// queue only (ServerController marshals updates).
final class AppState: ObservableObject {
    enum ConnectionStatus: Equatable {
        case idle
        case pairing(pin: String, deviceName: String)
        case connected(deviceName: String)
    }

    @Published var listenerStatus = "Starting…"
    @Published var connection: ConnectionStatus = .idle
    @Published var trustedDevices: [TrustedDevice] = []
    @Published var hasScreenRecording = false
    @Published var hasAccessibility = false

    func refreshPermissions() {
        hasScreenRecording = Permissions.hasScreenRecording
        hasAccessibility = Permissions.hasAccessibility
    }
}
