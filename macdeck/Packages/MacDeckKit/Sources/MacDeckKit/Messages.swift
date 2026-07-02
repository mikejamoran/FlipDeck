import Foundation

public enum MessageDecodeError: Error {
    case unknownType(UInt8)
    case malformedPayload(MessageType)
}

public enum AuthStatus: UInt8 {
    case ok = 0
    case pinRequired = 1
    case denied = 2
    case busy = 3
}

public enum PinStatus: UInt8 {
    case ok = 0
    case wrongPin = 1
    case lockedOut = 2
}

public enum DisconnectReason: UInt8 {
    case normal = 0
    case protocolMismatch = 1
    case authFailure = 2
    case serverShutdown = 3
    case replaced = 4
    case error = 5
}

public enum MouseButton: UInt8 {
    case left = 0
    case right = 1
}

public enum ButtonAction: UInt8 {
    case up = 0
    case down = 1
}

/// Modifier bitmask used by `keyEvent`.
public struct KeyModifiers: OptionSet {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public static let command = KeyModifiers(rawValue: 1 << 0)
    public static let shift = KeyModifiers(rawValue: 1 << 1)
    public static let option = KeyModifiers(rawValue: 1 << 2)
    public static let control = KeyModifiers(rawValue: 1 << 3)
    public static let function = KeyModifiers(rawValue: 1 << 4)
}

/// `streamPause` flag bits.
public struct StreamPauseFlags: OptionSet {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let audio = StreamPauseFlags(rawValue: 1 << 0)
    public static let video = StreamPauseFlags(rawValue: 1 << 1)
}

/// Every message that can cross the wire, with typed payloads.
public enum Message: Equatable {
    case hello(protocolVersion: UInt16, deviceID: UUID, deviceName: String, token: Data?)
    case authResult(status: AuthStatus, serverName: String, screenWidth: UInt16, screenHeight: UInt16)
    case pinSubmit(pin: String)
    case pinResult(status: PinStatus, token: Data?)

    case videoConfig(width: UInt16, height: UInt16, sps: Data, pps: Data)
    case videoFrame(isKeyframe: Bool, ptsMicros: UInt64, data: Data)
    case requestKeyframe
    case qualityChange(maxBitrate: UInt32, maxLongEdge: UInt16, maxFPS: UInt8)

    case audioConfig(sampleRate: UInt32, channels: UInt8)
    case audioFrame(ptsMicros: UInt64, samples: Data)
    case streamPause(flags: StreamPauseFlags)

    case mouseMove(dx: Float, dy: Float)
    case mouseButton(button: MouseButton, action: ButtonAction, clickCount: UInt8)
    case scroll(dx: Float, dy: Float)
    case keyEvent(keyCode: UInt16, isDown: Bool, modifiers: KeyModifiers)
    case textInput(text: String)

    case ping(seq: UInt32)
    case pong(seq: UInt32)
    case disconnect(reason: DisconnectReason, message: String)

    public var type: MessageType {
        switch self {
        case .hello: return .hello
        case .authResult: return .authResult
        case .pinSubmit: return .pinSubmit
        case .pinResult: return .pinResult
        case .videoConfig: return .videoConfig
        case .videoFrame: return .videoFrame
        case .requestKeyframe: return .requestKeyframe
        case .qualityChange: return .qualityChange
        case .audioConfig: return .audioConfig
        case .audioFrame: return .audioFrame
        case .streamPause: return .streamPause
        case .mouseMove: return .mouseMove
        case .mouseButton: return .mouseButton
        case .scroll: return .scroll
        case .keyEvent: return .keyEvent
        case .textInput: return .textInput
        case .ping: return .ping
        case .pong: return .pong
        case .disconnect: return .disconnect
        }
    }

    /// Payload bytes only — framing (length + type) is added by `FrameCodec`.
    public func encodePayload() -> Data {
        var w = BinaryWriter()
        switch self {
        case let .hello(protocolVersion, deviceID, deviceName, token):
            w.writeUInt16(protocolVersion)
            w.writeUUID(deviceID)
            w.writeString(deviceName)
            if let token = token {
                w.writeUInt8(1)
                w.writeData(token)
            } else {
                w.writeUInt8(0)
            }
        case let .authResult(status, serverName, screenWidth, screenHeight):
            w.writeUInt8(status.rawValue)
            w.writeString(serverName)
            w.writeUInt16(screenWidth)
            w.writeUInt16(screenHeight)
        case let .pinSubmit(pin):
            w.writeString(pin)
        case let .pinResult(status, token):
            w.writeUInt8(status.rawValue)
            if let token = token {
                w.writeUInt8(1)
                w.writeData(token)
            } else {
                w.writeUInt8(0)
            }
        case let .videoConfig(width, height, sps, pps):
            w.writeUInt16(width)
            w.writeUInt16(height)
            w.writeData(sps)
            w.writeData(pps)
        case let .videoFrame(isKeyframe, ptsMicros, data):
            w.writeUInt8(isKeyframe ? 1 : 0)
            w.writeUInt64(ptsMicros)
            w.writeData(data)
        case .requestKeyframe:
            break
        case let .qualityChange(maxBitrate, maxLongEdge, maxFPS):
            w.writeUInt32(maxBitrate)
            w.writeUInt16(maxLongEdge)
            w.writeUInt8(maxFPS)
        case let .audioConfig(sampleRate, channels):
            w.writeUInt32(sampleRate)
            w.writeUInt8(channels)
        case let .audioFrame(ptsMicros, samples):
            w.writeUInt64(ptsMicros)
            w.writeData(samples)
        case let .streamPause(flags):
            w.writeUInt8(flags.rawValue)
        case let .mouseMove(dx, dy):
            w.writeFloat32(dx)
            w.writeFloat32(dy)
        case let .mouseButton(button, action, clickCount):
            w.writeUInt8(button.rawValue)
            w.writeUInt8(action.rawValue)
            w.writeUInt8(clickCount)
        case let .scroll(dx, dy):
            w.writeFloat32(dx)
            w.writeFloat32(dy)
        case let .keyEvent(keyCode, isDown, modifiers):
            w.writeUInt16(keyCode)
            w.writeUInt8(isDown ? 1 : 0)
            w.writeUInt32(modifiers.rawValue)
        case let .textInput(text):
            w.writeString(text)
        case let .ping(seq):
            w.writeUInt32(seq)
        case let .pong(seq):
            w.writeUInt32(seq)
        case let .disconnect(reason, message):
            w.writeUInt8(reason.rawValue)
            w.writeString(message)
        }
        return w.data
    }

