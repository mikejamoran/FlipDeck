import SwiftUI

@main
struct MacDeckServerApp: App {
    @StateObject private var appState: AppState
    private let controller: ServerController

    init() {
        let state = AppState()
        _appState = StateObject(wrappedValue: state)
        let controller = ServerController(appState: state)
        self.controller = controller
        controller.start()
    }

    var body: some Scene {
        MenuBarExtra("MacDeck", systemImage: "rectangle.connected.to.line.below") {
            MenuBarView(controller: controller)
                .environmentObject(appState)
        }
        .menuBarExtraStyle(.window)
    }
}
