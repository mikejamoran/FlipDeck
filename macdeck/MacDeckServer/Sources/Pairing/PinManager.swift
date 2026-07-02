import Foundation
import CryptoKit
import MacDeckKit

/// Generates and validates the 6-digit pairing PIN, with per-device
/// attempt limiting and lockout.
final class PinManager {
    static let maxAttempts = 5
    static let lockoutSeconds: TimeInterval = 60

    private(set) var currentPin: String?
    private var attempts = 0
    private var lockoutUntil: [UUID: Date] = [:]

    enum ValidationResult {
        case ok
        case wrongPin
        case lockedOut
    }

    func isLockedOut(deviceID: UUID) -> Bool {
        if let until = lockoutUntil[deviceID], until > Date() {
            return true
        }
        lockoutUntil[deviceID] = nil
        return false
    }

    /// Generates a fresh PIN for a pairing session and resets the attempt count.
    func generatePin() -> String {
        attempts = 0
        let pin = String(format: "%06d", Int.random(in: 0...999_999))
        currentPin = pin
        return pin
    }

    func validate(pin submitted: String, deviceID: UUID) -> ValidationResult {
        if isLockedOut(deviceID: deviceID) {
            return .lockedOut
        }
        guard let expected = currentPin, constantTimeEquals(submitted, expected) else {
            attempts += 1
            if attempts >= PinManager.maxAttempts {
                lockoutUntil[deviceID] = Date().addingTimeInterval(PinManager.lockoutSeconds)
                currentPin = nil
                return .lockedOut
            }
            return .wrongPin
        }
        currentPin = nil
        attempts = 0
        return .ok
    }

    func clear() {
        currentPin = nil
        attempts = 0
    }

    /// Issues a fresh trust token; the raw token goes to the client, only
    /// its SHA-256 is persisted server-side.
    static func makeToken() -> (raw: Data, hash: Data) {
        var bytes = [UInt8](repeating: 0, count: ProtocolConstants.tokenLength)
        for i in 0..<bytes.count {
            bytes[i] = UInt8.random(in: 0...255)
        }
        let raw = Data(bytes)
        return (raw, hash(of: raw))
    }

    static func hash(of token: Data) -> Data {
        Data(SHA256.hash(data: token))
    }

    private func constantTimeEquals(_ a: String, _ b: String) -> Bool {
        let aBytes = [UInt8](a.utf8)
        let bBytes = [UInt8](b.utf8)
        guard aBytes.count == bBytes.count else { return false }
        var diff: UInt8 = 0
        for i in 0..<aBytes.count {
            diff |= aBytes[i] ^ bBytes[i]
        }
        return diff == 0
    }
}
