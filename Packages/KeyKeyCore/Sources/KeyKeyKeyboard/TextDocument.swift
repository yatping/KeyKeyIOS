import Foundation

/// The text field the keyboard is typing into.
///
/// The keyboard logic talks to this protocol rather than to `UITextDocumentProxy`, so
/// the same controller drives the real extension, the in-app practice field and the
/// unit tests.
public protocol TextDocument: AnyObject {
    /// Inserts text at the cursor, replacing the marked text if there is any.
    func insert(_ text: String)
    func deleteBackward()
    /// Shows `text` as the in-progress composition. An empty string removes it.
    func setMarkedText(_ text: String)
    /// Text before the cursor, as far as the host exposes it.
    var contextBeforeInput: String? { get }
    /// Whether the field wants sentences to start with a capital letter.
    var capitalizesSentences: Bool { get }
}
