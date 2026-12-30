# Contributing

Thanks for helping. A few things to know first.

## Where a change belongs

- **Wrong or missing characters, candidate ranking, romanisation habits, the engine's behaviour:** these come
  from upstream. Please report them to [KeyKeyMac](https://github.com/keithligh/KeyKeyMac) or
  [NewYale](https://github.com/keithligh/NewYale). This repository deliberately carries no engine patches.
- **The iOS keyboard, layouts, swipe typing, the app:** here.

## Setting up

```sh
git clone --recurse-submodules <this repository>
make bootstrap
make test
```

`make` lists every task. `make lint` must pass (`swiftformat` and `swiftlint`).

## Guidelines

- Keep behaviour in `KeyboardController` and out of the views, and add a test for it in
  `KeyKeyKeyboardTests`: they run on the Mac in seconds, against the real engine.
- A keyboard extension has a tight memory budget. If a change loads data or keeps caches, say what it costs
  (`make memory` measures the engine side).
- No networking code, analytics or third-party SDKs, in the app or the keyboard.
- New data must be permissively licensed (MIT, BSD, Apache-2.0, CC0, CC BY) and recorded in
  `THIRD_PARTY_NOTICES.md` with its source, pinned revision and checksum, following upstream's practice.
- `SwipeTypeKit` must stay free of dependencies on the rest of the repository.

By contributing you agree that your work is released under the MIT licence.
