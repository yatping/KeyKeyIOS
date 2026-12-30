import SwiftUI

@main
struct KeyKeyApp: App {
    enum Tab: String { case setup, practice, settings, about }

    /// `-initialTab practice` on the command line opens a specific tab (used for
    /// screenshots and UI automation).
    @State private var tab = Tab(rawValue: UserDefaults.standard.string(forKey: "initialTab") ?? "") ?? .setup

    var body: some Scene {
        WindowGroup {
            TabView(selection: $tab) {
                SetupView()
                    .tabItem { Label(Loc.pick("開始", "Get Started"), systemImage: "keyboard") }
                    .tag(Tab.setup)
                PracticeView()
                    .tabItem { Label(Loc.pick("試打", "Try It"), systemImage: "character.cursor.ibeam") }
                    .tag(Tab.practice)
                SettingsView()
                    .tabItem { Label(Loc.pick("設定", "Settings"), systemImage: "gearshape") }
                    .tag(Tab.settings)
                AboutView()
                    .tabItem { Label(Loc.pick("關於", "About"), systemImage: "info.circle") }
                    .tag(Tab.about)
            }
        }
    }
}

/// Two-language strings, picked the same way upstream KeyKey does (`ui_loc.pick`).
enum Loc {
    static let prefersChinese: Bool = {
        let language = Locale.preferredLanguages.first ?? "zh-Hant"
        return language.hasPrefix("zh") || language.hasPrefix("yue")
    }()

    static func pick(_ chinese: String, _ english: String) -> String {
        prefersChinese ? chinese : english
    }
}
