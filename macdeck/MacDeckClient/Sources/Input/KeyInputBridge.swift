import SwiftUI
import UIKit

/// Invisible view that conforms to UIKeyInput so the system keyboard can
/// type into the remote Mac. Using UIKeyInput directly (rather than a
/// UITextField) avoids all text-state synchronization issues: every
/// insertion and every backspace is forwarded and immediately forgotten.
final class KeyInputUIView: UIView, UIKeyInput {
    var onInsertText: ((String) -> Void)?
    var onDeleteBackward: (() -> Void)?

    override var canBecomeFirstResponder: Bool { true }

    var hasText: Bool { true }

    var keyboardType: UIKeyboardType = .default
    var autocorrectionType: UITextAutocorrectionType = .no
    var autocapitalizationType: UITextAutocapitalizationType = .none

    func insertText(_ text: String) {
        onInsertText?(text)
    }

    func deleteBackward() {
        onDeleteBackward?()
    }
}

struct KeyInputBridge: UIViewRepresentable {
    @Binding var isActive: Bool
    let onInsertText: (String) -> Void
    let onDeleteBackward: () -> Void

    func makeUIView(context: Context) -> KeyInputUIView {
        // Zero-sized in the layout, so it never receives touches; it exists
        // only to host the system keyboard as first responder.
        let view = KeyInputUIView()
        view.onInsertText = onInsertText
        view.onDeleteBackward = onDeleteBackward
        return view
    }

    func updateUIView(_ uiView: KeyInputUIView, context: Context) {
        uiView.onInsertText = onInsertText
        uiView.onDeleteBackward = onDeleteBackward
        DispatchQueue.main.async {
            if isActive, !uiView.isFirstResponder {
                uiView.becomeFirstResponder()
            } else if !isActive, uiView.isFirstResponder {
                uiView.resignFirstResponder()
            }
        }
    }
}
