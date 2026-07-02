import XCTest
@testable import MacDeckKit

final class CodecTests: XCTestCase {
    /// One representative of every message type.
    private var allMessages: [Message] {
        [
            .hello(protocolVersion: 1, deviceID: UUID(), deviceName: "Mike's iPhone", token: Data(repeating: 0xAB, count: 32)),
            .hello(protocolVersion: 1, deviceID: UUID(), deviceName: "émoji 📱", token: nil),
            .authResult(status: .pinRequired, serverName: "Mike's Mac", screenWidth: 2560, screenHeight: 1600),
            .pinSubmit(pin: "482913"),
            .pinResult(status: .ok, token: Data(repeating: 0x01, count: 32)),
            .pinResult(status: .wrongPin, token: nil),
            .videoConfig(width: 2560, height: 1600, sps: Data([0x67, 0x64, 0x00]), pps: Data([0x68, 0xEE])),
            .videoFrame(isKeyframe: true, ptsMicros: 123_456_789, data: Data(repeating: 0x5A, count: 1000)),
            .requestKeyframe,
            .qualityChange(maxBitrate: 15_000_000, maxLongEdge: 2560, maxFPS: 60),
            .audioConfig(sampleRate: 48000, channels: 2),
            .audioFrame(ptsMicros: 42, samples: Data(repeating: 0x00, count: 1920)),
            .streamPause(flags: [.audio]),
            .mouseMove(dx: -3.5, dy: 12.25),
            .mouseButton(button: .right, action: .down, clickCount: 2),
            .scroll(dx: 0, dy: -40.5),
            .keyEvent(keyCode: 36, isDown: true, modifiers: [.command, .shift]),
            .textInput(text: "Hello, Mac! 👋"),
            .ping(seq: 7),
            .pong(seq: 7),
            .disconnect(reason: .serverShutdown, message: "bye"),
        ]
    }

    func testRoundTripEveryMessage() throws {
        for original in allMessages {
            let payload = original.encodePayload()
            let decoded = try Message.decode(type: original.type.rawValue, payload: payload)
            XCTAssertEqual(decoded, original)
        }
    }

    func testFramingRoundTrip() throws {
        let assembler = FrameAssembler()
        var wire = Data()
        for message in allMessages {
            wire.append(FrameCodec.encodeFrame(message))
        }
        let frames = try assembler.append(wire)
        XCTAssertEqual(frames.count, allMessages.count)
        for (frame, original) in zip(frames, allMessages) {
            let decoded = try Message.decode(type: frame.type, payload: frame.payload)
            XCTAssertEqual(decoded, original)
        }
    }

    func testFramingSurvivesByteAtATimeDelivery() throws {
        let assembler = FrameAssembler()
        let message = Message.videoFrame(isKeyframe: false, ptsMicros: 99, data: Data([1, 2, 3, 4, 5]))
        let wire = FrameCodec.encodeFrame(message)
        var collected: [(type: UInt8, payload: Data)] = []
        for byte in wire {
            collected.append(contentsOf: try assembler.append(Data([byte])))
        }
        XCTAssertEqual(collected.count, 1)
        let decoded = try Message.decode(type: collected[0].type, payload: collected[0].payload)
        XCTAssertEqual(decoded, message)
    }

    func testFramingSurvivesSplitAcrossFrames() throws {
        let assembler = FrameAssembler()
        let m1 = Message.ping(seq: 1)
        let m2 = Message.textInput(text: "abc")
        var wire = FrameCodec.encodeFrame(m1)
        wire.append(FrameCodec.encodeFrame(m2))
        let splitPoint = wire.count - 3
        var frames = try assembler.append(wire.prefix(splitPoint))
        frames.append(contentsOf: try assembler.append(wire.suffix(wire.count - splitPoint)))
        XCTAssertEqual(frames.count, 2)
        XCTAssertEqual(try Message.decode(type: frames[0].type, payload: frames[0].payload), m1)
        XCTAssertEqual(try Message.decode(type: frames[1].type, payload: frames[1].payload), m2)
    }

    func testOversizedFrameThrows() {
        let assembler = FrameAssembler()
        var w = BinaryWriter()
        w.writeUInt32(ProtocolConstants.maxFrameLength + 1)
        w.writeUInt8(MessageType.ping.rawValue)
        XCTAssertThrowsError(try assembler.append(w.data))
    }

    func testUnknownTypeThrows() {
        XCTAssertThrowsError(try Message.decode(type: 0xEE, payload: Data()))
    }

    func testTruncatedPayloadThrows() {
        let full = Message.keyEvent(keyCode: 36, isDown: true, modifiers: [.command]).encodePayload()
        XCTAssertThrowsError(try Message.decode(type: MessageType.keyEvent.rawValue, payload: full.prefix(3)))
    }

    func testReaderRejectsOutOfBounds() {
        var r = BinaryReader(Data([0x01]))
        XCTAssertThrowsError(try r.readUInt32())
    }
}
