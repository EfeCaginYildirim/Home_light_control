# Changelog

All notable changes to Home Light Control (formerly WiZ Kontrol) are listed here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the
project uses [Semantic Versioning](https://semver.org/).

The user-facing (Turkish) release notes shipped with each Sparkle update are kept
in [`docs/release-notes/`](docs/release-notes/).

## [Unreleased]

## [2.3.4] - 2026-12-30

User-facing notes: [docs/release-notes/v2.3.4.md](docs/release-notes/v2.3.4.md)

### Changed
- The app checks for updates at the renamed GitHub repository
  (`Home_light_control`) instead of relying on the redirect from the old name.

### Fixed
- A refresh no longer undoes a light you just changed. Commands sent while the
  light list refreshes, and a slider being dragged, keep their value; everything
  else still updates.
- A WiZ bulb that is found but does not answer keeps its last known state from
  this session, or shows "State unknown" with separate on and off buttons,
  instead of appearing to be off at 70%.
- A value that a WiZ bulb leaves out of its reply, such as the white temperature
  while it shows a color, is no longer shown as if the bulb had reported it.
- WiZ bulbs only show the controls their model supports: tunable white bulbs no
  longer show color, and dimmable bulbs show only brightness. Unknown models keep
  every control. Scenes no longer send a white temperature to lights without one.
- WiZ brightness starts at 10%, the lowest level the bulbs accept, in the slider,
  commands and presets. Home Assistant lights still go down to 1%.
- Changing the brightness or white temperature of a light that is off shows it as
  on right away.

## [2.3.3] - 2026-12-28

User-facing notes: [docs/release-notes/v2.3.3.md](docs/release-notes/v2.3.3.md)

### Removed
- The expanding settings section in the menu bar popover. Settings are in the
  color and detailed controls window.

## [2.3.2] - 2026-12-27

User-facing notes: [docs/release-notes/v2.3.2.md](docs/release-notes/v2.3.2.md)

### Fixed
- The macOS local network permission prompt follows the system language
  (English, French or Turkish) instead of always being in Turkish.

## [2.3.1] - 2026-12-27

User-facing notes: [docs/release-notes/v2.3.1.md](docs/release-notes/v2.3.1.md)

### Fixed
- With the Graphite accent color, prominent buttons (details, Home Assistant
  connect) no longer lose their label in the focused menu bar popover. The
  2.3.0 fix did not cover this case.

## [2.3.0] - 2026-12-27

User-facing notes: [docs/release-notes/v2.3.0.md](docs/release-notes/v2.3.0.md)

### Added
- Custom presets: save your own name, brightness and white tone or color, and
  apply it to every light from the menu bar popover or the main window.

### Fixed
- The details button and the settings text stay readable when the macOS accent
  color is Graphite.

## [2.2.2] - 2026-12-22

User-facing notes: [docs/release-notes/v2.2.2.md](docs/release-notes/v2.2.2.md)

### Fixed
- The menu bar popover takes focus when it opens, so its controls no longer
  look inactive (the details button stayed gray) until clicked once.

## [2.2.1] - 2026-12-22

User-facing notes: [docs/release-notes/v2.2.1.md](docs/release-notes/v2.2.1.md)

### Changed
- Opening the menu bar popover refreshes the light list, so bulbs switched
  from another app or the wall switch show their current state. No extra scan
  starts while one is already running.

## [2.2.0] - 2026-12-20

User-facing notes: [docs/release-notes/v2.2.0.md](docs/release-notes/v2.2.0.md)

### Accessibility
- VoiceOver reads each light switch with the light's name, announces brightness
  and white temperature sliders with their values, labels icon-only buttons and
  skips decorative symbols.

### Security
- **Breaking:** Home Assistant URLs containing credentials, a query or a
  fragment are now rejected (re-enter the plain server URL); the settings show a warning when the URL uses plain http.
- Home Assistant error pages are trimmed to 200 characters in the status line.
- The WiZ signing key parser only accepts hexadecimal digits.
- Keychain items are updated in place, so a failed save no longer deletes the
  stored secret.

### Changed
- The signing key and Home Assistant token are read from the Keychain once and
  cached, instead of on every command.
- Sources moved from the repository root into `Sources/`: a UI-free
  `WiZKontrolCore` library (model, WiZ/Home Assistant networking, Keychain,
  localization, `LightStore`) and the `WiZKontrol` app target (AppKit/SwiftUI
  views, Sparkle).
- Release notes moved to `docs/release-notes/`; this changelog added.

### Fixed
- An empty "Settings" window no longer opens when the app starts; opening the
  app again while it runs shows the menu bar popover.
- WiZ commands to a bulb that does not answer now time out after 1.1 s instead
  of waiting forever (the receive timeout was rejected by macOS and ignored).
- Invalid or missing bulb IPs fail immediately instead of being sent to the
  broadcast address; replies are only accepted from the bulb that was asked.
- Network errors during discovery are reported instead of busy-looping.
- Connecting or disconnecting Home Assistant while a scan is running now
  rescans afterwards instead of being skipped.
- Refresh uses the saved Home Assistant connection instead of an unsaved URL
  being typed, so listed lights and sent commands use the same server.
- WiZ network errors during a scan are shown instead of "No lights found";
  Home Assistant lights still appear.
- A failed command restores the light's last known state instead of leaving
  the switch or slider in the wrong position; a later success for another
  light no longer hides an earlier error.
- Importing a WiZ JSON with a malformed key says so instead of "key not found";
  a failed Keychain delete on Home Assistant disconnect is reported.
- Default WiZ light names ("WiZ bulb", "WiZ strip") and Home Assistant error
  descriptions follow the app language instead of always Turkish/English.
- WiZ rejection messages ("signed commands required", "key rejected", device
  errors) are translated in every language.
- Blocking WiZ socket calls run on a dedicated queue, so offline bulbs no longer
  stall other async work; bulb states are read in parallel during a scan.

### Added
- XCTest target `WiZKontrolCoreTests` covering `WizClient`, `HomeAssistantClient`,
  `LightStore` and `AppLanguage` (`swift test`).

## [2.1.4] - 2026-12-19
### Changed
- Language selection can follow the macOS system language; native color panels
  and system UI open in the macOS preferred language. ([notes](docs/release-notes/v2.1.4.md))

## [2.1.3] - 2026-12-19
### Fixed
- The menu bar popover closes when clicking outside it, while the frontmost app
  keeps focus and receives the click. ([notes](docs/release-notes/v2.1.3.md))

## [2.1.2] - 2026-12-19
### Fixed
- Opening the quick controls no longer steals focus from the frontmost app; the
  detailed window still takes focus. ([notes](docs/release-notes/v2.1.2.md))

## [2.1.1] - 2026-12-19
### Fixed
- Glass effect that hid the content of light cards and quick-control rows;
  controls now use readable translucent system material on all supported macOS
  versions. ([notes](docs/release-notes/v2.1.1.md))

## [2.1.0] - 2026-12-19
### Changed
- The popover closes when the detailed window opens and reopens when it closes.
- Liquid Glass on macOS 26+, translucent material on earlier versions.
  ([notes](docs/release-notes/v2.1.0.md))

## [2.0.0] - 2026-12-19
### Added
- Home Assistant connection for other brands' lights; the access token is stored
  in the Keychain.
- Turkish, English and French UI.
### Changed
- Renamed to Home Light Control with a new app icon; color and detailed controls
  open the main window. ([notes](docs/release-notes/v2.0.0.md))

## [1.2.0] - 2026-12-19
### Added
- Visible "check for updates" buttons in the menu bar and detail window.
- Rename lights from the pencil button on each card (stored on this Mac).
  ([notes](docs/release-notes/v1.2.0.md))

## [1.1.0] - 2026-12-18
### Changed
- Detailed per-light color, brightness and white-temperature controls moved to a
  regular window; the menu bar keeps quick power and Relax/Focus/Night scenes.
  ([notes](docs/release-notes/v1.1.0.md))

## [1.0.0] - 2026-12-18
### Added
- First release: WiZ discovery on the local network; power, brightness, color,
  white temperature and scenes; signed-command key import from the WiZ JSON
  export; in-app Sparkle updates. ([notes](docs/release-notes/v1.0.0.md))
