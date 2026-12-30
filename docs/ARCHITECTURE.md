# Architecture

## The engine is upstream's, untouched

`Vendor/KeyKeyMac` is a git submodule pinned to one upstream commit. KeyKeyIOS does not fork or patch it.

Upstream gates its Apple platform layer (`macos_ffi.rs`: system SQLite, `mmap`, CoreFoundation) behind
`cfg(target_os = "macos")`. Everything in it exists on iOS too, so `Engine/src/lib.rs` re-declares the module
tree with `#[path]` attributes pointing into the submodule and widens that one gate to all Apple targets.
`Scripts/build-engine.sh` compiles the crate for `aarch64-apple-ios`, the simulator and macOS, and packs the
static libraries with upstream's C header into `KeyKeyEngineFFI.xcframework`.

To move to a newer upstream: `git -C Vendor/KeyKeyMac fetch && git -C Vendor/KeyKeyMac checkout <commit>`,
then `make engine lexicons test`.

## Layers

| Layer | Where | Depends on |
|---|---|---|
| Engine (Rust, C interface) | `Vendor/KeyKeyMac/EngineRust`, `Engine/` | system SQLite |
| `KeyKeyCore` | engine wrapper (`KeyKeyEngine`), wire decoding, `InputMode` catalogue, `KeyboardSettings` | the XCFramework |
| `SwipeTypeKit` | swipe decoder, tap/swipe tracker, trail view | nothing |
| `KeyKeyKeyboard` | layouts, `KeyboardController` (all typing behaviour), UIKit views | the two above |
| `Keyboard` extension | `KeyboardViewController`: wires the above to `UITextDocumentProxy` | `KeyKeyKeyboard` |
| `KeyKey` app | setup guide, practice field, settings, licences | `KeyKeyKeyboard` |

`KeyboardController` contains no view code and talks to the text field through the `TextDocument` protocol.
The same controller therefore runs in three places: the extension (`ProxyDocument`), the app's practice field
(`TextInputDocument`), and unit tests on the Mac (an in-memory document).

## A key press

1. `KeysView` owns every touch on the key area. It resolves the key, shows the popup, and either reports a
   press or, once `SwipeTracker` says the finger is swiping, records the path and draws the trail.
2. `KeyboardController.press` sends the key's ASCII value to the engine (Chinese modes) or inserts it (English).
3. The engine returns a snapshot: text to commit, the composition, and all candidates.
4. The controller applies it: committed text is inserted, the composition becomes marked text (or stays in the
   bar when inline composition is off), candidates go to the bar.

A swipe takes the same route after step 1: the decoded Cantonese syllable is typed into the engine key by key,
so swiped and tapped syllables mix freely in one sentence. In English the decoded word is inserted directly.

## Memory

A keyboard extension is terminated when it exceeds a device-dependent memory limit of a few tens of megabytes.
That limit decides several things here. Figures are from `make memory` (peak footprint, Apple Silicon Mac):

| Mode | Peak | | Mode | Peak |
|---|---|---|---|---|
| Hanyu Pinyin, Phonetic | 2 MB | | Cangjie 3 | 34 MB |
| RelaxHK | 6 MB | | Quick 5 (HK) | 34 MB |
| NewYale | 23 MB | | 5-Stroke | 43 MB |
| Smart Cantonese | 25 MB | | Cangjie 5 (HK) | 47 MB |
| Quick 3 | 27 MB | | Mixed (not offered) | 75 MB |

- The 45 MB lexicon is memory-mapped by the engine and does not count against the limit.
- Table-based modes decode their table onto the heap on first use, and the engine keeps every table it has
  decoded. `KeyKeyEngine.switchInputMethod` therefore writes the new mode to the preference file and restarts
  the runtime, so only one table is ever resident.
- On a memory warning the controller restarts the runtime (if nothing is being composed) and drops swipe
  vocabularies that are not in use.
- Swipe vocabularies are small (a few hundred kilobytes compiled) and loaded lazily, off the main thread.

These numbers were measured on macOS. Real limits and real footprints need checking on devices.

## Data and privacy

- Engine data (`Databases/`, `DataTables/`, `Lexicons/`) ships once, inside the extension bundle. The app reads
  it from `PlugIns/Keyboard.appex`.
- The engine's preferences and learned-phrase database live in the extension's own container, which is
  writable without Full Access. Nothing typed is shared with the app or leaves the device.
- The app writes user options to App Group defaults; the keyboard reads them when it appears.
- There is no networking code in the app, the extension, the packages or the engine.

## Tests

| Suite | Runs on | Covers |
|---|---|---|
| `Engine/tests/smoke.rs` | Mac | engine boots from the vendored data and types; memory probe |
| `SwipeTypeKitTests` | Mac | decoder behaviour, tracker, accuracy on synthetic swipes |
| `KeyKeyCoreTests` | Mac | wrapper: typing, candidates, mode switching, persistence, settings |
| `KeyKeyKeyboardTests` | Mac | layouts and the full typing logic against the real engine |
| `KeyKeyTests` | Simulator | bundle contents, engine and keyboard view inside the app |
| `KeyKeyUITests` | Simulator | real taps and swipes on the practice field |
