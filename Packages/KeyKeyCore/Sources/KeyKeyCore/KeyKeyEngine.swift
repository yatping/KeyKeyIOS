import Foundation
import KeyKeyEngineFFI

/// Non-printable keys, using the engine's (OpenVanilla) key codes. Printable keys are
/// sent as their ASCII value.
public enum EngineKey: UInt32, Sendable {
    case backspace = 8
    case tab = 9
    case enter = 13
    case escape = 27
    case left = 28
    case right = 29
    case up = 30
    case down = 31
    case space = 32
    case delete = 127
}

public struct EngineModifiers: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public static let shift = EngineModifiers(rawValue: 0x0008)
    public static let capsLock = EngineModifiers(rawValue: 0x0040)
}

public enum EngineError: Error, LocalizedError {
    case missingData(URL)
    case initializationFailed(String)

    public var errorDescription: String? {
        switch self {
        case let .missingData(url): "Engine data not found at \(url.path)"
        case let .initializationFailed(reason): "Engine failed to start: \(reason)"
        }
    }
}

/// A Swift handle on the KeyKey Rust engine: one runtime plus one typing session.
///
/// The engine is the unmodified core of KeyKeyMac / KeyKeyWin by Keith Li
/// (<https://github.com/keithligh/KeyKeyMac>). This class only marshals calls.
///
/// - Important: Not thread-safe. Use it from one thread (the keyboard uses the main thread).
///
/// ### Memory on iOS
/// The 45 MB lexicon is memory-mapped and costs almost nothing, but each table-based
/// input method decodes its table onto the heap the first time it is used (roughly
/// 6–50 MB) and the engine keeps every table it has decoded. A keyboard extension has
/// a hard memory ceiling, so ``switchInputMethod(to:)`` restarts the runtime to make
/// sure only one table is ever resident.
public final class KeyKeyEngine {
    /// Folder containing `Databases/KeyKeyLexicon.klm` and `DataTables/*.cin`.
    public let dataDirectory: URL
    /// Writable folder for preferences and the learned-phrase database.
    public let userDirectory: URL
    public let locale: String

    private var runtime: OpaquePointer?
    private var session: OpaquePointer?

    public init(dataDirectory: URL, userDirectory: URL, locale: String = "zh-HK") throws {
        self.dataDirectory = dataDirectory
        self.userDirectory = userDirectory
        self.locale = locale
        try start()
    }

    deinit { stop() }

    private func start() throws {
        let lexicon = dataDirectory.appendingPathComponent("Databases/KeyKeyLexicon.klm")
        guard FileManager.default.fileExists(atPath: lexicon.path) else {
            throw EngineError.missingData(lexicon)
        }
        try FileManager.default.createDirectory(at: userDirectory, withIntermediateDirectories: true)
        KeyKeyEngine.seedTouchDefaults(userDirectory: userDirectory)

        var error = KkBytes(ptr: nil, len: 0, cap: 0)
        let created = dataDirectory.path.withEngineBytes { dataPointer, dataLength in
            userDirectory.path.withEngineBytes { userPointer, userLength in
                locale.withEngineBytes { localePointer, localeLength in
                    kk_runtime_create(
                        dataPointer,
                        dataLength,
                        userPointer,
                        userLength,
                        localePointer,
                        localeLength,
                        &error
                    )
                }
            }
        }
        guard let created else {
            let reason = consumeString(error)
            throw EngineError.initializationFailed(reason.isEmpty ? "unknown error" : reason)
        }
        runtime = created
        session = kk_session_create()
        kk_session_activate(session, runtime)
    }

    private func stop() {
        if let session {
            if let runtime {
                kk_session_deactivate(session, runtime)
            }
            kk_session_destroy(session)
        }
        if let runtime {
            kk_runtime_destroy(runtime)
        }
        session = nil
        runtime = nil
    }

    // MARK: Information

    public var databaseVersion: String {
        consumeString(kk_runtime_database_version(runtime))
    }

    public var isLexiconMemoryMapped: Bool {
        kk_runtime_is_mmap_active(runtime) != 0
    }

