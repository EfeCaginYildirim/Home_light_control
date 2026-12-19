# Home Light Control

A native macOS menu bar app for controlling smart lights. The menu bar popover has quick power and scene controls without taking focus from the app you are using, and closes when you click outside it. Opening the main window closes the popover, and closing the main window brings it back. The main window has per-light color, brightness, and white-temperature controls, plus language and connection settings. App cards use macOS translucent material with a light glass-like edge and gradient, while keeping their controls readable across supported macOS versions.

## Light connections

- **WiZ:** discover WiZ lights directly on the local network. If your WiZ home requires signed commands, import its local-integration JSON; the signing key is stored in the macOS Keychain.
- **Other brands:** connect a Home Assistant server to bring in its `light` entities. This works with any light brand that you have already added to Home Assistant, including supported Hue, LIFX, IKEA, Tapo, Yeelight, and WiZ integrations. Home Assistant access tokens are stored in the macOS Keychain.

To connect Home Assistant, open the main app window → **Settings** → **Home Assistant connection**. Enter the server URL (for example `http://homeassistant.local:8123`) and a long-lived access token from your Home Assistant profile. The app reads light entities and sends power, brightness, RGB color, and color-temperature actions through Home Assistant's REST API.

The app interface defaults to the macOS system language (Turkish, English, or French). You can also choose a fixed language in the main window's **Settings → General** section, or select **System language** to follow macOS again. Native color controls use the system's preferred language.

## Build and install

Open `Package.swift` with Xcode or run `./build-release.sh`. The script builds a universal app for Intel and Apple Silicon and creates a drag-and-drop DMG in the output directory.

Signed updates are distributed through GitHub Releases and installed in-app using Sparkle. The private Sparkle signing key stays in the local macOS Keychain; only its public verification key is embedded in the app.
