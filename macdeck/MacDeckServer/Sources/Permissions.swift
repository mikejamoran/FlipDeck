import Foundation
import CoreGraphics
import ApplicationServices
import AppKit

/// TCC permission preflight for the two permissions MacDeck needs:
/// Screen Recording (ScreenCaptureKit) and Accessibility (CGEvent posting).
enum Permissions {
    static var hasScreenRecording: Bool {
        CGPreflightScreenCaptureAccess()
    }

    static var hasAccessibility: Bool {
        AXIsProcessTrusted()
    }

    /// Triggers the system Screen Recording prompt (first call only).
    /// After granting, macOS requires the app to be relaunched.
    static func requestScreenRecording() {
        _ = CGRequestScreenCaptureAccess()
    }

    /// Triggers the system Accessibility prompt (first call only).
    static func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openScreenRecordingSettings() {
        openSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
    }

    static func openAccessibilitySettings() {
        openSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    private static func openSettings(_ urlString: String) {
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }
}
