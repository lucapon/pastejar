# PasteJar

A free, open-source clipboard manager for macOS. PasteJar keeps your clipboard history in the menu bar: press **⇧⌘V**, pick anything you copied earlier from a popup with a live preview, and paste it straight into the app you're working in.

![The PasteJar popup](docs/popup.png)

## Install

1. Download `PasteJar-<version>.dmg` from the [latest release](https://github.com/LucaPon/pastejar/releases/latest) and open it.
2. Drag **PasteJar** into the Applications folder.
3. Open it. The first time, macOS blocks it because the app isn't notarized by Apple (that requires a paid developer account), and shows a message saying it can't verify the app. Click **Done**, then:
   - open **System Settings → Privacy & Security**, scroll down to the Security section and click **Open Anyway** next to the message about PasteJar;
   - confirm with **Open Anyway** and your password.

   Alternatively, remove the quarantine flag from the Terminal and open the app normally:

   ```sh
   xattr -dr com.apple.quarantine /Applications/PasteJar.app
   ```

   You only need to do this once.
4. Grant the **Accessibility** permission when asked (System Settings → Privacy & Security → Accessibility). PasteJar needs it to paste into the app you're working in. Without it, the chosen item is only copied to the clipboard and you paste it yourself with ⌘V.

PasteJar runs on macOS 14 or later, on both Apple silicon and Intel Macs. It lives in the menu bar and has no Dock icon.

## Features

- **Clipboard history** for text, rich text, images and files, with a large preview of the selected item
- **Instant search** as you type (case and accent insensitive), across text, file names and source apps
- **Multiple selection**: paste several items at once, joined in the order you picked them
- **Plain text paste** with ⇧⏎, or always, from the settings
- **Pinned items** that stay at the top, are never deleted and survive restarts
- **Save copied images** to a folder of your choice as PNG or JPEG
- **Privacy controls**: excluded apps, pause/resume recording from the menu bar, automatic cleanup of old items and clearing the history when you lock your Mac. Passwords copied from password managers are never saved
- **Customizable shortcut** to open the popup
- **Updates**: PasteJar tells you when a new version is out, in the menu bar menu and in Settings, and installs it for you

## Usage

| Key | Action |
| --- | --- |
| ⇧⌘V | Open the popup (customizable). Press it again to move to the next item |
| Type | Search |
| ↑ ↓ | Move through items |
| ⏎ | Paste |
| ⇧⏎ | Paste as plain text (or with formatting, if plain text is the default) |
| ⌘1–9 | Paste the item in that position |
| ⇥, ⌘-click, ⇧↑↓ | Add or remove items from the multiple selection |
| ⌘A | Select or deselect all visible items |
| ⌘P | Pin or unpin (or click the pin icon on the row) |
| ⌘⌫ | Remove the item |
| ⌘S / ⇧⌘S | Save the selected image to the default folder / choose where to save it |
| esc | Clear the search, then close |

When you paste multiple items, texts are joined with the separator chosen in the settings, files are pasted together and mixed content is pasted one item after another.

From the menu bar icon you can **pause and resume recording**: while paused, the icon is dimmed and nothing you copy is saved.

## Settings

Open them from the menu bar icon → **Settings…** (⌘,), or by launching the app again while it's running.

![PasteJar settings](docs/settings.png)

- **General**: launch at login, popup shortcut (must include ⌘, ⌥ or ⌃), Accessibility permission status
- **History**: number of items to keep (20–500, default 50), clear history, automatic cleanup (delete items not used for 1 hour to 30 days, clear when you lock your Mac; off by default, pinned items are never deleted), excluded apps
- **Paste**: always paste as plain text, separator for multiple items (newline, blank line, space, none)
- **Images**: folder (default `~/Pictures/PasteJar`) and format (PNG/JPEG) for saved images
- **Updates**: check for a new version now, or automatically once a day

## Privacy

- The history is kept in memory only and is lost when the app quits. Only pinned items are stored on disk, in `~/Library/Application Support/PasteJar/pinned.plist`.
- Items marked as concealed or transient (such as passwords from password managers) are never recorded, and neither is anything copied while an excluded app is in front.
- PasteJar connects to the internet only for updates: once a day it asks GitHub if there's a new version, and nothing else is sent. When you install one, it's downloaded from GitHub and installed only if its signature matches. You can turn off the daily check in Settings → Updates.

## Build from source

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

Copyright (C) 2026 LucaPon

PasteJar is free software: you can redistribute it and/or modify it under the terms of the [GNU General Public License v3.0](LICENSE) or (at your option) any later version. It is distributed in the hope that it will be useful, but without any warranty.

PasteJar installs updates with [Sparkle](https://sparkle-project.org), released under the MIT license.
