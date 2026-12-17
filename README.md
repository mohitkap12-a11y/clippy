<p align="center">
  <img src="Resources/AppIcon.png" width="112" alt="Clippy icon">
</p>

<h1 align="center">Clippy</h1>

<p align="center">
  Clipboard history for your Mac. Everything you copy, one shortcut away.<br>
  <a href="https://mohitkap12-a11y.github.io/clippy/download/Clippy.dmg"><b>Download for macOS</b></a> ·
  <a href="https://mohitkap12-a11y.github.io/clippy/">Website</a> ·
  <a href="CHANGELOG.md">What's new</a>
</p>

<p align="center">
  <img src="docs/assets/readme/popup-light.png" width="380" alt="Clippy in light mode, listing recent copies: links, a group of 4 images from Finder and a command">
  &nbsp;
  <img src="docs/assets/readme/popup-dark.png" width="380" alt="Clippy in dark mode with the same list">
</p>

Copy as usual. Press **⇧⌘V** and Clippy opens right at your text cursor with everything you've copied: text, images, files, links, colours and more. Pick one and press **↩** to paste it.

- **Every kind of copy.** Plain and rich text, screenshots and images, files from Finder, links, colours and app data. Items paste back exactly as they were copied.
- **Opens where you type.** The popup appears at your text cursor, or at the mouse or screen centre if you prefer.
- **Find anything fast.** Search, filter by Text, Images, Files or Links, narrow to one app or a day with `app:Safari` or `today`, and pin the items you use all the time.
- **Text in images.** Screenshots turn up when you search a word in them, and right-click → Copy Text pulls the text out. Read on your Mac; nothing is sent.
- **Smart actions.** Call or message a copied phone number, open an address in Maps, add a date to Calendar, or track a UPS or USPS parcel.
- **Collections.** Keep the snippets you reuse, like email replies, addresses or code, in their own tabs. Press **⌘D** to add an item. History limits never clear them.
- **Paste As.** Press **⌘T** to paste text as UPPERCASE, Title Case, pretty JSON, Base64, snake_case, just its links and more, with a preview of each result.
- **Groups stay together.** Copy several files or images at once and they stay as one item. Paste them all, or open the group and pick just one.
- **Quick Look.** Press **Space** for a full-size preview of an image, PDF, document or file before you paste.
- **Open links and files** straight from Clippy with **⌘O** or a right-click.
- **A soft sound on copy.** Five gentle sounds to choose from, with volume control, or turn it off.
- **Light, dark or system** theme, in three sizes: Default, Large and Largest.
- **Private by design.** History stays on your Mac. Copies from password managers and other apps you choose are never recorded.
- **Updates itself.** You see what's new before anything installs.

Works on Apple silicon and Intel Macs with macOS 14 Sonoma or later. Signed and notarized by Apple.

## Install

