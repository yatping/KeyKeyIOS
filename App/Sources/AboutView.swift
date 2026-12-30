import KeyKeyCore
import SwiftUI

struct AboutView: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "–") (\(info?["CFBundleVersion"] as? String ?? "–"))"
    }

    private var sourceURL: URL? {
        (Bundle.main.object(forInfoDictionaryKey: "KeyKeySourceURL") as? String).flatMap {
            $0.isEmpty ? nil : URL(string: $0)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent(Loc.pick("版本", "Version"), value: version)
                    if let sourceURL {
                        Link(destination: sourceURL) {
                            Label(
                                Loc.pick("原始碼", "Source code"),
                                systemImage: "chevron.left.forwardslash.chevron.right"
                            )
                        }
                    }
                }

                Section {
                    Text(Loc.pick(
                        "KeyKeyIOS 係 KeyKey 輸入法的 iOS 社群移植版。輸入法引擎、詞庫同「新耶魯」粵語拼音碼表全部來自 Keith Li 的開源項目，原封不動編譯使用。",
                        "KeyKeyIOS is a community port of the KeyKey input method to iOS. The typing engine, lexicon and the NewYale Cantonese table all come, unmodified, from Keith Li's open-source projects."
                    ))
                    .font(.subheadline)
                    Link(destination: URL(string: "https://github.com/keithligh/KeyKeyMac")!) {
                        credit(
                            "KeyKeyMac",
                            Loc.pick("輸入法引擎及詞庫 · Keith Li · MIT", "Engine and lexicon · Keith Li · MIT")
                        )
                    }
                    Link(destination: URL(string: "https://github.com/keithligh/NewYale")!) {
                        credit(
                            "NewYale 新耶魯",
                            Loc.pick("粵語拼音碼表 · Keith Li · MIT", "Cantonese romanisation table · Keith Li · MIT")
                        )
                    }
                } header: {
                    Text(Loc.pick("鳴謝", "Credits"))
                }

                Section(Loc.pick("授權條款", "Licences")) {
                    document(Loc.pick("KeyKeyIOS 授權條款", "KeyKeyIOS licence"), "LICENSE", nil)
                    document(Loc.pick("第三方聲明", "Third-party notices"), "THIRD_PARTY_NOTICES", "md")
                    document(Loc.pick("KeyKeyMac 授權條款", "KeyKeyMac licence"), "KeyKeyMac-LICENSE", "txt")
                    document(
                        Loc.pick("KeyKeyMac 第三方聲明", "KeyKeyMac third-party notices"),
                        "KeyKeyMac-THIRD_PARTY_NOTICES",
                        "md"
                    )
                }
            }
            .navigationTitle(Loc.pick("關於", "About"))
        }
    }

    private func credit(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func document(_ title: String, _ name: String, _ ext: String?) -> some View {
        NavigationLink(title) {
            ScrollView {
                Text(Self.load(name, ext))
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private static func load(_ name: String, _ ext: String?) -> String {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext),
              let text = try? String(contentsOf: url, encoding: .utf8)
        else { return "Not bundled in this build." }
        return text
    }
}
