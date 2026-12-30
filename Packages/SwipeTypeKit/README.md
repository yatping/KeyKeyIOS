# SwipeTypeKit

Swipe typing (gesture typing, shape writing) for any Swift keyboard. Give it your key positions and a word
list; hand it a finger path; get ranked words back.

- **Pure Swift, no dependencies, no resources.** The core imports only Foundation and CoreGraphics.
- **Language-agnostic.** A "word" is any string whose characters are on your keys: English words, pinyin or
  Jyutping syllables, Zhuyin, Cangjie codes.
- **Bring your own layout.** Built from the frames of your real key views, so it works with any arrangement.
- **Small and fast.** A 10,000-word vocabulary compiles in milliseconds and takes about as much memory as the
  word list itself; a decode is well under a millisecond in release builds. Safe inside a keyboard extension.
- **Tap-friendly.** `SwipeTracker` tells taps from swipes while the finger is still down, so adding swipe
  support does not change how tapping feels.

It was written for [KeyKeyIOS](../..) and lives in that repository, but it does not depend on it.

## Installation

```swift
// Package.swift
.package(url: "<repository URL>", from: "0.1.0"),
// target dependencies
.product(name: "SwipeTypeKit", package: "SwipeTypeKit"),
.product(name: "SwipeTypeUI", package: "SwipeTypeKit"),   // optional: the finger trail view
```

Platforms: iOS 13, macOS 11, tvOS 13, visionOS 1.

## Usage

```swift
import SwipeTypeKit

// 1. Where the keys are. Use the frames of your own key views.
let layout = SwipeKeyboardLayout(keyFrames: ["q": qKey.frame, "w": wKey.frame, /* … */])

// 2. What can be typed, with relative frequencies (any positive scale).
let lexicon = SwipeLexicon([.init("the", weight: 23_000), .init("hello", weight: 120), /* … */])
// or: try SwipeLexicon(contentsOf: url)   // lines of word<TAB>weight

// 3. Build once (off the main thread for big lists). The decoder is immutable and Sendable.
let decoder = SwipeDecoder(layout: layout, lexicon: lexicon)

// 4. Decode a path of touch points, in the same coordinate space as the key frames.
let candidates = decoder.decode(path, limit: 5)
candidates.first?.word        // "hello"
candidates.first?.confidence  // 0.87
```

After a rotation or resize, `decoder.with(layout: newLayout)` reuses the compiled vocabulary.

### Telling taps from swipes

```swift
var tracker = SwipeTracker(keyWidth: layout.keyWidth)

override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    tracker.begin(at: point, time: touch.timestamp)
}
override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    if tracker.move(to: point, time: touch.timestamp) == .swiping { trail.extend(to: point) }
}
override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    switch tracker.end(at: point) {
    case .tap(let point): commitKey(at: point)
    case .swipe(let path): show(decoder.decode(path))
    }
}
```

`SwipeTypeUI.SwipeTrailView` draws the fading trail: `begin(at:)`, `extend(to:)`, `end()`.

## How it works

The decoder is a template matcher in the tradition of SHARK² (Kristensson and Zhai, UIST 2004):

1. **Prune.** Only words whose first and last keys are near the touch-down and lift-off points are scored.
   The vocabulary is bucketed by (first key, last key), so this is a handful of dictionary lookups.
2. **Location.** The gesture and the word's ideal key-centre path are resampled to the same number of points
   and compared point by point, in key widths.
3. **Shape.** The same comparison after both paths are normalised for position and size, which forgives a
   swipe that is offset or drawn small.
4. **Endpoints.** Where the finger lands and lifts is scored separately: it is the most deliberate part of a swipe.
5. **Frequency.** The word's weight breaks the remaining ties (`pit`, `pot` and `put` are the same line on QWERTY).

Every tolerance is a multiple of the key width and can be changed through `SwipeDecoder.Configuration`.

## Accuracy

`swift test` generates swipes for words drawn in proportion to their frequency, misses every key by a random
(Gaussian) offset, cuts the corners, and decodes them against a 3,000-word English vocabulary:

| Miss per key (std. dev.) | First guess | In the top 4 |
|---|---|---|
| 0.15 key widths | 93.6% | 99.7% |
| 0.30 key widths | 87.6% | 98.8% |

These are synthetic swipes, not recordings of people, so treat the numbers as a regression baseline rather
than a promise. The test fails if they drop.

## Limits

- No language model beyond single-word frequency: context ("of the" vs "if the") is left to the caller.
- A word needs at least two distinct keys; single letters are taps.
- Words reachable only by an identical path are separated by frequency alone.

## Licence

MIT. See [LICENSE](LICENSE). The test vocabulary is derived from the Google Books Ngram Corpus (CC BY 3.0);
see the header of `Tests/SwipeTypeKitTests/Resources/en-sample.tsv`.