1. [Download Clippy.dmg](https://mohitkap12-a11y.github.io/clippy/download/Clippy.dmg) and drag Clippy to Applications.
2. Open Clippy. Settings opens on first launch, and a clipboard icon appears in the menu bar.
3. Click **Grant Access…** and switch on Clippy under **Accessibility**. This lets Clippy paste into the app you're using and find your text cursor.

That's it. Copy something, then press **⇧⌘V**.

## Using Clippy

| Do this | Press |
|---|---|
| Open Clippy | **⇧⌘V** (change it in Settings) |
| Move through the list | **↑ ↓** |
| Paste the highlighted item | **↩** or double-click |
| Paste as plain text | **⇧↩** |
| Paste item 1 to 9 | **⌘1** … **⌘9** |
| Search | just start typing |
| Switch filter or collection | **⇥** |
| Paste As (case, clean up, JSON, Base64, links only…) | **⌘T** |
| Add to a collection | **⌘D** |
| Preview with Quick Look | **Space** or **⌘Y** |
| Open a group / close it | **→** / **←** |
| Open a link or file, call a number, open an address… | **⌘O** |
| Search one app or a time | type `app:Safari`, `today`, `yesterday`, `week` or `month` |
| Pin or unpin | **⌘P** |
| Clear an item from Clippy (in a collection: take it out of the collection) | **⌘⌫** |
| Settings | **⌘,** |
| Close | **esc** |

Clearing an item only removes it from Clippy's history. Your original files are never touched.

**⌘V mode.** Prefer one shortcut for everything? In **Settings → Shortcut**, choose **⌘V, replacing normal paste**. The first ⌘V opens Clippy with your latest copy highlighted; press ⌘V again (or ↩) to paste it, or pick an older item.

## Settings

<table>
  <tr>
    <td width="50%"><img src="docs/assets/readme/settings-general.png" alt="General settings"></td>
    <td width="50%"><img src="docs/assets/readme/settings-shortcut.png" alt="Shortcut settings"><br><br><img src="docs/assets/readme/settings-history.png" alt="History settings"></td>
  </tr>
</table>

- **General:** launch at login, menu bar icon, pause capture, theme, popup size, copy sound and volume, where the popup opens, and permissions.
- **Shortcut:** record your own shortcut or switch on ⌘V mode. All popup shortcuts are listed here.
- **History:** keep 50 to 1,000 items, clear items older than a day, a week, a month, 3 months or never, skip confidential copies, clear one-time codes, card numbers and keys after a few minutes, find text in images, choose apps to ignore, and see how much space history uses. Pinned items and items in a collection are never cleared automatically.
- **Updates:** check automatically, install automatically, check now, and read what's new in each version.
- **Support:** ways to support Clippy, and other apps worth trying.

## Updates

Clippy checks for a new version once a day. When one is ready, it shows you what's new before you install, and you can turn on automatic installs in **Settings → Updates**.

<p align="center">
  <img src="docs/assets/readme/update-window.png" width="560" alt="The update window showing what's new in Clippy 1.2.0">
</p>

## Privacy

- Your history lives in `~/Library/Application Support/Clippy` on your Mac. There's no account, no sync and no tracking.
- The only network request is the daily update check, which you can switch off.
- Copies that password managers mark as confidential are skipped.
- **One-time codes, card numbers and secret keys** are cleared from Clippy after 5 minutes (change it or turn it off in Settings). Pin one to keep it.
- **Text in images** is read on your Mac with Apple's Vision framework. Nothing leaves your Mac.
- **Ignored apps:** nothing you copy in 1Password, Bitwarden, LastPass, KeePassXC, Enpass, Passwords or Keychain Access is saved. Add your own apps in **Settings → History**.
- **Pause clipboard capture** in Settings or the menu bar stops recording while you copy something private.
- **Clear History…** in Settings or the menu bar empties everything, or everything except pinned items and collections.

## Permissions

| Permission | Why | Needed? |
|---|---|---|
| Accessibility | Paste into the app you're using, find your text cursor, ⌘V mode | Yes, for pasting |
| Full Disk Access | Real previews of files copied from Desktop, Documents, Downloads, iCloud Drive or external drives, with no prompt per folder | Optional |

Without Full Disk Access, files from those folders show their file-type icon, and copying and pasting them works the same. Turn it on in **Settings → General → Permissions → Open Settings…**

## Questions

**Clippy didn't paste, it only copied.** Check that Clippy is switched on in System Settings → Privacy & Security → Accessibility. If it already is, switch it off and on again after an update.

**The popup opens at the mouse, not my cursor.** Some apps (Chrome, VS Code and other Electron apps) don't report where the text cursor is, so Clippy uses the mouse position there.

**How do I hide the menu bar icon and still reach Settings?** Turn off **Show icon in menu bar**, then open Clippy from Applications again to bring up Settings.

**Does Clippy keep everything forever?** No. It keeps up to the item limit and age limit you set in Settings → History, except pinned items. Single copies over 100 MB are skipped.

## Support

Clippy is free. If it saves you time, you can [sponsor on GitHub](https://github.com/sponsors/mohitkap12-a11y) or [donate with PayPal](https://paypal.me/mkapoor91). Telling a friend helps just as much.

More apps you might like:

<table>
  <tr>
    <td width="33%" valign="top">
      <a href="https://www.macpeekapp.com"><img src="docs/assets/apps/macpeek-shot.jpg" width="260" alt="MacPeek showing CPU, GPU, memory and disk"></a><br>
      <img src="docs/assets/apps/macpeek-icon.png" width="20" height="20" alt=""> <a href="https://www.macpeekapp.com"><b>MacPeek</b></a><br>
      A menu bar window into your Mac: CPU, GPU, memory, ports, displays and more.
    </td>
    <td width="33%" valign="top">
      <a href="https://remote.macpeekapp.com/"><img src="docs/assets/apps/remote-shot.jpg" width="260" alt="MacPeek Remote overview of several Macs"></a><br>
      <a href="https://remote.macpeekapp.com/"><b>MacPeek Remote</b></a><br>
      All your Macs, live in one window. Alerts, history and search across every Mac.
    </td>
    <td width="33%" valign="top">
      <a href="https://mohitkap12-a11y.github.io/Better-Terminal/"><img src="docs/assets/apps/betterterminal-shot.jpg" width="260" alt="Better Terminal with workspaces and split panes"></a><br>
      <img src="docs/assets/apps/betterterminal-icon.png" width="20" height="20" alt=""> <a href="https://mohitkap12-a11y.github.io/Better-Terminal/"><b>Better Terminal</b></a><br>
      A fast terminal with workspaces, pane layouts and per-tab history.
    </td>
  </tr>
</table>

## For developers

```bash
swift test                           # run the tests
./scripts/build-app.sh               # build/Clippy.app and build/Clippy.dmg (universal)
ARCHS=arm64 ./scripts/build-app.sh   # Apple silicon only, faster
```

To release, add a `## <version>` section to [CHANGELOG.md](CHANGELOG.md) (it becomes the release notes in the update window), then push a tag such as `v1.3.0`. GitHub Actions tests, signs, notarizes and publishes the DMG and update feed, and the website picks up the new download.

## License

[MIT](LICENSE)
