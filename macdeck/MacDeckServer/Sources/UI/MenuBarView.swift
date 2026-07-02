import SwiftUI
import AppKit

struct MenuBarView: View {
    let controller: ServerController
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("MacDeck")
                .font(.headline)
            Text(appState.listenerStatus)
                .font(.caption)
                .foregroundColor(.secondary)

            Divider()
            permissionsSection
            Divider()
            connectionSection

            if !appState.trustedDevices.isEmpty {
                Divider()
                trustedSection
            }

            Divider()
            Button("Quit MacDeck") {
                NSApplication.shared.terminate(nil)
            }
        }
        .padding(14)
        .frame(width: 280)
        .onAppear {
            appState.refreshPermissions()
        }
    }

    @ViewBuilder
    private var permissionsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            permissionRow(name: "Screen Recording",
                          granted: appState.hasScreenRecording,
                          action: Permissions.openScreenRecordingSettings)
            permissionRow(name: "Accessibility",
                          granted: appState.hasAccessibility,
                          action: Permissions.openAccessibilitySettings)
            if !appState.hasScreenRecording {
                Text("Relaunch MacDeck after granting Screen Recording.")
                    .font(.caption2)
                    .foregroundColor(.orange)
            }
        }
    }

    private func permissionRow(name: String, granted: Bool, action: @escaping () -> Void) -> some View {
        HStack {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundColor(granted ? .green : .orange)
            Text(name)
            Spacer()
            if !granted {
                Button("Open Settings", action: action)
                    .font(.caption)
            }
        }
    }

    @ViewBuilder
    private var connectionSection: some View {
        switch appState.connection {
        case .idle:
            Label("Waiting for iPhone…", systemImage: "iphone")
                .foregroundColor(.secondary)
        case let .pairing(pin, deviceName):
            VStack(alignment: .leading, spacing: 6) {
                Text("Pairing request from \(deviceName)")
                    .font(.caption)
                Text(pin)
                    .font(.system(size: 34, weight: .bold, design: .monospaced))
                    .frame(maxWidth: .infinity)
                Text("Enter this code on your iPhone.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        case let .connected(deviceName):
            VStack(alignment: .leading, spacing: 6) {
                Label("Connected: \(deviceName)", systemImage: "iphone.radiowaves.left.and.right")
                    .foregroundColor(.green)
                Button("Disconnect") {
                    controller.disconnectClient()
                }
            }
        }
    }

    @ViewBuilder
    private var trustedSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Trusted devices")
                .font(.caption)
                .foregroundColor(.secondary)
            ForEach(appState.trustedDevices) { device in
                HStack {
                    Text(device.name)
                        .font(.caption)
                    Spacer()
                    Button("Revoke") {
                        controller.revokeDevice(device.id)
                    }
                    .font(.caption2)
                }
            }
        }
    }
}
