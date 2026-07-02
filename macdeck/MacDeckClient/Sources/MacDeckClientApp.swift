import SwiftUI

@main
struct MacDeckClientApp: App {
    @StateObject private var controller = ClientController()
    @StateObject private var browser = ServerBrowser()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(controller)
                .environmentObject(browser)
                .preferredColorScheme(.dark)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var controller: ClientController
    @EnvironmentObject var browser: ServerBrowser

    var body: some View {
        switch controller.phase {
        case .browsing:
            ServerListView()
        case let .connecting(serverName):
            VStack(spacing: 16) {
                ProgressView()
                Text("Connecting to \(serverName)…")
                    .foregroundColor(.secondary)
                Button("Cancel") {
                    controller.backToBrowsing()
                }
            }
        case let .pinEntry(serverName, errorText):
            PinEntryView(serverName: serverName, errorText: errorText)
        case .streaming:
            RemoteSessionView()
        case let .failed(message):
            VStack(spacing: 16) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.largeTitle)
                    .foregroundColor(.orange)
                Text(message)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                Button("Try Again") {
                    controller.retry()
                }
                Button("Back to Mac List") {
                    controller.backToBrowsing()
                }
            }
        }
    }
}
