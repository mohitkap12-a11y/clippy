# Clippy

Clipboard history for macOS, in the spirit of Windows' Win+V. A native SwiftUI + AppKit menu bar app.

- Records every copy: plain and rich text, images, files, links, colours, app-specific data (all pasteboard types are stored, so items paste back exactly)
- Popup opens at the text cursor; `↑ ↓` to pick, `↩` or double-click to paste, `⇧↩` plain text, `⌘1–⌘9`, `⌘P` pin, `⌘⌫` clear from Clippy (originals are never touched), `⇥` filter, `esc` close
- Shortcut is configurable (default `⇧⌘V`), or **⌘V mode**: first ⌘V opens Clippy, second ⌘V (or ↩) pastes
- Search, filters, pins, history limit (50–1,000 items) and age limit, light / dark / system theme (default: system), launch at login, menu bar icon toggle, pause
- Local only: `~/Library/Application Support/Clippy`, no network; skips copies password managers mark confidential

Requires macOS 14+. Accessibility access is needed to paste into other apps, find the text cursor and for ⌘V mode.

## Build and test

```bash
swift build                 # debug
swift test                  # 40 XCTest cases: capture, storage, limits, paste, popup model, keys
./scripts/build-app.sh      # build/Clippy.app + build/Clippy.dmg (universal)
ARCHS=arm64 ./scripts/build-app.sh   # Apple silicon only, faster
```

## Release notes

Add a `## <version>` section to `CHANGELOG.md` before tagging. It becomes the GitHub release body and the notes shown in Clippy's update window (`scripts/release-notes.sh` converts it).

CI runs `swift test` on every push before building.

## Auto-updates (Sparkle)

Installed copies check `https://mohitkap12-a11y.github.io/clippy/appcast.xml` daily (Settings → General → Updates; menu bar → Check for Updates…). Every update is verified against an EdDSA public key.

One-time setup, on your Mac: `./scripts/sparkle-keys.sh`. It creates the key pair in your Keychain and prints (or sets with `gh`) two more secrets:

| Secret | Value |
|---|---|
| `SPARKLE_PUBLIC_KEY` | baked into Info.plist at build time |
| `SPARKLE_PRIVATE_KEY` | signs the DMG and writes `appcast.xml` on release |

Builds without the public key ship with the updater switched off. Ship an update: bump the tag (`v1.0.1`); the build number comes from the CI run number, so it always increases.

## Signing and notarization (CI)

Add these repository secrets (Settings → Secrets and variables → Actions):

| Secret | Value |
|---|---|
| `MACOS_CERTIFICATE` | Developer ID Application certificate exported as .p12, base64 (`base64 -i cert.p12 \| pbcopy`) |
| `MACOS_CERTIFICATE_PWD` | password of the .p12 |
| `SIGN_IDENTITY` | e.g. `Developer ID Application: Your Name (TEAMID)` |
| `APPLE_ID` | Apple ID email |
| `APPLE_TEAM_ID` | 10-character team ID |
| `APPLE_APP_PASSWORD` | app-specific password from appleid.apple.com |

Without them CI still builds an ad-hoc-signed DMG.

Release: `git tag v1.0.0 && git push origin v1.0.0` → signed, notarized DMG attached to a GitHub Release, and the website workflow copies it to `/download/Clippy.dmg` on the public site.

## Website

Static site in `docs/`, deployed by `.github/workflows/pages.yml`. One-time setup: repo Settings → Pages → Source: **GitHub Actions**.

## Layout

```
Sources/Clippy/App        app entry, menu bar, preferences
Sources/Clippy/Clipboard  capture, storage, monitor, paste
Sources/Clippy/Hotkeys    Carbon hotkey, ⌘V event tap, key names
Sources/Clippy/Panel      popup panel, list UI, caret locator
Sources/Clippy/Settings   settings window, tabs, shortcut recorder
```
