import SwiftUI

/// The live session: video fills the screen, the whole surface acts as a
/// trackpad, and a floating toolbar exposes keyboard/mute/disconnect.
struct RemoteSessionView: View {
    @EnvironmentObject var controller: ClientController
    @State private var toolbarVisible = true

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            SampleBufferView(renderer: controller.renderer)
                .ignoresSafeArea()

            TrackpadOverlay(controller: controller)
                .ignoresSafeArea()

            // Invisible; hosts the system keyboard.
            KeyInputBridge(
                isActive: Binding(
                    get: { controller.keyboardActive },
                    set: { controller.keyboardActive = $0 }
                ),
                onInsertText: { controller.handleTypedText($0) },
                onDeleteBackward: { controller.handleDeleteBackward() }
            )
            .frame(width: 0, height: 0)

            VStack {
                if toolbarVisible {
                    SessionToolbar()
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                Spacer()
                if controller.keyboardActive {
                    KeyAccessoryBar()
                }
            }
        }
        .statusBarHidden(true)
        .onTapGesture(count: 3) {
            withAnimation {
                toolbarVisible.toggle()
            }
        }
    }
}
