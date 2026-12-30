import Foundation

/// Identifiers shared by the app and its keyboard extension.
public enum KeyKeyEnvironment {
    /// The App Group, read from the `KeyKeyAppGroup` Info.plist key so forks can change
    /// it in one place (`Config/Base.xcconfig`).
    public static var appGroup: String? {
        let value = Bundle.main.object(forInfoDictionaryKey: "KeyKeyAppGroup") as? String
        return value.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Settings written by the app and read by the keyboard.
    ///
    /// Falls back to the process's own defaults when the App Group is unavailable
    /// (unsigned builds, tests), so everything still works with default values.
    public static var sharedDefaults: UserDefaults {
        appGroup.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    /// The bundle that contains the engine data (`Databases/`, `DataTables/`,
    /// `Lexicons/`). The data ships once, inside the keyboard extension, and the app
    /// reads it from there.
    public static func engineDataDirectory(in bundle: Bundle = .main) -> URL? {
        var candidates: [URL] = []
        if let resources = bundle.resourceURL {
            candidates.append(resources)
        }
        if let plugins = bundle.builtInPlugInsURL,
           let items = try? FileManager.default.contentsOfDirectory(at: plugins, includingPropertiesForKeys: nil) {
            candidates.append(contentsOf: items.filter { $0.pathExtension == "appex" })
        }
        return candidates.first {
            FileManager.default.fileExists(atPath: $0.appendingPathComponent("Databases/KeyKeyLexicon.klm").path)
        }
    }

    /// Where the engine keeps preferences and learned phrases for this process.
    ///
    /// Always the process's own container: it is writable with or without Full Access,
    /// so learning works out of the box and nothing typed leaves the keyboard's sandbox.
    public static var engineUserDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("KeyKey", isDirectory: true)
    }
}

/// User-facing options. Stored in the App Group so the app's settings screen and the
/// keyboard see the same values.
public struct KeyboardSettings: Equatable, Sendable {
    /// Chinese modes shown on the switcher, in order.
    public var enabledModeIDs: [String] = InputMode.defaultEnabledIDs
    public var swipeEnabled = true
    public var hapticsEnabled = true
    public var clicksEnabled = true
    public var keyPopupsEnabled = true
    /// Show the composition inside the text field (marked text) rather than only in
    /// the candidate bar. Some apps handle marked text badly; this is the escape hatch.
    public var inlineComposition = true
    public var simplifiedOutput = false
    /// Offer likely next characters after each committed one.
    public var nextCharacterSuggestions = true
    public var autoCapitalization = true
    public var doubleSpacePeriod = true

    public init() {}

    private enum Key {
        static let enabledModes = "enabledModeIDs"
        static let swipe = "swipeEnabled"
        static let haptics = "hapticsEnabled"
        static let clicks = "clicksEnabled"
        static let popups = "keyPopupsEnabled"
        static let inline = "inlineComposition"
        static let simplified = "simplifiedOutput"
        static let suggestions = "nextCharacterSuggestions"
        static let autoCapitalization = "autoCapitalization"
        static let doubleSpacePeriod = "doubleSpacePeriod"
    }

    public static func load(from defaults: UserDefaults = KeyKeyEnvironment.sharedDefaults) -> KeyboardSettings {
        var settings = KeyboardSettings()
        if let ids = defaults.stringArray(forKey: Key.enabledModes) {
            let known = ids.filter { InputMode.mode(id: $0) != nil && $0 != InputMode.englishID }
            if !known.isEmpty {
                settings.enabledModeIDs = known
            }
        }
        func flag(_ key: String, _ fallback: Bool) -> Bool {
            defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key)
        }
        settings.swipeEnabled = flag(Key.swipe, settings.swipeEnabled)
        settings.hapticsEnabled = flag(Key.haptics, settings.hapticsEnabled)
        settings.clicksEnabled = flag(Key.clicks, settings.clicksEnabled)
        settings.keyPopupsEnabled = flag(Key.popups, settings.keyPopupsEnabled)
        settings.inlineComposition = flag(Key.inline, settings.inlineComposition)
        settings.simplifiedOutput = flag(Key.simplified, settings.simplifiedOutput)
        settings.nextCharacterSuggestions = flag(Key.suggestions, settings.nextCharacterSuggestions)
        settings.autoCapitalization = flag(Key.autoCapitalization, settings.autoCapitalization)
        settings.doubleSpacePeriod = flag(Key.doubleSpacePeriod, settings.doubleSpacePeriod)
        return settings
    }

    public func save(to defaults: UserDefaults = KeyKeyEnvironment.sharedDefaults) {
        defaults.set(enabledModeIDs, forKey: Key.enabledModes)
        defaults.set(swipeEnabled, forKey: Key.swipe)
        defaults.set(hapticsEnabled, forKey: Key.haptics)
        defaults.set(clicksEnabled, forKey: Key.clicks)
        defaults.set(keyPopupsEnabled, forKey: Key.popups)
        defaults.set(inlineComposition, forKey: Key.inline)
        defaults.set(simplifiedOutput, forKey: Key.simplified)
        defaults.set(nextCharacterSuggestions, forKey: Key.suggestions)
        defaults.set(autoCapitalization, forKey: Key.autoCapitalization)
        defaults.set(doubleSpacePeriod, forKey: Key.doubleSpacePeriod)
    }

    /// The enabled Chinese modes, resolved against the catalogue.
    public var enabledModes: [InputMode] {
        let modes = enabledModeIDs.compactMap(InputMode.mode(id:))
        return modes.isEmpty ? [InputMode.chinese[0]] : modes
    }
}
