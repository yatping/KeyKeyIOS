import KeyKeyCore
import KeyKeyKeyboard
import SwiftUI
import UIKit

/// A text area that always uses the KeyKey keyboard, so it can be tried before (or
/// without) enabling it system-wide. It runs the very same keyboard code as the extension.
struct PracticeView: View {
    @State private var keyboardIsUp = false

    var body: some View {
        NavigationStack {
            PracticeTextView()
                .ignoresSafeArea(.keyboard, edges: .bottom)
                .navigationTitle(Loc.pick("試打", "Try It"))
                .navigationBarTitleDisplayMode(.inline)
                // The keyboard is translucent: without this the tab bar shows through it.
                .toolbar(keyboardIsUp ? .hidden : .visible, for: .tabBar)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardIsUp = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardIsUp = false
        }
    }
}

struct PracticeTextView: UIViewRepresentable {
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.font = .preferredFont(forTextStyle: .title3)
        textView.adjustsFontForContentSizeCategory = true
        textView.textContainerInset = UIEdgeInsets(top: 16, left: 12, bottom: 16, right: 12)
        textView.accessibilityIdentifier = "practice.text"
        context.coordinator.attach(to: textView)
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.controller?.reloadSettings()
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        private(set) var controller: KeyboardController?
        private var document: TextInputDocument?

        func attach(to textView: UITextView) {
            // Keep the practice keyboard's state apart from the real extension's.
            let controller = KeyboardController(
                dataDirectory: KeyKeyEnvironment.engineDataDirectory(),
                state: UserDefaults(suiteName: "practice") ?? .standard
            )
            let document = TextInputDocument(input: textView)
            controller.document = document
            controller.configure(showsGlobe: false, returnLabel: Loc.pick("換行", "return"), returnIsPrimary: false)
            let keyboard = KeyKeyInputView(controller: controller)
            keyboard.onDismiss = { [weak textView] in textView?.resignFirstResponder() }
            textView.inputView = keyboard
            textView.delegate = self
            self.controller = controller
            self.document = document
            DispatchQueue.main.async { textView.becomeFirstResponder() }
        }

        func textViewDidEndEditing(_: UITextView) {
            controller?.finishComposition()
        }
    }
}
