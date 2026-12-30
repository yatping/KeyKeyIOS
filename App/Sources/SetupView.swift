import SwiftUI
import UIKit

/// Walks the user through enabling the keyboard, and shows whether it is enabled.
struct SetupView: View {
    @State private var isEnabled = SetupView.keyboardIsEnabled()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        Image(systemName: isEnabled ? "checkmark.circle.fill" : "exclamationmark.circle")
                            .font(.largeTitle)
                            .foregroundStyle(isEnabled ? Color.green : Color.orange)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(isEnabled
                                ? Loc.pick("KeyKey 鍵盤已啟用", "KeyKey keyboard is enabled")
                                : Loc.pick("尚未啟用 KeyKey 鍵盤", "KeyKey keyboard is not enabled yet"))
                                .font(.headline)
                            Text(isEnabled
                                ? Loc.pick(
                                    "打字時長按或輕按 🌐 即可切換到 KeyKey。",
                                    "While typing, tap or hold 🌐 to switch to KeyKey."
                                )
                                : Loc.pick("跟住以下步驟，一分鐘搞掂。", "Follow the steps below. It takes a minute."))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 6)
                }

                Section(Loc.pick("啟用步驟", "How to enable")) {
                    step(
                        1,
                        Loc.pick("開啟「設定」", "Open Settings"),
                        Loc.pick("撳下面個掣，直接去到 KeyKey 的設定頁。", "Use the button below to jump to KeyKey's page.")
                    )
                    step(
                        2,
                        Loc.pick("揀「鍵盤」", "Choose Keyboards"),
                        Loc.pick("開啟「KeyKey」。", "Turn on KeyKey.")
                    )
                    step(
                        3,
                        Loc.pick("開始打字", "Start typing"),
                        Loc.pick("喺任何 App 長按 🌐，揀「KeyKey」。", "In any app, hold 🌐 and choose KeyKey.")
                    )
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Label(Loc.pick("開啟設定", "Open Settings"), systemImage: "arrow.up.forward.app")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
                }

                Section {
                    Label {
                        Text(Loc.pick(
                            "KeyKey 完全離線運作，冇任何網絡程式碼。你打的字同學習到的詞語只會留喺呢部機。",
                            "KeyKey works entirely offline and contains no networking code. What you type and what it learns stay on this device."
                        ))
                    } icon: {
                        Image(systemName: "lock.shield")
                    }
                    Label {
                        Text(Loc.pick(
                            "「允許完全取用」並非必要。只有撳掣震動回饋先需要開啟（iOS 的限制）。",
                            "“Allow Full Access” is optional. It is only needed for haptic feedback (an iOS restriction)."
                        ))
                    } icon: {
                        Image(systemName: "hand.raised")
                    }
                } header: {
                    Text(Loc.pick("私隱", "Privacy"))
                }
                .font(.subheadline)
            }
            .navigationTitle("KeyKey")
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                isEnabled = SetupView.keyboardIsEnabled()
            }
        }
    }

    private func step(_ number: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.accentColor))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium))
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    /// Enabled keyboards are listed by bundle identifier in the user's defaults.
    static func keyboardIsEnabled() -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier,
              let keyboards = UserDefaults.standard.object(forKey: "AppleKeyboards") as? [String]
        else { return false }
        return keyboards.contains { $0.hasPrefix(bundleID + ".") }
    }
}
