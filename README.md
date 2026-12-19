# WiZ Kontrol

A small native macOS menu bar app for discovering and controlling WiZ lights over the local network.

## Features

- Discover WiZ devices on the local network.
- Use the menu bar for quick power and scene controls, then open a regular window for per-light brightness, white temperature, and RGB color controls.
- Rename bulbs locally, and check for app updates from either the menu bar or the controls window.
- Import the WiZ local-integration JSON when the home requires signed commands. The private key is stored in the macOS Keychain.
- Check for and install signed app updates from GitHub Releases using Sparkle.

WiZ devices and the Mac must share a local network. Local communication must be allowed in the WiZ app's current-home security settings.

## Build

Open `Package.swift` with Xcode or run `./build-release.sh`. The script builds a universal app for Intel and Apple Silicon and creates a drag-and-drop DMG in the output directory.

Sparkle's EdDSA private signing key is kept in the local macOS Keychain. Do not commit or upload private signing keys. The public verification key is embedded in the app's `Info.plist`.

## WiZ local signing key

In the WiZ app, open **Settings → Current Home → Integrations → Local integrations**, create an export link, open it in a browser, then import the downloaded JSON in WiZ Kontrol's **Connection Settings**. Export links expire after 15 minutes.
