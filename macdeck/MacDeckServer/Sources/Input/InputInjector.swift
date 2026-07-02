import Foundation
import CoreGraphics
import MacDeckKit

/// Translates protocol input messages into CGEvents. The server owns the
/// virtual cursor position (the client only sends trackpad-style deltas),
/// so no coordinate mapping between phone and Mac is ever needed.
///
/// Requires the Accessibility TCC permission to post events.
final class InputInjector {
    private let queue = DispatchQueue(label: "macdeck.input")
    private let source = CGEventSource(stateID: .combinedSessionState)

    private var cursorPos: CGPoint
    private var leftButtonDown = false

    init() {
        // Start from wherever the real cursor currently is.
        cursorPos = CGEvent(source: nil)?.location ?? CGPoint(x: 100, y: 100)
    }

    func handle(_ message: Message) {
        queue.async { [weak self] in
            guard let self = self else { return }
            switch message {
            case let .mouseMove(dx, dy):
                self.moveBy(dx: CGFloat(InputInjector.sanitize(dx)),
                            dy: CGFloat(InputInjector.sanitize(dy)))
            case let .mouseButton(button, action, clickCount):
                self.button(button, action: action, clickCount: clickCount)
            case let .scroll(dx, dy):
                self.scrollBy(dx: InputInjector.sanitize(dx), dy: InputInjector.sanitize(dy))
            case let .keyEvent(keyCode, isDown, modifiers):
                self.key(keyCode: keyCode, isDown: isDown, modifiers: modifiers)
            case let .textInput(text):
                self.typeText(text)
            default:
                break
            }
        }
    }

    /// Wire floats are attacker-controlled bit patterns: NaN would poison
    /// the virtual cursor position forever, and huge values would trap in
    /// Int32()/CGFloat math. Clamp everything to a sane delta.
    private static func sanitize(_ value: Float) -> Float {
        guard value.isFinite else { return 0 }
        return min(max(value, -10_000), 10_000)
    }

    // MARK: - Mouse

    private var displayBounds: CGRect {
        CGDisplayBounds(CGMainDisplayID())
    }

    private func moveBy(dx: CGFloat, dy: CGFloat) {
        let bounds = displayBounds
        cursorPos.x = min(max(cursorPos.x + dx, bounds.minX), bounds.maxX - 1)
        cursorPos.y = min(max(cursorPos.y + dy, bounds.minY), bounds.maxY - 1)
        let type: CGEventType = leftButtonDown ? .leftMouseDragged : .mouseMoved
        let event = CGEvent(mouseEventSource: source, mouseType: type,
                            mouseCursorPosition: cursorPos, mouseButton: .left)
        event?.post(tap: .cghidEventTap)
    }

    private func button(_ button: MouseButton, action: ButtonAction, clickCount: UInt8) {
        let isDown = action == .down
        let type: CGEventType
        let cgButton: CGMouseButton
        switch button {
        case .left:
            type = isDown ? .leftMouseDown : .leftMouseUp
            cgButton = .left
            leftButtonDown = isDown
        case .right:
            type = isDown ? .rightMouseDown : .rightMouseUp
            cgButton = .right
        }
        let event = CGEvent(mouseEventSource: source, mouseType: type,
                            mouseCursorPosition: cursorPos, mouseButton: cgButton)
        // Required for double-clicks to register as such.
        event?.setIntegerValueField(.mouseEventClickState, value: Int64(max(clickCount, 1)))
        event?.post(tap: .cghidEventTap)
    }

    private func scrollBy(dx: Float, dy: Float) {
        let event = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2,
                            wheel1: Int32(dy.rounded()), wheel2: Int32(dx.rounded()), wheel3: 0)
        event?.post(tap: .cghidEventTap)
    }

    // MARK: - Keyboard

    private func flags(for modifiers: KeyModifiers) -> CGEventFlags {
        var flags: CGEventFlags = []
        if modifiers.contains(.command) { flags.insert(.maskCommand) }
        if modifiers.contains(.shift) { flags.insert(.maskShift) }
        if modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if modifiers.contains(.control) { flags.insert(.maskControl) }
        if modifiers.contains(.function) { flags.insert(.maskSecondaryFn) }
        return flags
    }

    /// Explicit key press (special keys, shortcuts with modifiers).
    private func key(keyCode: UInt16, isDown: Bool, modifiers: KeyModifiers) {
        guard let event = CGEvent(keyboardEventSource: source,
                                  virtualKey: CGKeyCode(keyCode), keyDown: isDown) else { return }
        event.flags = flags(for: modifiers)
        event.post(tap: .cghidEventTap)
    }

    /// Typed text from the phone keyboard. Unicode string injection handles
    /// any character (emoji, accents) without keycode mapping.
    private func typeText(_ text: String) {
        // Chunk long strings; keyboardSetUnicodeString has a modest limit.
        for chunk in text.chunked(intoMax: 20) {
            let utf16 = Array(chunk.utf16)
            guard let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
                  let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) else { continue }
            down.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
            up.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }
    }
}

private extension String {
    func chunked(intoMax size: Int) -> [String] {
        var result: [String] = []
        var current = ""
        for character in self {
            current.append(character)
            if current.utf16.count >= size {
                result.append(current)
                current = ""
            }
        }
        if !current.isEmpty {
            result.append(current)
        }
        return result
    }
}
