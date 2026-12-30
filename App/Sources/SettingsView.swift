import KeyKeyCore
import SwiftUI

/// Options shared with the keyboard through the App Group.
struct SettingsView: View {
    @State private var settings = KeyboardSettings.load()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(settings.enabledModes) { mode in
                        ModeRow(mode: mode)
                    }
                    .onMove { settings.enabledModeIDs.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { offsets in
                        guard settings.enabledModeIDs.count - offsets.count >= 1 else { return }
                        settings.enabledModeIDs.remove(atOffsets: offsets)
                    }
                } header: {
                    Text(Loc.pick("已啟用的輸入法", "Enabled input methods"))
                } footer: {
                    Text(Loc.pick(
                        "拖動可以排次序。英文模式永遠可用，撳鍵盤上的「英／中」即可切換。",
                        "Drag to reorder. English is always available: tap 英 / 中 on the keyboard to switch."
                    ))
                }

                let available = InputMode.chinese.filter { !settings.enabledModeIDs.contains($0.id) }
                if !available.isEmpty {
                    Section {
                        ForEach(available) { mode in
                            Button {
                                settings.enabledModeIDs.append(mode.id)
                            } label: {
                                HStack {
                                    Image(systemName: "plus.circle.fill").foregroundStyle(.green)
                                    ModeRow(mode: mode)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Text(Loc.pick("更多輸入法", "More input methods"))
                    } footer: {
                        Text(Loc.pick(
                            "右邊數字係引擎載入該輸入法所需的大約記憶體。iOS 對鍵盤的記憶體限制好嚴格，舊機建議避開較大的碼表。",
                            "The figure is the approximate memory the engine needs for that method. iOS gives keyboards a strict memory budget; on older devices prefer the lighter tables."
                        ))
                    }
                }

                Section(Loc.pick("滑行輸入", "Swipe typing")) {
                    Toggle(Loc.pick("滑行輸入", "Swipe to type"), isOn: $settings.swipeEnabled)
                }

                Section(Loc.pick("打字", "Typing")) {
                    Toggle(
                        Loc.pick("喺文字欄內顯示組字", "Show composition in the text field"),
                        isOn: $settings.inlineComposition
                    )
                    Toggle(Loc.pick("聯想下一個字", "Suggest the next character"), isOn: $settings.nextCharacterSuggestions)
                    Toggle(Loc.pick("輸出簡體字", "Output Simplified Chinese"), isOn: $settings.simplifiedOutput)
                    Toggle(
                        Loc.pick("英文句首自動大楷", "Auto-capitalise English sentences"),
                        isOn: $settings.autoCapitalization
                    )
                    Toggle(
                        Loc.pick("連撳兩下空白鍵輸入句號", "Double-space for a full stop"),
                        isOn: $settings.doubleSpacePeriod
                    )
                }

                Section {
                    Toggle(Loc.pick("按鍵放大預覽", "Key previews"), isOn: $settings.keyPopupsEnabled)
                    Toggle(Loc.pick("按鍵聲", "Key clicks"), isOn: $settings.clicksEnabled)
                    Toggle(Loc.pick("震動回饋", "Haptic feedback"), isOn: $settings.hapticsEnabled)
                } header: {
                    Text(Loc.pick("回饋", "Feedback"))
                } footer: {
                    Text(Loc.pick("震動回饋需要開啟「允許完全取用」。", "Haptic feedback requires “Allow Full Access”."))
                }
            }
            .navigationTitle(Loc.pick("設定", "Settings"))
            .toolbar { EditButton() }
        }
        .onChange(of: settings) { $0.save() }
    }
}

private struct ModeRow: View {
    let mode: InputMode

    var body: some View {
        HStack(spacing: 12) {
            Text(mode.badge)
                .font(.headline)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.accentColor.opacity(0.15)))
            VStack(alignment: .leading, spacing: 1) {
                Text(mode.traditionalName)
                Text(mode.englishName).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text("~\(mode.memoryMB) MB")
                .font(.caption.monospacedDigit())
                .foregroundStyle(mode.memoryMB >= 40 ? Color.orange : Color.secondary)
        }
        .contentShape(Rectangle())
    }
}