    public static var sqliteVersion: String {
        consumeString(kk_sqlite_runtime_version())
    }

    // MARK: Input methods

    public func availableInputMethods() -> [EngineInputMethod] {
        EngineInputMethod.decodeList(kk_runtime_available_ims(runtime))
    }

    public var inputMethod: String {
        consumeString(kk_runtime_primary_im(runtime))
    }

    /// Makes `identifier` the active input method and releases the memory of the
    /// previous one. Any composition in progress is discarded.
    ///
    /// The choice is written to the engine's preference file first and the runtime is
    /// then restarted, so the old and the new table are never in memory together.
    public func switchInputMethod(to identifier: String) throws {
        guard identifier != inputMethod else { return }
        stop()
        KeyKeyEngine.writePreference("PrimaryInputMethod", identifier, userDirectory: userDirectory)
        try start()
        if inputMethod != identifier {
            // The preference file was not picked up (first launch, unknown id): fall back
            // to the in-process switch.
            _ = identifier.withEngineBytes { kk_runtime_set_primary_im(runtime, $0, $1) }
        }
    }

    /// Drops every decoded table by restarting the runtime. Call on memory warnings.
    public func trimMemory() {
        stop()
        try? start()
    }

    /// Output Simplified Chinese instead of Traditional.
    public var isSimplifiedOutput: Bool {
        get { kk_runtime_is_sc_enabled(runtime) != 0 }
        set { _ = kk_runtime_set_sc_enabled(runtime, newValue ? 1 : 0) }
    }

    /// Offer the characters that commonly follow the one just committed (upstream's
    /// "associated phrases", 聯想詞) as candidates. Changing it restarts the runtime,
    /// so set it between compositions.
    public var suggestsFollowingCharacters: Bool {
        get { KeyKeyEngine.aroundFilters(userDirectory: userDirectory).contains(KeyKeyEngine.associatedPhraseFilter) }
        set {
            guard newValue != suggestsFollowingCharacters else { return }
            var filters = KeyKeyEngine.aroundFilters(userDirectory: userDirectory)
            filters.removeAll { $0 == KeyKeyEngine.associatedPhraseFilter }
            if newValue {
                filters.append(KeyKeyEngine.associatedPhraseFilter)
            }
            stop()
            KeyKeyEngine.writeAroundFilters(filters, userDirectory: userDirectory)
            try? start()
        }
    }

    /// Hides suggestions that are showing without touching the document.
    public func dismissSuggestions() {
        _ = EngineSnapshot.decode(kk_session_dismiss_associated_if_any(session, runtime))
    }

    // MARK: Typing

    public var isComposing: Bool {
        kk_session_is_composing(session) != 0
    }

    /// Sends one key. Printable keys are their ASCII value; see ``EngineKey`` for the rest.
    public func handle(keyCode: UInt32, modifiers: EngineModifiers = []) -> EngineSnapshot {
        EngineSnapshot.decode(kk_session_handle_key(session, runtime, keyCode, modifiers.rawValue, nil, 0))
    }

    public func handle(_ key: EngineKey, modifiers: EngineModifiers = []) -> EngineSnapshot {
        handle(keyCode: key.rawValue, modifiers: modifiers)
    }

    /// Types an ASCII string key by key and returns the final state. Text committed
    /// along the way is accumulated in the result's `committedText`.
    public func type(_ text: String, modifiers: EngineModifiers = []) -> EngineSnapshot {
        var committed = ""
        var last = EngineSnapshot()
        var handledAny = false
        for scalar in text.unicodeScalars where scalar.isASCII {
            last = handle(keyCode: scalar.value, modifiers: modifiers)
            committed += last.committedText
            handledAny = handledAny || last.handled
        }
        last.committedText = committed
        last.handled = handledAny
        return last
    }

    /// Picks a candidate by its index in ``EngineSnapshot/candidates``.
    public func selectCandidate(at index: Int) -> EngineSnapshot {
        guard index >= 0 else { return snapshot() }
        // The engine selects within the visible page, so move the page first.
        let moved = EngineSnapshot.decode(kk_session_highlight_candidate(session, runtime, index))
        let local = index % max(moved.candidatesPerPage, 1)
        return EngineSnapshot.decode(kk_session_select_candidate(session, runtime, local))
    }

