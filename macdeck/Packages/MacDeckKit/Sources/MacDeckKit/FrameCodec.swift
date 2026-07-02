import Foundation

public enum FrameCodecError: Error {
    case frameTooLarge(UInt32)
}

/// Length-prefixed framing:
///
///     +----------------+-----------+------------------+
///     | length: UInt32 | type: U8  | payload bytes    |
///     +----------------+-----------+------------------+
///     length = 1 + payload byte count, big-endian.
///
public enum FrameCodec {
    /// Wraps a message into a wire-ready frame.
    public static func encodeFrame(_ message: Message) -> Data {
        let payload = message.encodePayload()
        var w = BinaryWriter(capacity: 5 + payload.count)
        w.writeUInt32(UInt32(1 + payload.count))
        w.writeUInt8(message.type.rawValue)
        w.writeBytes(payload)
        return w.data
    }
}

/// Stateful inbound accumulator: feed it raw TCP chunks, it emits complete
/// (type, payload) frames, tolerating frames split across arbitrary
/// chunk boundaries.
public final class FrameAssembler {
    private var buffer = Data()

    public init() {}

    /// Appends received bytes and returns every complete frame now available.
    /// Throws if a frame header announces an impossible length (desync).
    public func append(_ chunk: Data) throws -> [(type: UInt8, payload: Data)] {
        buffer.append(chunk)
        var frames: [(UInt8, Data)] = []
        while true {
            guard buffer.count >= 5 else { break }
            var r = BinaryReader(buffer)
            let length = try r.readUInt32()
            guard length >= 1, length <= ProtocolConstants.maxFrameLength else {
                throw FrameCodecError.frameTooLarge(length)
            }
            let total = 4 + Int(length)
            guard buffer.count >= total else { break }
            let type = buffer[buffer.startIndex + 4]
            let payload = buffer.subdata(in: (buffer.startIndex + 5)..<(buffer.startIndex + total))
            buffer.removeSubrange(buffer.startIndex..<(buffer.startIndex + total))
            frames.append((type, payload))
        }
        return frames
    }
}
