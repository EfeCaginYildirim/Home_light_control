# Home Light Control

A native macOS menu bar app for controlling smart lights. The menu bar popover has quick power and scene controls without taking focus from the app you are using, and closes when you click outside it. Opening the main window closes the popover, and closing the main window brings it back. The main window has per-light color, brightness, and white-temperature controls, custom presets that apply to every light, plus language and connection settings. App cards use macOS translucent material with a light glass-like edge and gradient, while keeping their controls readable across supported macOS versions.

## Light connections

- **WiZ:** discover WiZ lights directly on the local network. If your WiZ home requires signed commands, import its local-integration JSON; the signing key is stored in the macOS Keychain.
- **Other brands:** connect a Home Assistant server to bring in its `light` entities. This works with any light brand that you have already added to Home Assistant, including supported Hue, LIFX, IKEA, Tapo, Yeelight, and WiZ integrations. Home Assistant access tokens are stored in the macOS Keychain.

To connect Home Assistant, open the main app window → **Settings** → **Home Assistant connection**. Enter the server URL (for example `http://homeassistant.local:8123`) and a long-lived access token from your Home Assistant profile. The app reads light entities and sends power, brightness, RGB color, and color-temperature actions through Home Assistant's REST API.

The app interface defaults to the macOS system language (Turkish, English, or French). You can also choose a fixed language in the main window's **Settings → General** section, or select **System language** to follow macOS again. Native color controls use the system's preferred language.

## Requirements

- macOS 13 or later
- Xcode 15 or later (Swift 5.9 toolchain) to build from source

## Project structure

```
Sources/
  WiZKontrolCore/          UI-free library (unit-tested)
    Model/                 SmartLight, LightProvider
    Networking/            WiZ UDP protocol + transport, Home Assistant REST client
    Persistence/           Keychain-backed secret store
    Localization/          AppLanguage, L()/LF() translation helpers (TR/EN/FR)
    Store/                 LightStore view model and its injectable dependencies
  WiZKontrol/              Menu bar app (executable)
    App/                   @main app, NSApplicationDelegate, popover/window, Sparkle
    Views/                 SwiftUI views and the glass styling modifier
Tests/
  WiZKontrolCoreTests/     XCTest suite for the core library
Resources/                 App icon asset catalog
docs/release-notes/        User-facing Sparkle release notes per version
```

`LightStore` talks to the network, Keychain and `UserDefaults` only through
`LightStoreDependencies`, `SecretStore` and an injected `UserDefaults`. The WiZ
client uses a `WizTransport` and the Home Assistant client an `HTTPTransport`, so
tests run without a network or Keychain access.

## Build, run and test

```sh
swift build                 # debug build of the app and core library
swift test                  # run the XCTest suite
swift test --enable-code-coverage
```

You can also open `Package.swift` in Xcode. To try the full app (with Info.plist, icon and Sparkle), build it with `./build-release.sh`.

## Release

1. Bump `CFBundleShortVersionString` and `CFBundleVersion` in `Info.plist`.
2. Add `docs/release-notes/vX.Y.Z.md` (Turkish), `vX.Y.Z.en.md` and
   `vX.Y.Z.fr.md`. Publish them with the release and give each its own
   `<sparkle:releaseNotesLink xml:lang="…">` in `appcast.xml` (`en` first, as
   the fallback), so the update window follows the system language. Move the
   `Unreleased` entries in [`CHANGELOG.md`](CHANGELOG.md) under the new version.
3. Run `./build-release.sh [output-dir]`. It builds a universal (Apple Silicon +
   Intel) app and a drag-and-drop DMG in `build/` by default.
4. Publish the DMG and `appcast.xml` on GitHub Releases. Local `release-v*/`
   folders and DMGs are ignored by git.

Signed updates are distributed through GitHub Releases and installed in-app using Sparkle. The private Sparkle signing key stays in the local macOS Keychain; only its public verification key is embedded in the app.
