# Changelog

Each `## <version>` section becomes the release notes in Clippy's update
window and on the GitHub release. Write for users: what changed for them.

## 1.4.0

### New
- **Find text in images**: Clippy reads the words in screenshots, long scrolling screenshots and copied images, so you can search for them. Images with text show a small text icon; right-click one → **Copy Text** or **Paste Text**. Images already in your history are read too, a few seconds after Clippy starts. If an image has no text yet, right-click it to see why and **Read Text Again**. Image files on your Desktop or in Documents, Downloads or iCloud Drive are read when you ask, or automatically with Full Disk Access. It all happens on your Mac; nothing is sent anywhere. Turn it off in **Settings → History**.
- **Smart actions**: Clippy spots phone numbers, addresses, dates, email addresses and UPS or USPS tracking numbers in what you copy. Right-click to call, FaceTime or message a number, open an address in Maps, add a date to Calendar, write an email or track a parcel. The first action also shows as a button on the highlighted row, and **⌘O** runs it.
- **Search by app and date**: type `app:Safari`, `today`, `yesterday`, `week` or `month` in the search field, or pick them from the new filter button next to it.
- **Size**: make Clippy **Large** or **Largest** in **Settings → General → Appearance**. Text, rows and previews all grow together.

### Privacy
- **One-time codes, card numbers and secret keys** (API keys, tokens and private keys) are cleared from Clippy after 5 minutes. Those rows count down. Pin one, or add it to a collection, to keep it. Change the time or turn this off in **Settings → History**.

## 1.3.0

### New
- **Collections**: keep the snippets you reuse, such as email replies, addresses or code, in named tabs next to All, Text, Images, Files and Links. Press **⌘D** (or right-click → **Add to Collection**) on any item. Items in a collection are never cleared by the history limits, and one item can be in several collections.
- **Paste As**: press **⌘T** (or right-click → **Paste As**) to paste text in a different shape, with a preview of each result. Change the case (UPPERCASE, lowercase, Title Case, Sentence case), clean it up (trim spaces, join lines, remove extra blank lines, plain text), convert it (pretty or compact JSON, URL and Base64 encode or decode, camelCase, snake_case), or keep only its links or email addresses. The menu also counts words, characters and lines. The item in your history stays as it was.
- **Ignored apps**: copies made in these apps are never saved and make no sound. 1Password, Bitwarden, LastPass, KeePassXC, Enpass, Passwords and Keychain Access are on the list to start with. Add any app in **Settings → History → Ignored apps**.

### Improved
- **⇥** now steps through your collections after the filters.
- Inside a collection, **⌘⌫** takes the item out of the collection and keeps it in your history.

## 1.2.0

### New
- A new **Support** page in Settings, also opened from the ♡ button in Clippy and from the menu bar. Sponsor Clippy, share it with a friend, or try MacPeek, MacPeek Remote and Better Terminal.

### Improved
- Copying files from Desktop, Documents, Downloads, iCloud Drive or an external drive no longer makes macOS ask for access to each folder. Those files show their file-type icon instead of a preview.
- Want real previews everywhere? Turn on **Full Disk Access** once: **Settings → General → Permissions → Open Settings…**

## 1.1.0

### New
- A soft sound tells you each copy was saved. Pick from five gentle sounds: **Pluck** (the default), **Marimba**, **Pop**, **Bubble** and **Kalimba**.
- Set the volume, preview each sound, or turn sounds off in **Settings → General → Sound**.

### Improved
- Choosing an item from Clippy stays silent, so you only hear copies made in your other apps.

## 1.0.0

### New
- Clipboard history for text, rich text, images, files, links and colours.
- Press **⇧⌘V** to open Clippy at your text cursor; **↩** or double-click pastes.
- Search, filters and pins. Pinned items are never cleared automatically.
- Optional **⌘V mode**: the first ⌘V opens Clippy, a second ⌘V pastes.
- Several files or images copied at once stay together as one group. Paste them all, or press **→** to pick just one.
- Press **Space** for a Quick Look preview of images, documents and files.
- Open links and files straight from Clippy with **⌘O** or the right-click menu.
- Light, dark and system themes.
- Automatic updates. Choose in **Settings → Updates** whether Clippy checks and installs on its own; these notes show before you install.

### Privacy
- History stays on your Mac. Copies marked confidential by password managers are skipped.
