import SwiftUI
import MacDeckKit

struct SessionToolbar: View {
    @EnvironmentObject var controller: ClientController

    var body: some View {
        HStack(spacing: 18) {
            Button {
                controller.keyboardActive.toggle()
            } label: {
                Image(systemName: controller.keyboardActive ? "keyboard.fill" : "keyboard")
            }

            Button {
                controller.toggleMute()
            } label: {
                Image(systemName: controller.audioMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
            }

            Spacer()

            Button {
                controller.disconnect()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.red)
            }
        }
        .font(.title3)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .padding(.horizontal, 24)
        .padding(.top, 8)
    }
}

/// Row of special keys and sticky modifier chips shown above the keyboard.
/// Modifiers are one-shot: pick ⌘, type "c", and ⌘C is sent.
struct KeyAccessoryBar: View {
    @EnvironmentObject var controller: ClientController

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                modifierChip("⌘", .command)
                modifierChip("⇧", .shift)
                modifierChip("⌥", .option)
                modifierChip("⌃", .control)
                Divider().frame(height: 22)
                keyButton("esc", KeyCodes.escape)
                keyButton("tab", KeyCodes.tab)
                keyButton("return", KeyCodes.returnKey)
                keyButton("←", KeyCodes.leftArrow)
                keyButton("↑", KeyCodes.upArrow)
                keyButton("↓", KeyCodes.downArrow)
                keyButton("→", KeyCodes.rightArrow)
            }
            .padding(.horizontal, 12)
        }
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }

    private func modifierChip(_ label: String, _ modifier: KeyModifiers) -> some View {
        let active = controller.stickyModifiers.contains(modifier)
        return Button {
            controller.toggleModifier(modifier)
        } label: {
            Text(label)
                .font(.system(size: 16, weight: .semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(active ? Color.accentColor : Color.secondary.opacity(0.25),
                            in: RoundedRectangle(cornerRadius: 8))
                .foregroundColor(active ? .white : .primary)
        }
    }

    private func keyButton(_ label: String, _ keyCode: UInt16) -> some View {
        Button {
            controller.sendSpecialKey(keyCode)
        } label: {
            Text(label)
                .font(.system(size: 14, weight: .medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.secondary.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
                .foregroundColor(.primary)
        }
    }
}
