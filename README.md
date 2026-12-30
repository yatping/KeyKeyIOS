<div align="center">
  <img src="App/Assets.xcassets/AppIcon.appiconset/icon-1024.png" alt="KeyKeyIOS icon" width="108" height="108" />
  <h1>KeyKeyIOS</h1>
  <p>
    <strong>The KeyKey input method as an iOS keyboard, with swipe typing.</strong><br />
    粵語優先的繁體中文 iOS 鍵盤：智慧粵語、速成、倉頡、五筆畫、漢語拼音、注音，支援滑行輸入，完全離線。
  </p>
</div>

KeyKeyIOS is a community port of [**KeyKeyMac**](https://github.com/keithligh/KeyKeyMac) by Keith Li to iPhone and iPad.
It runs the same pure-Rust engine, the same lexicon and the same [**NewYale (新耶魯)**](https://github.com/keithligh/NewYale)
Cantonese table, compiled **unmodified** from a pinned upstream commit, behind a native UIKit keyboard.

<p align="center"><img src="docs/images/keyboard-cantonese.png" alt="Typing nei in Smart Cantonese" width="300" /></p>

> **Credit.** The typing engine, the lexicon and the NewYale table are the work of **Keith Li** and the KeyKeyWin
> contributors (MIT). This repository adds the iOS keyboard, the app around it and the swipe-typing library.
> It is an independent port and is not affiliated with or endorsed by the upstream projects.
> See [Credits](#credits) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Features

- **Smart Cantonese (智慧粵語)**: type `neihou`, get `你好`. Continuous sentence input in the spelling you already use
  (Yale, Sidney Lau, HK government style, lazy sounds), no tone numbers.
- **Eleven Chinese modes** from the upstream engine: Smart Cantonese, NewYale, RelaxHK, Quick 3 / 5, Cangjie 3 / 5,
  5-Stroke, Hanyu Pinyin, Smart and Traditional Phonetic (注音), each with a layout made for it
  (radical-labelled keys for Cangjie and Quick, stroke keys, 大千 Zhuyin).
- **Swipe typing** in Cantonese (one swipe per syllable, fed into the engine) and in English, with alternative
  readings one tap away. The decoder is a standalone library: [SwipeTypeKit](Packages/SwipeTypeKit).
- **English mode** one key away (`英` / `中`), with auto-capitalisation and double-space full stop.
- **Offline and private.** No networking code anywhere. Full Access is optional and only enables haptics.
- **Learns as you type**: the engine's own frequency learning, stored in the keyboard's sandbox.
- Traditional or Simplified output, light and dark appearance, iPhone and iPad, portrait and landscape.

## Building

Requirements: macOS with Xcode 15 or later, [Rust via rustup](https://rustup.rs), and
[XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
git clone --recurse-submodules <this repository>
cd KeyKeyIOS
make bootstrap        # fetch upstream, build the engine XCFramework, generate the Xcode project
open KeyKeyIOS.xcodeproj
```

Run the **KeyKey** scheme. The *Try It* tab uses the keyboard straight away, without enabling it in Settings.
To use it system-wide: Settings → General → Keyboard → Keyboards → Add New Keyboard → KeyKey.

To build under your own Apple Developer account, create `Config/Local.xcconfig` (git-ignored):

```
DEVELOPMENT_TEAM = ABCDE12345
KEYKEY_BUNDLE_ID = com.example.keykey
```

The extension's bundle identifier and the App Group are derived from `KEYKEY_BUNDLE_ID`.
See [docs/RELEASING.md](docs/RELEASING.md) for the App Store checklist.

Run `make` to list every task (`make test`, `make lint`, `make memory`, …).

## How it fits together

```
Vendor/KeyKeyMac/          upstream, pinned git submodule (engine source, lexicon, tables)
Engine/                    20-line Rust crate that compiles the upstream engine for iOS, unmodified
Packages/
  SwipeTypeKit/            standalone swipe-typing library (no dependency on anything else here)
  KeyKeyCore/
    KeyKeyCore             Swift wrapper over the engine's C interface, mode catalogue, settings
    KeyKeyKeyboard         layouts, typing logic, UIKit views
Keyboard/                  the keyboard extension (a thin shell) and the engine data it ships
App/                       the container app: setup guide, practice field, settings, credits
```

More detail, including the memory budget that shapes the design, is in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Status

Version 0.1. The engine wrapper, typing logic and swipe decoder are covered by unit tests against the real
lexicon, and the keyboard is exercised with real touches in the simulator. It has **not yet been tested on
physical devices**, which is where keyboard-extension memory limits apply. Known gaps:

- Upstream's *Mixed* mode is left out: it needs about 75 MB, more than a keyboard extension is allowed.
- Cangjie 5 and 5-Stroke need 43–47 MB and may be too heavy for older devices; Settings shows each mode's cost.
- Not yet ported from the desktop: custom `.cin` import, the user phrase editor, symbol picker, per-mode options.
- No emoji page (use the system emoji keyboard via 🌐), no long-press accents, no space-bar cursor drag.
- Swipe typing is single-syllable in Cantonese, and the English vocabulary is the 10,000 most common words.

## Credits

| | |
|---|---|
| **[KeyKeyMac](https://github.com/keithligh/KeyKeyMac)** | Engine (`EngineRust`), `KeyKeyLexicon.klm`, bundled tables. © 2026 KeyKeyWin Contributors, created by Keith Li. MIT. |
| **[NewYale 新耶魯](https://github.com/keithligh/NewYale)** | The Cantonese romanisation table. © 2026 Keith Li. MIT. |
| Upstream data sources | OpenVanilla, Rime Cantonese (CanCLID), YuetYam, Cangjie5, McBopomofo, OpenCC and others: see upstream's [notices](https://github.com/keithligh/KeyKeyMac/blob/main/THIRD_PARTY_NOTICES.md), bundled in the app. |
| Google Books Ngram | English swipe vocabulary, via [orgtre/google-books-ngram-frequency](https://github.com/orgtre/google-books-ngram-frequency). CC BY 3.0. |

Pinned upstream commit: [`6a9294e1a3b1`](https://github.com/keithligh/KeyKeyMac/tree/6a9294e1a3b14c462823969d1a327982d83824f2).

If you like the way it types, the credit belongs upstream: please star
[KeyKeyMac](https://github.com/keithligh/KeyKeyMac) and [NewYale](https://github.com/keithligh/NewYale).

## Contributing

Issues and pull requests are welcome: see [CONTRIBUTING.md](CONTRIBUTING.md). Improvements to the engine,
the lexicon or the NewYale table belong in the upstream repositories.

## Licence

[MIT](LICENSE). Third-party components keep their own licences: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
