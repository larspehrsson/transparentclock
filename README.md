# TransparentClock

Simple, borderless macOS clock you can place anywhere on screen.

![Four clocks in different time zones, each showing its zone after the time](docs/screenshots/clocks.png)

## Install

Download `TransparentClock-<version>.zip` (or the `.dmg`) from the [latest release](https://github.com/larspehrsson/transparentclock/releases/latest), unzip it and move `TransparentClock.app` to `/Applications`. Builds from `main` are published to the [`latest` pre-release](https://github.com/larspehrsson/transparentclock/releases/tag/latest).

The app updates itself (via [Sparkle](https://sparkle-project.org)): use **Check for Updates…** in the app menu, the Dock menu or the menu bar menu, and set automatic checks/downloads in Settings → Updates.

**Run Mode**

- Show in Dock or as a Menu Bar app.
- Menu: `Appearance` → `Show in menu bar (hide Dock)` toggles modes.
- Dock menu mirrors key actions (Always on top, Pause on click, Quit).

**Zoom / Size**

- Command + Scroll: smooth size change (min 12, max 400).
- Menu: `Clock` → `Increase/Decrease/Reset Size`.
- Shortcuts: `Cmd + =`, `Cmd + -`, `Cmd + 0`.

**Color**

- Option + Scroll: cycle a 64‑color wheel. Hold Shift for faster steps.
- Menu: `Color` → choose a standard named color, or `Use 64‑Color Wheel`.
- Note: If a named color is active, Option‑scroll switches to the 64‑color wheel first.

**Background (Behind the Clock Only)**

- Control + Scroll: adjust background opacity behind the digits.
- Menu: `Background` → `Increase/Decrease/Reset Opacity`.
- The background is a rounded rectangle that expands with the text.

**Tips**

- Drag anywhere on the window to move it.
- Toggle always‑on‑top from `Clock` → `Always on top`.
- Optional: `Clock` → `Pause on mouse click (global)` briefly pauses updates so clicks don’t capture motion blur in recordings; the delay is configurable in Settings → General.
- Double‑click the clock to copy the current time to the clipboard.
- Configure time format: `Format` → toggle 12‑hour (am/pm) and choose fractional seconds (0–2 decimals).
- Update cadence adapts to the fractional seconds you select to balance smoothness and CPU:
  - 0 decimals: updates every 1.0s
  - 1 decimal: updates every 0.1s
  - 2 decimals: updates every 0.01s

**Screen Sharing**

- Some meeting apps (e.g., Google Meet) only list standard, opaque, titled windows for sharing.
- If the clock doesn’t appear as a shareable window, enable `Appearance` → `Use standard window (screen sharing)`.
- In this mode, the app forces a normal (non-floating) titled window named "Transparent Clock" so meeting apps can detect it. "Always on top" is ignored while sharing.
- Tip: Disable `Appearance` → `Show in menu bar (hide Dock)` when sharing a specific window so it appears in the picker.
- While in this windowed mode you can resize the window and the font will automatically scale to fit.

**Multiple Clocks**

- `File` → `New Clock` (`Cmd + N`) opens another clock with the same settings, just below the current one; `New Clock in Time Zone` picks its zone up front.
- Each clock has its own time zone, format, size, color, background, rotation, always-on-top and position.
- Right-click (or Control-click) a clock for all of its settings. The `Appearance` and `Settings` menus act on the clock you last clicked.
- Settings → Clocks lists every clock: add (+), delete (−), rename, and edit each one.

  ![Settings → Clocks](docs/screenshots/settings-clocks.png)

- Uncheck a clock (in Settings → Clocks, or `Enabled` in its menu) to hide it without losing its settings. `File` → `Disable Clock` and the close button of a standard window do the same. `Delete This Clock` (or `File` → `Delete Clock`) removes it.
- The Dock menu and the menu bar menu have a submenu per clock. In menu bar mode the menu bar shows the first enabled clock.
- Existing single-clock settings are carried over as the first clock.

**Time Zone**

- Pick a clock's time zone from its right-click menu, `Appearance` → `Time Zone`, or Settings → Clocks.
- Presets include common zones and a list grouped by GMT offset.
- Default uses the system time zone; the current selection is shown in menus.
- `Show Time Zone` adds the zone after the time: an abbreviation (`EST`, or `GMT+1` where there is no common one), the UTC offset (`UTC+5:30`), the city (`Tokyo`), or the clock's own name (`Name…`). The label is also included when copying the time.

**Time Sync Alert**

- Checks your clock against an NTP server.
- `Check Now`: always shows a notification with the measured offset, including the server host and the resolved address when available (e.g., `pool.ntp.org [17.253.2.125:123]`).
- `Hourly check`: background checks; alerts only if offset exceeds 0.5 s.
- Menu shows the current server and the last check result.
- Server presets: `time.apple.com` (default) or `pool.ntp.org`.
- Local notifications require permission; you’ll be prompted on first use.

## Build

Requirements: macOS 12+ and Xcode (or the Xcode command line tools) with Swift 5.9+.

```shell
./build.sh                      # build, sign and zip into dist/
SKIP_CODESIGN=1 ./build.sh      # unsigned local build
open Package.swift              # work on it in Xcode
```

`build.sh` uses `swift build`, assembles `dist/TransparentClock.app` (with `Sparkle.framework` in `Contents/Frameworks`), signs it, and writes `dist/TransparentClock-<version>.zip`.

```text
Environment Variables:
  BUMP_BUILD=1              Auto-increment the build number (CFBundleVersion)
  BUMP_MARKETING_VERSION=1  Auto-increment the marketing version (CFBundleShortVersionString)
  NEW_MARKETING_VERSION=X.Y.Z
                            Set a specific marketing version
  CREATE_DMG=1              Create a DMG installer in addition to the ZIP
  SKIP_CODESIGN=1           Skip the codesigning and verification steps
  CODESIGN_IDENTITY="..."   Override the default codesigning identity ("-" signs ad-hoc)
  UNIVERSAL=1               Build a universal (arm64 + x86_64) binary
  NOTARIZE=1                Notarize and staple the app (and DMG). Needs either
                              NOTARY_PROFILE=<notarytool keychain profile>, or
                              NOTARY_KEY_PATH, NOTARY_KEY_ID and NOTARY_ISSUER (App Store Connect API key)
  NO_OPEN=1                 Don't open the app when done (default when CI is set)
```

The app icon lives in `Resources/AppIcon.icns`; regenerate it from `artwork/icon_digital_clock.svg` with `tools/export_appicon.sh`.

## Releases (GitHub Actions)

`.github/workflows/build.yml` builds a universal, signed and notarized app:

- push to `main` → the `latest` pre-release (version `1.1.<run number>`), plus the Sparkle `appcast.xml` that installed copies check for updates
- push a `v*` tag → a versioned release, e.g. tag `v1.2.0` → release "TransparentClock 1.2.0"
- pull requests → build only (files kept as a workflow artifact)

Repository secrets:

| Secret | Purpose |
| --- | --- |
| `APPLE_CERTIFICATE` | Developer ID Application certificate + key, exported as `.p12`, base64-encoded |
| `APPLE_CERTIFICATE_PASSWORD` | Password of that `.p12` |
| `APPLE_SIGNING_IDENTITY` | e.g. `Developer ID Application: Your Name (TEAMID)` |
| `APPLE_API_ISSUER`, `APPLE_API_KEY`, `APPLE_API_PRIVATE_KEY` | App Store Connect API key for notarization (issuer ID, key ID, contents of the `.p8`) |
| `SPARKLE_PRIVATE_KEY` | Sparkle EdDSA private key; its public half is `SUPublicEDKey` in `Resources/Info.plist` |

Without the Apple secrets the build is signed ad-hoc and not notarized; without `SPARKLE_PRIVATE_KEY` no appcast is published, so installed copies won't see the update.

The Sparkle key pair is kept in the login keychain under the account `transparentclock`. Export the private key for the secret with:

```shell
swift package resolve
d=$(mktemp -d) && .build/artifacts/sparkle/Sparkle/bin/generate_keys --account transparentclock -x "$d/key" \
  && gh secret set SPARKLE_PRIVATE_KEY < "$d/key"; rm -rf "$d"
```