    /// Commits the composition, if any, followed by `text` (punctuation, emoji, …).
    public func commit(_ text: String) -> EngineSnapshot {
        text.withEngineBytes { EngineSnapshot.decode(kk_session_commit_direct(session, runtime, $0, $1)) }
    }

    /// Ends the composition and returns the text that should stay in the document.
    public func finishComposition() -> String {
        let residue = consumeString(kk_session_residue_text(session, runtime))
        kk_session_clear(session)
        return residue
    }

    /// Throws the composition away.
    public func reset() {
        kk_session_clear(session)
    }

    public func snapshot() -> EngineSnapshot {
        EngineSnapshot.decode(kk_session_snapshot(session, runtime, 1))
    }

    // MARK: Preferences

    /// Writes one value into an engine preference file. The files use the same names
    /// and format as KeyKeyMac / KeyKeyWin, so the engine reads them unchanged.
    ///
    /// - Parameter module: An input-method identifier for its own file
    ///   (`com.keykeywin.KeyKey.<module>.plist`), or `nil` for the main file.
    public static func writePreference(
        _ key: String, _ value: String, module: String? = nil, userDirectory: URL
    ) {
        try? FileManager.default.createDirectory(at: userDirectory, withIntermediateDirectories: true)
        let path = preferenceFile(module: module, userDirectory: userDirectory).path
        guard let plist = path.withEngineBytes({ kk_plist_open($0, $1, 1) }) else { return }
        defer { kk_plist_destroy(plist) }
        key.withEngineBytes { keyPointer, keyLength in
            value.withEngineBytes { kk_plist_set_string(plist, keyPointer, keyLength, $0, $1) }
        }
        _ = kk_plist_write(plist)
    }

    private static let associatedPhraseFilter = "AssociatedPhrase"
    private static let aroundFiltersKey = "ActivatedAroundFilters"

    private static func mainPreferences(userDirectory: URL) -> [String: Any] {
        let file = preferenceFile(module: nil, userDirectory: userDirectory)
        guard let data = try? Data(contentsOf: file),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return [:] }
        return plist
    }

    private static func aroundFilters(userDirectory: URL) -> [String] {
        mainPreferences(userDirectory: userDirectory)[aroundFiltersKey] as? [String] ?? []
    }

    /// The engine's C interface only sets strings, and this preference is a list, so
    /// the file is rewritten here. Call only while no runtime has it open.
    private static func writeAroundFilters(_ filters: [String], userDirectory: URL) {
        var plist = mainPreferences(userDirectory: userDirectory)
        plist[aroundFiltersKey] = filters
        guard let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) else {
            return
        }
        try? FileManager.default.createDirectory(at: userDirectory, withIntermediateDirectories: true)
        try? data.write(to: preferenceFile(module: nil, userDirectory: userDirectory), options: .atomic)
    }

    static func preferenceFile(module: String?, userDirectory: URL) -> URL {
        userDirectory.appendingPathComponent(
            module.map { "com.keykeywin.KeyKey.\($0).plist" } ?? "com.keykeywin.KeyKey.plist"
        )
    }

    /// Seeds preferences that suit a touch keyboard, once, without overriding anything
    /// that already exists.
    ///
    /// On the desktop, Cangjie and Quick show candidates only after Space. On a phone
    /// there is a candidate bar instead of a number row, so candidates should follow
    /// every key: this turns on upstream's `ComposeWhileTyping` for those tables.
    static func seedTouchDefaults(userDirectory: URL) {
        for module in ["Generic-cj-cin", "Generic-cj5-hk-cin", "Generic-simplex-cin", "Generic-simplex5-hk-cin"] {
            let file = preferenceFile(module: module, userDirectory: userDirectory)
            guard !FileManager.default.fileExists(atPath: file.path) else { continue }
            writePreference("ComposeWhileTyping", "true", module: module, userDirectory: userDirectory)
        }
    }
}
