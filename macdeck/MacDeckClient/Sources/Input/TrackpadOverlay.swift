import SwiftUI
import UIKit
import MacDeckKit

/// Receives trackpad-style input events from the overlay.
protocol TrackpadInputHandler: AnyObject {
    func trackpadSend(_ message: Message)
}

/// The phone screen as a trackpad:
/// - one-finger pan   → cursor movement (relative deltas × sensitivity)
/// - one-finger tap   → left click (rapid taps escalate clickCount)
/// - two-finger tap   → right click
/// - long-press       → drag (button held while panning), with haptic
/// - two-finger pan   → scroll
final class TrackpadUIView: UIView {
    weak var handler: TrackpadInputHandler?
    var sensitivity: CGFloat = 2.5

    private var lastTapDate = Date.distantPast
    private var tapStreak = 0
    private var dragActive = false
    private var lastDragLocation = CGPoint.zero
    private let haptics = UIImpactFeedbackGenerator(style: .medium)

    // Coalesce cursor movement to at most ~120 messages/second.
    private var pendingDx: CGFloat = 0
    private var pendingDy: CGFloat = 0
    private var lastMoveSend = Date.distantPast

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        addGestureRecognizer(pan)

        let twoFingerPan = UIPanGestureRecognizer(target: self, action: #selector(handleScroll(_:)))
        twoFingerPan.minimumNumberOfTouches = 2
        twoFingerPan.maximumNumberOfTouches = 2
        addGestureRecognizer(twoFingerPan)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tap.numberOfTouchesRequired = 1
        addGestureRecognizer(tap)

        let twoFingerTap = UITapGestureRecognizer(target: self, action: #selector(handleTwoFingerTap(_:)))
        twoFingerTap.numberOfTouchesRequired = 2
        addGestureRecognizer(twoFingerTap)

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        longPress.minimumPressDuration = 0.4
        longPress.allowableMovement = 10
        addGestureRecognizer(longPress)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // MARK: - Cursor movement

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard !dragActive else { return }
        let translation = gesture.translation(in: self)
        gesture.setTranslation(.zero, in: self)
        sendMove(dx: translation.x * sensitivity, dy: translation.y * sensitivity,
                 flush: gesture.state == .ended || gesture.state == .cancelled)
    }

    private func sendMove(dx: CGFloat, dy: CGFloat, flush: Bool) {
        pendingDx += dx
        pendingDy += dy
        let now = Date()
        if flush || now.timeIntervalSince(lastMoveSend) >= 1.0 / 120.0 {
            if pendingDx != 0 || pendingDy != 0 {
                handler?.trackpadSend(.mouseMove(dx: Float(pendingDx), dy: Float(pendingDy)))
            }
            pendingDx = 0
            pendingDy = 0
            lastMoveSend = now
        }
    }

    // MARK: - Clicks

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        guard gesture.state == .ended else { return }
        // Rapid successive taps escalate the click count so macOS sees real
        // double/triple clicks — no recognizer delay on single taps.
        let now = Date()
        if now.timeIntervalSince(lastTapDate) < 0.35 {
            tapStreak = min(tapStreak + 1, 3)
        } else {
            tapStreak = 1
        }
        lastTapDate = now
        let count = UInt8(tapStreak)
        handler?.trackpadSend(.mouseButton(button: .left, action: .down, clickCount: count))
        handler?.trackpadSend(.mouseButton(button: .left, action: .up, clickCount: count))
    }

    @objc private func handleTwoFingerTap(_ gesture: UITapGestureRecognizer) {
        guard gesture.state == .ended else { return }
        handler?.trackpadSend(.mouseButton(button: .right, action: .down, clickCount: 1))
        handler?.trackpadSend(.mouseButton(button: .right, action: .up, clickCount: 1))
    }

    // MARK: - Drag

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            dragActive = true
            lastDragLocation = gesture.location(in: self)
            haptics.impactOccurred()
            handler?.trackpadSend(.mouseButton(button: .left, action: .down, clickCount: 1))
        case .changed:
            let location = gesture.location(in: self)
            let dx = (location.x - lastDragLocation.x) * sensitivity
            let dy = (location.y - lastDragLocation.y) * sensitivity
            lastDragLocation = location
            sendMove(dx: dx, dy: dy, flush: false)
        case .ended, .cancelled, .failed:
            if dragActive {
                sendMove(dx: 0, dy: 0, flush: true)
                handler?.trackpadSend(.mouseButton(button: .left, action: .up, clickCount: 1))
                dragActive = false
            }
        default:
            break
        }
    }

    // MARK: - Scroll

    @objc private func handleScroll(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: self)
        gesture.setTranslation(.zero, in: self)
        guard translation.x != 0 || translation.y != 0 else { return }
        // Natural scrolling: content follows fingers.
        handler?.trackpadSend(.scroll(dx: Float(translation.x), dy: Float(translation.y)))
    }
}

struct TrackpadOverlay: UIViewRepresentable {
    let controller: ClientController

    func makeUIView(context: Context) -> TrackpadUIView {
        let view = TrackpadUIView()
        view.handler = controller
        return view
    }

    func updateUIView(_ uiView: TrackpadUIView, context: Context) {
        uiView.sensitivity = CGFloat(controller.pointerSensitivity)
    }
}
