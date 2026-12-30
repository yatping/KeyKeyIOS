import CoreGraphics
import Foundation
import KeyKeyCore
import SwipeTypeKit

/// One entry of the bar above the keys.
public enum BarItem: Equatable, Sendable {
    /// The composition, shown here when it is not drawn inline in the text field.
    case reading(String)
    /// Another interpretation of the last swipe.
    case swipeAlternative(String)
    /// An engine candidate; `index` addresses ``EngineSnapshot/candidates``.
    case candidate(String, index: Int)
    /// A mode chip, shown while nothing is being composed.
    case mode(InputMode, isCurrent: Bool)
    /// A notice, such as an engine start-up failure.
    case message(String)
}

/// The keyboard's behaviour, free of any view code.
///
/// It turns key presses and swipes into engine calls and text edits, and publishes the
/// two things the views draw: ``layout`` and ``barItems``.
public final class KeyboardController {
    public struct Change: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) {
            self.rawValue = rawValue
        }

        public static let layout = Change(rawValue: 1)
        public static let bar = Change(rawValue: 2)
    }

    public enum Feedback: Sendable { case key, function, rejected }

    public weak var document: TextDocument?
    public var onChange: ((Change) -> Void)?
    public var onFeedback: ((Feedback) -> Void)?
    public var onNextKeyboard: (() -> Void)?

    public private(set) var settings: KeyboardSettings
    public private(set) var mode: InputMode
    public private(set) var layoutContext: LayoutContext
    public private(set) var layout: KeyboardLayout
    public private(set) var barItems: [BarItem] = []
    /// Why the Chinese engine is unavailable, if it failed to start.
    public private(set) var engineError: String?

    /// The engine, started on first use when the keyboard was created with
    /// `startsEngineLater`.
    private var engine: KeyKeyEngine? {
        startEngineIfNeeded(announce: true)
        return loadedEngine
    }

    private var loadedEngine: KeyKeyEngine?
    private var engineStarted = false
    private let dataDirectory: URL?
    private let userDirectory: URL
    private let state: UserDefaults
    private let swipe: SwipeService

    private var lastChineseModeID: String
    private var markedText = ""
    private var snapshot = EngineSnapshot()
    private var lastSwipe: SwipeRecord?
    /// A swiped English word is followed by a space only when another word follows.
    private var owesSpaceAfterSwipe = false
    private var shiftTapTime: TimeInterval = 0

    private struct SwipeRecord {
        var vocabulary: InputMode.SwipeVocabulary
        /// What was typed for the chosen interpretation (an English word as inserted,
        /// or a Cantonese code as sent to the engine).
        var applied: String
        var alternatives: [String]
        /// What was put in front of it: a syllable separator (Cantonese) or a space (English).
        var separator = ""
    }

    /// The keystrokes that make up the engine's current composition, kept in step with
    /// it so Backspace can tell where the last syllable starts. `nil` when that is no
    /// longer known (after a candidate was picked from the middle of a composition).
    private var reading: String? = ""
    private lazy var segmenter: SyllableSegmenter? = swipe.vocabularyURL(for: .cantonese).map(SyllableSegmenter.init)

    /// Keeps the engine from joining the letters of two syllables.
    private static let syllableSeparator = "'"

    private enum StateKey {
        static let mode = "keyboard.currentModeID"
        static let lastChinese = "keyboard.lastChineseModeID"
    }

    /// - Parameters:
    ///   - dataDirectory: Folder with `Databases/`, `DataTables/` and `Lexicons/`.
    ///     `nil` runs the keyboard in English only.
    ///   - lexiconDirectory: Folder with the swipe vocabularies. Defaults to
    ///     `Lexicons/` inside `dataDirectory`.
    ///   - userDirectory: Writable folder for the engine.
    ///   - settings: Options from the app.
    ///   - state: Where the keyboard remembers its own state (the current mode).
    ///   - startsEngineLater: Leaves loading the Chinese engine, which takes a noticeable
    ///     moment, to ``startEngineIfNeeded()`` or the first key press. A keyboard
    ///     extension uses this to get its keys on screen first.
    public init(
        dataDirectory: URL?,
        lexiconDirectory: URL? = nil,
        userDirectory: URL = KeyKeyEnvironment.engineUserDirectory,
        settings: KeyboardSettings = .load(),
        state: UserDefaults = .standard,
        startsEngineLater: Bool = false
    ) {
        self.dataDirectory = dataDirectory
        self.userDirectory = userDirectory
        self.settings = settings
        self.state = state
        swipe = SwipeService(
            lexiconDirectory: lexiconDirectory ?? dataDirectory?.appendingPathComponent("Lexicons")
        )

        let enabled = settings.enabledModes
        let lastChinese = state.string(forKey: StateKey.lastChinese)
            .flatMap { id in enabled.first { $0.id == id } } ?? enabled[0]
        lastChineseModeID = lastChinese.id
        mode = state.string(forKey: StateKey.mode) == InputMode.englishID ? .english : lastChinese
        layoutContext = LayoutContext(mode: mode)
        layout = KeyboardLayouts.make(layoutContext)

        if !startsEngineLater {
            startEngineIfNeeded(announce: false)
        }
        refreshBar()
    }

    /// Loads the Chinese engine if that was left for later. Does nothing otherwise.
    public func startEngineIfNeeded() {
        startEngineIfNeeded(announce: true)
    }

    private func startEngineIfNeeded(announce: Bool) {
        guard !engineStarted else { return }
        engineStarted = true
        startEngine()
        if announce, engineError != nil {
            refreshBar()
            onChange?([.bar])
        }
    }

    // MARK: Lifecycle

    private func startEngine() {
        guard let dataDirectory else {
            engineError = "Chinese input data is missing from this build."
            return
        }
        do {
            let engine = try KeyKeyEngine(dataDirectory: dataDirectory, userDirectory: userDirectory)
            loadedEngine = engine
            engineError = nil
            engine.suggestsFollowingCharacters = settings.nextCharacterSuggestions
            if !mode.isEnglish {
                try engine.switchInputMethod(to: mode.id)
            }
            if engine.isSimplifiedOutput != settings.simplifiedOutput {
                engine.isSimplifiedOutput = settings.simplifiedOutput
            }
        } catch {
            engineError = error.localizedDescription
        }
    }

    /// Re-reads the app's settings. Call when the keyboard appears.
    public func reloadSettings(_ newSettings: KeyboardSettings = .load()) {
        guard newSettings != settings else { return }
        settings = newSettings
        if let engine, engine.suggestsFollowingCharacters != settings.nextCharacterSuggestions {
            finishComposition()
            engine.suggestsFollowingCharacters = settings.nextCharacterSuggestions
        }
        if let engine, engine.isSimplifiedOutput != settings.simplifiedOutput {
            engine.isSimplifiedOutput = settings.simplifiedOutput
        }
        if !mode.isEnglish, !settings.enabledModes.contains(mode) {
            select(mode: settings.enabledModes[0])
        } else {
            refreshBar()
            onChange?([.layout, .bar])
        }
    }

    /// Updates the parts of the layout that depend on the host text field.
    public func configure(showsGlobe: Bool, returnLabel: String, returnIsPrimary: Bool) {
        var context = layoutContext
        context.showsGlobe = showsGlobe
        context.returnLabel = returnLabel
        context.returnIsPrimary = returnIsPrimary
        setContext(context)
    }

    /// The host reported a text or selection change.
    ///
    /// - Parameter compositionIntact: `false` when the composition is no longer where
    ///   the keyboard left it (the user tapped elsewhere, the app cleared the field).
    ///   Whatever was being composed is then abandoned.
    public func documentDidChange(compositionIntact: Bool = false) {
        guard !compositionIntact,
              loadedEngine?.isComposing == true || !markedText.isEmpty || snapshot.candidatesVisible
        else {
            updateAutoCapitalization()
            return
        }
        engine?.reset()
        markedText = ""
        snapshot = EngineSnapshot()
        reading = ""
        clearSwipe()
        refreshBar()
        onChange?(.bar)
    }

    /// Finishes the composition, leaving its text in the document. Call when the
    /// keyboard is about to disappear.
    public func finishComposition() {
        guard let engine else { return }
        guard engine.isComposing else {
            if snapshot.candidatesVisible {
                // Next-character suggestions belong to the text field that is going away.
                engine.dismissSuggestions()
                snapshot = EngineSnapshot()
                reading = ""
                refreshBar()
                onChange?(.bar)
            }
            return
        }
        let residue = engine.finishComposition()
        commitToDocument(residue)
        snapshot = EngineSnapshot()
        reading = ""
        clearSwipe()
        refreshBar()
        onChange?(.bar)
    }

    /// Frees what can be rebuilt. Call on a memory warning.
    public func handleMemoryWarning() {
        swipe.trim(keeping: mode.swipe)
        if let engine, !engine.isComposing {
            engine.trimMemory()
        }
    }

    // MARK: Keys

    public func press(_ action: KeyAction) {
        switch action {
        case let .input(text): input(text)
        case let .commit(text): commit(text)
        case .backspace: backspace()
        case .space: space()
        case .enter: enter()
        case .shift: shift()
        case let .page(page): show(page: page)
        case .nextKeyboard: onNextKeyboard?()
        case .toggleLanguage: toggleLanguage()
        }
    }

    private func input(_ text: String) {
        onFeedback?(.key)
        let followsSwipedSyllable = lastSwipe?.vocabulary == .cantonese
        clearSwipe(keepSpaceDebt: true)
        if mode.isEnglish || engine == nil {
            payOwedSpace()
            document?.insert(text)
        } else if let engine, let code = text.unicodeScalars.first, code.isASCII {
            let modifiers: EngineModifiers = switch layoutContext.shift {
            case .off: []
            case .on: .shift
            case .locked: .capsLock
            }
            var followedSeparator = false
            if followsSwipedSyllable, engine.isComposing, code.properties.isAlphabetic {
                // A swiped syllable is complete: letters tapped after it start the next one.
                _ = engine.type(Self.syllableSeparator)
                followedSeparator = true
            }
            let result = engine.handle(keyCode: code.value, modifiers: modifiers)
            if result.handled, engine.isComposing {
                reading?.append((followedSeparator ? Self.syllableSeparator : "") + text)
            }
            apply(result, fallback: text)
        }
        if layoutContext.shift == .on {
            setShift(.off)
        }
    }

    private func commit(_ text: String) {
        onFeedback?(.key)
        clearSwipe()
        if let engine, !mode.isEnglish {
            apply(engine.commit(text), fallback: text)
        } else {
            document?.insert(text)
        }
        if layoutContext.page != .letters, text == "'" {
            show(page: .letters)
        }
        updateAutoCapitalization()
    }

    private func backspace() {
        onFeedback?(.function)
        if let record = lastSwipe, record.vocabulary == .english {
            // Backspace right after a swipe takes the whole word back, like iOS.
            // …including the space that was put in front of it.
            deleteBackward(count: record.applied.count + record.separator.count)
            clearSwipe()
            updateAutoCapitalization()
            return
        }
        clearSwipe()
        if let engine, !mode.isEnglish {
            // The engine drops one keystroke, which would respell the last character
            // (你 "nei" turning into 呢 "ne"). In the romanised modes, take the whole
            // last syllable instead, so the characters before it stay as they were.
            var presses = 1
            if mode.swipe == .cantonese, let reading, let segmenter {
                presses = max(segmenter.lengthOfLastUnit(in: reading), 1)
            }
            var result = engine.handle(.backspace)
            var done = 1
            while done < presses, result.handled, engine.isComposing {
                result = engine.handle(.backspace)
                done += 1
            }
            reading = reading.map { String($0.dropLast(done)) }
            if result.handled {
                apply(result, fallback: "")
                return
            }
            snapshot = EngineSnapshot()
            reading = ""
            refreshBar()
            onChange?(.bar)
        }
        document?.deleteBackward()
        updateAutoCapitalization()
    }

    private func space() {
        onFeedback?(.function)
        clearSwipe()
        if let engine, !mode.isEnglish {
            apply(engine.handle(.space), fallback: " ")
            return
        }
        if settings.doubleSpacePeriod, let context = document?.contextBeforeInput,
           context.hasSuffix(" "), let previous = context.dropLast().last,
           previous.isLetter || previous.isNumber {
            document?.deleteBackward()
            document?.insert(". ")
        } else {
            document?.insert(" ")
        }
        updateAutoCapitalization()
    }

    private func enter() {
        onFeedback?(.function)
        clearSwipe()
        if let engine, !mode.isEnglish {
            apply(engine.handle(.enter), fallback: "\n")
        } else {
            document?.insert("\n")
        }
        updateAutoCapitalization()
    }

    private func shift() {
        onFeedback?(.function)
        let now = Date.timeIntervalSinceReferenceDate
        defer { shiftTapTime = now }
        switch layoutContext.shift {
        case .off: setShift(.on)
        case .on: setShift(now - shiftTapTime < 0.35 ? .locked : .off)
        case .locked: setShift(.off)
        }
    }

    private func show(page: KeyboardPage) {
        onFeedback?(.function)
        var context = layoutContext
        context.page = page
        setContext(context)
    }

    // MARK: Modes

    public func toggleLanguage() {
        onFeedback?(.function)
        if mode.isEnglish {
            select(mode: InputMode.mode(id: lastChineseModeID) ?? settings.enabledModes[0])
        } else {
            select(mode: .english)
        }
    }

    public func select(mode newMode: InputMode) {
        guard newMode != mode else { return }
        finishComposition()
        clearSwipe()
        if !newMode.isEnglish {
            if engine == nil {
                startEngine()
            }
            do {
                try engine?.switchInputMethod(to: newMode.id)
                engineError = engine == nil ? engineError : nil
            } catch {
                engineError = error.localizedDescription
            }
            lastChineseModeID = newMode.id
            state.set(newMode.id, forKey: StateKey.lastChinese)
        }
        mode = newMode
        state.set(newMode.id, forKey: StateKey.mode)
        snapshot = EngineSnapshot()
        reading = ""

        var context = layoutContext
        context.mode = newMode
        context.page = .letters
        context.shift = .off
        layoutContext = context
        layout = KeyboardLayouts.make(context)
        updateAutoCapitalization(notify: false)
        refreshBar()
        onChange?([.layout, .bar])
    }

    // MARK: Candidate bar

    public func select(_ item: BarItem) {
        switch item {
        case let .candidate(_, index):
            guard let engine else { return }
            onFeedback?(.key)
            clearSwipe()
            let result = engine.selectCandidate(at: index)
            if engine.isComposing {
                reading = nil // part of the composition was committed; what is left is unknown
            }
            apply(result, fallback: "")
        case let .swipeAlternative(text):
            onFeedback?(.key)
            replaceSwipe(with: text)
        case let .mode(mode, _):
            onFeedback?(.function)
            select(mode: mode)
        case .reading, .message:
            break
        }
    }

    private func refreshBar() {
        var items: [BarItem] = []
        if let record = lastSwipe {
            items += record.alternatives.map(BarItem.swipeAlternative)
        }
        let composing = snapshot.composingText
        if !composing.isEmpty, !settings.inlineComposition {
            items.insert(.reading(composing), at: 0)
        }
        if snapshot.candidatesVisible {
            items += snapshot.candidates.enumerated().map { .candidate($1, index: $0) }
        }
        if items.isEmpty {
            if let engineError, !mode.isEnglish {
                items.append(.message(engineError))
            }
            items += (settings.enabledModes + [.english]).map { .mode($0, isCurrent: $0 == mode) }
        }
        barItems = items
    }

    // MARK: Swipe

    /// Text currently shown as the inline composition.
    public var compositionInDocument: String {
        markedText
    }

    /// Whether a swipe across the letter keys means anything right now.
    public var acceptsSwipes: Bool {
        settings.swipeEnabled && layoutContext.page == .letters && mode.swipe != .none
            && (mode.isEnglish || loadedEngine != nil || !engineStarted)
    }

    /// Warms up the vocabulary for the current mode.
    public func prepareSwipe(layout swipeLayout: SwipeKeyboardLayout) {
        guard acceptsSwipes else { return }
        swipe.prepare(mode.swipe, layout: swipeLayout)
    }

    /// Loads the current mode's vocabulary on the calling thread (tests).
    func prepareSwipeSynchronously(layout swipeLayout: SwipeKeyboardLayout) {
        swipe.prepareSynchronously(mode.swipe, layout: swipeLayout)
    }

    /// Resolves a finished swipe and types the best interpretation.
    public func swipe(path: [CGPoint], layout swipeLayout: SwipeKeyboardLayout) {
        guard acceptsSwipes else { return }
        let results = swipe.decode(path, vocabulary: mode.swipe, layout: swipeLayout, limit: 5)
        guard let best = results.first else {
            onFeedback?(.rejected)
            return
        }
        onFeedback?(.key)
        let previous = lastSwipe
        clearSwipe(keepSpaceDebt: true)
        let alternatives = results.dropFirst().map(\.word)
        if mode.isEnglish {
            let space = previous != nil || owesSpaceAfterSwipe || needsSpaceBeforeWord ? " " : ""
            let word = cased(best.word)
            document?.insert(space + word)
            lastSwipe = SwipeRecord(
                vocabulary: .english, applied: word, alternatives: alternatives.map(cased), separator: space
            )
            owesSpaceAfterSwipe = true
            if layoutContext.shift == .on {
                setShift(.off)
            }
            refreshBar()
            onChange?(.bar)
        } else if let engine {
            // Without a separator the engine would re-split the letters across the
            // syllable boundary ("ngo" + "ng" read as "ngong") and change earlier words.
            let separator = engine.isComposing ? Self.syllableSeparator : ""
            let result = engine.type(separator + best.word)
            reading?.append(separator + best.word)
            lastSwipe = SwipeRecord(
                vocabulary: .cantonese,
                applied: best.word,
                alternatives: Array(alternatives),
                separator: separator
            )
            apply(result, fallback: "")
        }
    }

    private func replaceSwipe(with text: String) {
        guard var record = lastSwipe else { return }
        let alternatives = record.alternatives.map { $0 == text ? record.applied : $0 }
        switch record.vocabulary {
        case .english:
            deleteBackward(count: record.applied.count)
            document?.insert(text)
        case .cantonese:
            guard let engine else { return }
            for _ in record.applied {
                _ = engine.handle(.backspace)
            }
            reading = reading.map { String($0.dropLast(record.applied.count)) + text }
            // The separator typed before the syllable stays in place.
            record.applied = text
            record.alternatives = alternatives
            lastSwipe = record
            apply(engine.type(text), fallback: "")
            return
        case .none:
            return
        }
        record.applied = text
        record.alternatives = alternatives
        lastSwipe = record
        refreshBar()
        onChange?(.bar)
    }

    private func clearSwipe(keepSpaceDebt: Bool = false) {
        if !keepSpaceDebt {
            owesSpaceAfterSwipe = false
        }
        guard lastSwipe != nil else { return }
        lastSwipe = nil
        refreshBar()
        onChange?(.bar)
    }

    private func payOwedSpace() {
        guard owesSpaceAfterSwipe else { return }
        owesSpaceAfterSwipe = false
        document?.insert(" ")
    }

    private var needsSpaceBeforeWord: Bool {
        guard let last = document?.contextBeforeInput?.last else { return false }
        // Chinese text is not spaced, so a word swiped straight after it needs none.
        return last.isASCII && !(last.isWhitespace || "([{\"'“‘-/".contains(last))
    }

    private func cased(_ word: String) -> String {
        switch layoutContext.shift {
        case .off: word
        case .on: word.prefix(1).uppercased() + word.dropFirst()
        case .locked: word.uppercased()
        }
    }

    // MARK: Applying engine results

    private func apply(_ result: EngineSnapshot, fallback: String) {
        if result.beep {
            onFeedback?(.rejected)
        }
        snapshot = result
        if engine?.isComposing != true {
            reading = ""
        }
        if !result.committedText.isEmpty {
            commitToDocument(result.committedText)
        }
        if !result.handled, !fallback.isEmpty {
            commitToDocument(fallback)
        }
        let composing = settings.inlineComposition ? result.composingText : ""
        if composing != markedText {
            document?.setMarkedText(composing)
            markedText = composing
        }
        refreshBar()
        onChange?(.bar)
    }

    private func commitToDocument(_ text: String) {
        guard !text.isEmpty else { return }
        document?.insert(text) // replaces the marked text, if any
        markedText = ""
    }

    private func deleteBackward(count: Int) {
        for _ in 0 ..< count {
            document?.deleteBackward()
        }
    }

    // MARK: Layout state

    private func setShift(_ shift: ShiftState) {
        var context = layoutContext
        context.shift = shift
        setContext(context)
    }

    private func setContext(_ context: LayoutContext) {
        guard context != layoutContext else { return }
        layoutContext = context
        layout = KeyboardLayouts.make(context)
        onChange?(.layout)
    }

    /// In English, arms Shift at the start of a sentence.
    private func updateAutoCapitalization(notify: Bool = true) {
        guard mode.isEnglish, settings.autoCapitalization, layoutContext.shift != .locked,
              layoutContext.page == .letters, let document, document.capitalizesSentences
        else { return }
        let context = document.contextBeforeInput ?? ""
        let trimmed = context.trimmingCharacters(in: .whitespaces)
        let atSentenceStart = trimmed.isEmpty
            || (context.last?.isWhitespace == true && ".!?\n".contains(trimmed.last ?? " "))
            || context.hasSuffix("\n")
        let wanted: ShiftState = atSentenceStart ? .on : .off
        guard wanted != layoutContext.shift else { return }
        var updated = layoutContext
        updated.shift = wanted
        layoutContext = updated
        layout = KeyboardLayouts.make(updated)
        if notify {
            onChange?(.layout)
        }
    }
}
