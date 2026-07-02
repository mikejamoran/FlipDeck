import SwiftUI

struct ServerListView: View {
    @EnvironmentObject var controller: ClientController
    @EnvironmentObject var browser: ServerBrowser

    var body: some View {
        NavigationStack {
            Group {
                if browser.servers.isEmpty {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text(browser.statusText)
                            .foregroundColor(.secondary)
                        Text("Make sure MacDeck Server is running on your Mac and both devices are on the same Wi-Fi.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                } else {
                    List(browser.servers) { server in
                        Button {
                            controller.connect(to: server)
                        } label: {
                            HStack {
                                Image(systemName: "desktopcomputer")
                                    .font(.title2)
                                VStack(alignment: .leading) {
                                    Text(server.name)
                                        .font(.headline)
                                    Text("Tap to connect")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundColor(.secondary)
                            }
                            .padding(.vertical, 6)
                        }
                    }
                }
            }
            .navigationTitle("MacDeck")
        }
        .onAppear {
            browser.start()
        }
        .onDisappear {
            browser.stop()
        }
    }
}
