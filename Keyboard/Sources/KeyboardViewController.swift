import KeyKeyCore
import KeyKeyKeyboard
import UIKit

/// The keyboard extension's entry point. All behaviour lives in the `KeyKeyKeyboard`
/// package; this class only connects it to the system.
final class KeyboardViewController: UIInputViewController {
    private var controller: KeyboardController?
    private var document: ProxyDocument?

    override func viewDidLoad() {
        super.viewDidLoad()

        let document = ProxyDocument { [unowned self] in textDocumentProxy }
        // The engine takes long enough to load that the system can give up on a keyboard
        // that waits for it, so the keys go up first.
        let controller = KeyboardController(
            dataDirectory: KeyKeyEnvironment.engineDataDirectory(), startsEngineLater: true
        )
        controller.document = document
        controller.onNextKeyboard = { [weak self] in self?.advanceToNextInputMode() }
        self.document = document
        self.controller = controller

        let keyboard = KeyKeyInputView(controller: controller)
        keyboard.onDismiss = { [weak self] in self?.dismissKeyboard() }
        // The keyboard goes inside the system's own input view, pinned to its edges.
        // Replacing `inputView` outright leaves the keyboard without a width: the system
        // only sizes the view it created, and the keys end up off the left edge.
        view.addSubview(keyboard)
        NSLayoutConstraint.activate([
            keyboard.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keyboard.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keyboard.topAnchor.constraint(equalTo: view.topAnchor),
            keyboard.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        DispatchQueue.main.async { [weak controller] in
            controller?.startEngineIfNeeded()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        controller?.reloadSettings()
        configureForHost()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        controller?.finishComposition()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        configureForHost()
        let intact = document?.isCompositionIntact ?? true
        if !intact {
            document?.abandonComposition()
        }
        controller?.documentDidChange(compositionIntact: intact)
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        controller?.handleMemoryWarning()
    }

    private func configureForHost() {
        let proxy = textDocumentProxy
        switch proxy.keyboardAppearance {
        case .dark: overrideUserInterfaceStyle = .dark
        case .light: overrideUserInterfaceStyle = .light
        default: overrideUserInterfaceStyle = .unspecified
        }
        let (label, isPrimary) = switch proxy.returnKeyType ?? .default {
        case .go: ("前往", true)
        case .google, .search, .yahoo: ("搜尋", true)
        case .join: ("加入", true)
        case .next: ("下一個", false)
        case .route: ("路線", true)
        case .send: ("傳送", true)
        case .done: ("完成", true)
        case .continue: ("繼續", true)
        case .emergencyCall: ("緊急", true)
        default: ("換行", false)
        }
        controller?.configure(showsGlobe: needsInputModeSwitchKey, returnLabel: label, returnIsPrimary: isPrimary)
    }
}
