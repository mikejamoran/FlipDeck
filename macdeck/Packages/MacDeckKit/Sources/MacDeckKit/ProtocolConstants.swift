import Foundation

/// Shared constants for the MacDeck wire protocol.
public enum ProtocolConstants {
    /// Bumped on any incompatible wire change. Server rejects mismatches.
    public static let version: UInt16 = 1

    /// Bonjour service type advertised by the Mac and browsed by the iPhone.
    /// Must match `NSBonjourServices` in the iOS Info.plist.
    public static let bonjourServiceType = "_macdeck._tcp"

    /// TXT record keys published alongside the Bonjour service.
    public enum TXTKey {
        public static let serverID = "id"
        public static let protocolVersion = "v"
    }

    /// Upper bound on a single frame's payload; anything larger means the
    /// stream is desynchronized and the connection should be torn down.
    public static let maxFrameLength: UInt32 = 16 * 1024 * 1024

    /// Size in bytes of the trust token issued after successful pairing.
    public static let tokenLength = 32

    /// Keepalive cadence and timeout.
    public static let pingInterval: TimeInterval = 5
    public static let pingTimeout: TimeInterval = 15
}
