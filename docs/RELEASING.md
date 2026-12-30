# Releasing to the App Store

A checklist for whoever publishes a build. Nothing here is automated yet.

## Before the first submission

- [ ] **Name and branding.** "KeyKey" is the name of Keith Li's projects. The MIT licence covers the code and
      data, not the name. Agree the App Store name and icon with the upstream author, or pick your own.
      The bundled icon is a placeholder (`swift Scripts/make-icon.swift` regenerates it).
- [ ] **Identifiers.** Set `DEVELOPMENT_TEAM` and `KEYKEY_BUNDLE_ID` in `Config/Local.xcconfig`. Register the app
      ID, the `.Keyboard` extension ID and the App Group `group.<bundle id>` in the developer portal.
- [ ] **Device testing.** Type in every enabled mode on the oldest device you intend to support and watch for
      the keyboard being replaced by the system keyboard mid-typing: that is the memory limit. Consider
      removing the heaviest modes from `InputMode.chinese` if it happens.
- [ ] **Test in real apps**: Messages, Notes, Safari address bar and web forms, WhatsApp, a password field
      (iOS substitutes the system keyboard there by design).

## Every release

- [ ] Bump `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` in `Config/Base.xcconfig`; update `CHANGELOG.md`.
- [ ] `make test lint`.
- [ ] Archive the **KeyKey** scheme (Release) and upload.

## App Store Connect answers

- **Privacy "nutrition label":** Data Not Collected. The app and keyboard have no networking code.
- **Privacy policy URL:** host `PRIVACY.md`.
- **Export compliance:** no non-exempt encryption (`ITSAppUsesNonExemptEncryption` is already `false`).
- **Review notes:** explain that Full Access is optional and used only for haptic feedback, and that the
  *Try It* tab demonstrates the keyboard without enabling it.
- **Licence obligations:** the About screen bundles `LICENSE`, `THIRD_PARTY_NOTICES.md` and upstream's notices,
  which carry the attributions the CC BY data requires. Keep them in the build.
