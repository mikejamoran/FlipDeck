import SwiftUI

struct PinEntryView: View {
    let serverName: String
    let errorText: String?

    @EnvironmentObject var controller: ClientController
    @State private var pin = ""
    @FocusState private var pinFieldFocused: Bool

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "lock.shield")
                .font(.system(size: 44))
                .foregroundColor(.accentColor)
            Text("Pair with \(serverName)")
                .font(.title3.bold())
            Text("Enter the 6-digit code shown in the MacDeck menu on your Mac.")
                .font(.callout)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            TextField("000000", text: $pin)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .font(.system(size: 34, weight: .bold, design: .monospaced))
                .multilineTextAlignment(.center)
                .frame(width: 200)
                .focused($pinFieldFocused)
                .onChange(of: pin) { newValue in
                    let digits = newValue.filter(\.isNumber).prefix(6)
                    pin = String(digits)
                    if pin.count == 6 {
                        controller.submitPin(pin)
                        pin = ""
                    }
                }

            if let errorText = errorText {
                Text(errorText)
                    .font(.caption)
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Button("Cancel") {
                controller.backToBrowsing()
            }
        }
        .onAppear {
            pinFieldFocused = true
        }
    }
}
