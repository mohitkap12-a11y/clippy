# Clippy

Clipboard history for macOS, in the spirit of Windows' Win+V. A native SwiftUI + AppKit menu bar app.

- Records every copy: plain and rich text, images, files, links, colours, app-specific data (all pasteboard types are stored, so items paste back exactly)
- Popup opens at the text cursor; `↑ ↓` to pick, `↩` or double-click to paste, `⇧↩` plain text, `⌘1–⌘9`, `⌘P` pin, `⌘⌫` clear from Clippy (originals are never touched), `⇥` filter, `esc` close
- Shortcut is configurable (default `⇧⌘V`), or **⌘V mode**: first ⌘V opens Clippy, second ⌘V (or ↩) pastes
- Search, filters, pins, history limit (50–1,000 items) and age limit, light / dark / system theme (default: system), copy sounds (5 to choose from, volume, off switch), launch at login, menu bar icon toggle, pause
- Local only: `~/Library/Application Support/Clippy`, no tracking (only a daily update check you can turn off); skips copies password managers mark confidential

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

Installed copies check `https://mohitkap12-a11y.github.io/clippy/appcast.xml` daily. Users choose in **Settings → Updates** (check automatically, download and install automatically, Check for Updates…), which also lists What's New from the bundled `CHANGELOG.md`. Every update is verified against an EdDSA public key.

The update window shows the version's `CHANGELOG.md` section as coloured groups (`### New`, `### Improved`, `### Fixed`, `### Privacy`), plus up to 3 earlier versions folded under "Earlier updates". Preview: `./scripts/release-notes.sh 1.0.0 --html > notes.html && open notes.html`.

## Signing, notarization and updates (CI)

Same names as MacPeek, so the same values can be reused. Settings → Secrets and variables → Actions:

| Secret | Value |
|---|---|
| `DEVELOPER_ID_CERT_P12_BASE64` | Developer ID Application certificate (.p12), base64 |
| `DEVELOPER_ID_CERT_PASSWORD` | password of the .p12 |
| `DEVELOPER_ID_IDENTITY` | e.g. `Developer ID Application: Your Name (TEAMID)` |
| `NOTARY_API_KEY_P8_BASE64` | App Store Connect API key (.p8), base64 |
| `NOTARY_API_KEY_ID` | key ID of that API key |
| `NOTARY_API_ISSUER_ID` | issuer ID |
| `SPARKLE_ED_PRIVATE_KEY` | Sparkle EdDSA private key: signs the DMG and writes `appcast.xml` |

| Variable (Variables tab) | Value |
|---|---|
| `SPARKLE_PUBLIC_ED_KEY` | Sparkle EdDSA public key, baked into Info.plist |

Reusing MacPeek's Sparkle key pair is fine. For a new pair: `./scripts/sparkle-keys.sh`. Without the secrets CI still builds an ad-hoc-signed DMG with updates off; a `v*` tag fails fast if any are missing.

Release: add a `## 1.0.1` section to `CHANGELOG.md`, then `git tag v1.0.1 && git push origin v1.0.1` → signed, notarized DMG on a GitHub Release, and the website workflow publishes it plus `appcast.xml`. The build number comes from the CI run number, so it always increases.

Local signed build: `SIGN_IDENTITY=... NOTARY_API_KEY_PATH=~/key.p8 NOTARY_API_KEY_ID=... NOTARY_API_ISSUER_ID=... SPARKLE_PUBLIC_ED_KEY=... ./scripts/build-app.sh`.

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
