#if canImport(UIKit)
    import UIKit

    /// Drives the host app's text field from a keyboard extension.
    public final class ProxyDocument: TextDocument {
        private let proxy: () -> UITextDocumentProxy
        private var marked = ""
        private var lastEdit = Date.distantPast

        /// - Parameter proxy: Returns the current `textDocumentProxy`. It is looked up on
        ///   every use because UIKit may replace the proxy object between fields.
        public init(proxy: @escaping () -> UITextDocumentProxy) {
            self.proxy = proxy
        }

        public func insert(_ text: String) {
            let proxy = proxy()
            lastEdit = Date()
            if marked.isEmpty {
                proxy.insertText(text)
            } else {
                // Turn the composition into the final text in place, then release it.
                proxy.setMarkedText(text, selectedRange: NSRange(location: (text as NSString).length, length: 0))
                proxy.unmarkText()
                marked = ""
            }
        }

        public func deleteBackward() {
            lastEdit = Date()
            proxy().deleteBackward()
        }

        public func setMarkedText(_ text: String) {
            let proxy = proxy()
            lastEdit = Date()
            if text.isEmpty {
                guard !marked.isEmpty else { return }
                proxy.setMarkedText("", selectedRange: NSRange(location: 0, length: 0))
                proxy.unmarkText()
            } else {
                proxy.setMarkedText(text, selectedRange: NSRange(location: (text as NSString).length, length: 0))
            }
            marked = text
        }

        public var contextBeforeInput: String? {
            proxy().documentContextBeforeInput
        }

        public var capitalizesSentences: Bool {
            let proxy = proxy()
            if proxy.keyboardType == .emailAddress || proxy.keyboardType == .URL {
                return false
            }
            return (proxy.autocapitalizationType ?? .sentences) == .sentences
        }

        /// Whether the composition is still where the keyboard put it. `false` means the
        /// user moved the cursor or the app changed the text.
        ///
        /// Hosts report the keyboard's own edits through the same callbacks, sometimes
        /// before their context has caught up, so a change that arrives right after one of
        /// our edits is never treated as foreign: wrongly abandoning a composition on every
        /// key would be far worse than noticing a cursor move a moment late.
        public var isCompositionIntact: Bool {
            guard !marked.isEmpty else { return true }
            if Date().timeIntervalSince(lastEdit) < 0.3 {
                return true
            }
            guard let context = proxy().documentContextBeforeInput else { return false }
            return context.hasSuffix(marked)
        }

        /// Forget the composition without touching the document (it is already gone).
        public func abandonComposition() {
            marked = ""
        }
    }

    /// Drives a `UITextView` or `UITextField` inside the app (the practice field).
    public final class TextInputDocument: TextDocument {
        public weak var input: (UIResponder & UITextInput)?
        private var marked = ""

        public init(input: UIResponder & UITextInput) {
            self.input = input
        }

        public func insert(_ text: String) {
            guard let input else { return }
            if !marked.isEmpty {
                input.setMarkedText(text, selectedRange: NSRange(location: (text as NSString).length, length: 0))
                input.unmarkText()
                marked = ""
            } else {
                input.insertText(text)
            }
        }

        public func deleteBackward() {
            input?.deleteBackward()
        }

        public func setMarkedText(_ text: String) {
            guard let input else { return }
            if text.isEmpty {
                guard !marked.isEmpty else { return }
                input.setMarkedText("", selectedRange: NSRange(location: 0, length: 0))
                input.unmarkText()
            } else {
                input.setMarkedText(text, selectedRange: NSRange(location: (text as NSString).length, length: 0))
            }
            marked = text
        }

        public var contextBeforeInput: String? {
            guard let input, let cursor = input.selectedTextRange?.start,
                  let range = input.textRange(from: input.beginningOfDocument, to: cursor)
            else { return nil }
            return input.text(in: range)
        }

        public var capitalizesSentences: Bool {
            (input?.autocapitalizationType ?? .sentences) == .sentences
        }
    }
#endif
