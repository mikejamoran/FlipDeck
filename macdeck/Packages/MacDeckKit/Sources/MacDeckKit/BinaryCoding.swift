import Foundation

/// Appends big-endian primitives to a growing `Data`.
public struct BinaryWriter {
    public private(set) var data = Data()

    public init() {}

    public init(capacity: Int) {
        data.reserveCapacity(capacity)
    }

    /// Appends raw bytes with no length prefix (framing, pre-encoded payloads).
    public mutating func writeBytes(_ value: Data) {
        data.append(value)
    }

    public mutating func writeUInt8(_ value: UInt8) {
        data.append(value)
    }

    public mutating func writeUInt16(_ value: UInt16) {
        withUnsafeBytes(of: value.bigEndian) { data.append(contentsOf: $0) }
    }

    public mutating func writeUInt32(_ value: UInt32) {
        withUnsafeBytes(of: value.bigEndian) { data.append(contentsOf: $0) }
    }

    public mutating func writeUInt64(_ value: UInt64) {
        withUnsafeBytes(of: value.bigEndian) { data.append(contentsOf: $0) }
    }

    public mutating func writeFloat32(_ value: Float) {
        writeUInt32(value.bitPattern)
    }

    /// UInt16 byte count followed by UTF-8 bytes. Strings longer than
    /// 65535 bytes are truncated at a character boundary.
    public mutating func writeString(_ value: String) {
        var bytes = Data(value.utf8)
        if bytes.count > Int(UInt16.max) {
            var truncated = String(value.prefix(8192))
            while truncated.utf8.count > Int(UInt16.max) {
                truncated = String(truncated.dropLast())
            }
            bytes = Data(truncated.utf8)
        }
        writeUInt16(UInt16(bytes.count))
        data.append(bytes)
    }

    /// UInt32 byte count followed by raw bytes.
    public mutating func writeData(_ value: Data) {
        writeUInt32(UInt32(value.count))
        data.append(value)
    }

    /// 16 raw bytes.
    public mutating func writeUUID(_ value: UUID) {
        let u = value.uuid
        data.append(contentsOf: [
            u.0, u.1, u.2, u.3, u.4, u.5, u.6, u.7,
            u.8, u.9, u.10, u.11, u.12, u.13, u.14, u.15,
        ])
    }
}

public enum BinaryReaderError: Error {
    case outOfBounds
    case invalidString
}

/// Bounds-checked big-endian reads over a `Data` payload.
public struct BinaryReader {
    private let data: Data
    private var offset: Int

    public init(_ data: Data) {
        self.data = data
        self.offset = data.startIndex
    }

    public var remainingCount: Int {
        data.endIndex - offset
    }

    private mutating func readBytes(_ count: Int) throws -> Data {
        guard count >= 0, remainingCount >= count else {
            throw BinaryReaderError.outOfBounds
        }
        let slice = data.subdata(in: offset..<(offset + count))
        offset += count
        return slice
    }

    public mutating func readUInt8() throws -> UInt8 {
        let bytes = try readBytes(1)
        return bytes[bytes.startIndex]
    }

    public mutating func readUInt16() throws -> UInt16 {
        let bytes = try readBytes(2)
        return bytes.reduce(UInt16(0)) { ($0 << 8) | UInt16($1) }
    }

    public mutating func readUInt32() throws -> UInt32 {
        let bytes = try readBytes(4)
        return bytes.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }

    public mutating func readUInt64() throws -> UInt64 {
        let bytes = try readBytes(8)
        return bytes.reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
    }

    public mutating func readFloat32() throws -> Float {
        Float(bitPattern: try readUInt32())
    }

    public mutating func readString() throws -> String {
        let count = Int(try readUInt16())
        let bytes = try readBytes(count)
        guard let string = String(data: bytes, encoding: .utf8) else {
            throw BinaryReaderError.invalidString
        }
        return string
    }

    public mutating func readData() throws -> Data {
        let count = Int(try readUInt32())
        return try readBytes(count)
    }

    public mutating func readUUID() throws -> UUID {
        let bytes = [UInt8](try readBytes(16))
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    public mutating func readRemaining() throws -> Data {
        try readBytes(remainingCount)
    }
}