    public static func decode(type rawType: UInt8, payload: Data) throws -> Message {
        guard let type = MessageType(rawValue: rawType) else {
            throw MessageDecodeError.unknownType(rawType)
        }
        var r = BinaryReader(payload)
        do {
            switch type {
            case .hello:
                let version = try r.readUInt16()
                let deviceID = try r.readUUID()
                let deviceName = try r.readString()
                let hasToken = try r.readUInt8()
                let token: Data? = hasToken == 1 ? try r.readData() : nil
                return .hello(protocolVersion: version, deviceID: deviceID, deviceName: deviceName, token: token)
            case .authResult:
                guard let status = AuthStatus(rawValue: try r.readUInt8()) else {
                    throw MessageDecodeError.malformedPayload(type)
                }
                let serverName = try r.readString()
                let width = try r.readUInt16()
                let height = try r.readUInt16()
                return .authResult(status: status, serverName: serverName, screenWidth: width, screenHeight: height)
            case .pinSubmit:
                return .pinSubmit(pin: try r.readString())
            case .pinResult:
                guard let status = PinStatus(rawValue: try r.readUInt8()) else {
                    throw MessageDecodeError.malformedPayload(type)
                }
                let hasToken = try r.readUInt8()
                let token: Data? = hasToken == 1 ? try r.readData() : nil
                return .pinResult(status: status, token: token)
            case .videoConfig:
                let width = try r.readUInt16()
                let height = try r.readUInt16()
                let sps = try r.readData()
                let pps = try r.readData()
                return .videoConfig(width: width, height: height, sps: sps, pps: pps)
            case .videoFrame:
                let flags = try r.readUInt8()
                let pts = try r.readUInt64()
                let data = try r.readData()
                return .videoFrame(isKeyframe: (flags & 1) == 1, ptsMicros: pts, data: data)
            case .requestKeyframe:
                return .requestKeyframe
            case .qualityChange:
                let maxBitrate = try r.readUInt32()
                let maxLongEdge = try r.readUInt16()
                let maxFPS = try r.readUInt8()
                return .qualityChange(maxBitrate: maxBitrate, maxLongEdge: maxLongEdge, maxFPS: maxFPS)
            case .audioConfig:
                let sampleRate = try r.readUInt32()
                let channels = try r.readUInt8()
                return .audioConfig(sampleRate: sampleRate, channels: channels)
            case .audioFrame:
                let pts = try r.readUInt64()
                let samples = try r.readData()
                return .audioFrame(ptsMicros: pts, samples: samples)
            case .streamPause:
                return .streamPause(flags: StreamPauseFlags(rawValue: try r.readUInt8()))
            case .mouseMove:
                let dx = try r.readFloat32()
                let dy = try r.readFloat32()
                return .mouseMove(dx: dx, dy: dy)
            case .mouseButton:
                guard let button = MouseButton(rawValue: try r.readUInt8()),
                      let action = ButtonAction(rawValue: try r.readUInt8()) else {
                    throw MessageDecodeError.malformedPayload(type)
                }
                let clickCount = try r.readUInt8()
                return .mouseButton(button: button, action: action, clickCount: clickCount)
            case .scroll:
                let dx = try r.readFloat32()
                let dy = try r.readFloat32()
                return .scroll(dx: dx, dy: dy)
            case .keyEvent:
                let keyCode = try r.readUInt16()
                let isDown = try r.readUInt8() == 1
                let modifiers = KeyModifiers(rawValue: try r.readUInt32())
                return .keyEvent(keyCode: keyCode, isDown: isDown, modifiers: modifiers)
            case .textInput:
                return .textInput(text: try r.readString())
            case .ping:
                return .ping(seq: try r.readUInt32())
            case .pong:
                return .pong(seq: try r.readUInt32())
            case .disconnect:
                let reason = DisconnectReason(rawValue: try r.readUInt8()) ?? .error
                let message = try r.readString()
                return .disconnect(reason: reason, message: message)
            }
        } catch let error as MessageDecodeError {
            throw error
        } catch {
            throw MessageDecodeError.malformedPayload(type)
        }
    }
}
