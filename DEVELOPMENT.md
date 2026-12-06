# TransparentClock: developer notes

How to build, sign, release and update TransparentClock. For what the app does, see the [README](README.md).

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
