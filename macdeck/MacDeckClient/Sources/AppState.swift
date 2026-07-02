import Foundation

/// Where the client currently is in its lifecycle. Drives which screen
/// ContentView shows.
enum SessionPhase: Equatable {
    case browsing
    case connecting(serverName: String)
    case pinEntry(serverName: String, errorText: String?)
    case streaming(serverName: String)
    case failed(message: String)
}
