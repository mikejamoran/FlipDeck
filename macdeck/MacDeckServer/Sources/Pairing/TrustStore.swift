import Foundation
import MacDeckKit

struct TrustedDevice: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    let tokenHash: Data
    let addedAt: Date
}

/// Persists the list of paired devices as JSON in Application Support.
final class TrustStore {
    private(set) var devices: [TrustedDevice] = []
    private let fileURL: URL
    private let queue = DispatchQueue(label: "macdeck.truststore")

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("MacDeck", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("trusted.json")
        load()
    }

    func isTrusted(deviceID: UUID, token: Data) -> Bool {
        let hash = PinManager.hash(of: token)
        return queue.sync {
            devices.contains { $0.id == deviceID && $0.tokenHash == hash }
        }
    }

    func add(deviceID: UUID, name: String, tokenHash: Data) {
        queue.sync {
            devices.removeAll { $0.id == deviceID }
            devices.append(TrustedDevice(id: deviceID, name: name, tokenHash: tokenHash, addedAt: Date()))
            save()
        }
    }

    func revoke(deviceID: UUID) {
        queue.sync {
            devices.removeAll { $0.id == deviceID }
            save()
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        devices = (try? decoder.decode([TrustedDevice].self, from: data)) ?? []
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(devices) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
