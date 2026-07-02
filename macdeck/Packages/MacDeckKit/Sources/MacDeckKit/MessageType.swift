import Foundation

/// Wire identifier for each message. Values are part of the protocol;
/// never renumber, only append.
public enum MessageType: UInt8 {
    // Handshake / auth
    case hello = 0x01
    case authResult = 0x02
    case pinSubmit = 0x03
    case pinResult = 0x04

    // Video
    case videoConfig = 0x10
    case videoFrame = 0x11
    case requestKeyframe = 0x12
    case qualityChange = 0x13

    // Audio
    case audioConfig = 0x20
    case audioFrame = 0x21
    case streamPause = 0x22

    // Input
    case mouseMove = 0x30
    case mouseButton = 0x31
    case scroll = 0x32
    case keyEvent = 0x33
    case textInput = 0x34

    // Liveness / teardown
    case ping = 0x50
    case pong = 0x51
    case disconnect = 0x5F
}
