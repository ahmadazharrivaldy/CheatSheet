<p align="center">
  <img src="Resources/logo.png" alt="CheatSheet logo" width="160">
</p>

<h1 align="center">CheatSheet</h1>

A macOS menu bar app for storing and copying command cheatsheets quickly. Press the global hotkey, type a few letters, hit ⏎, and the command is on your clipboard.

![CheatSheet main panel](screenshots/main.png)

## Features

- **Floating panel** opened with a global hotkey (default `⌃⌥Space`, configurable in Settings) that closes automatically after copying. Pin it to keep it open.
- **Fast search** across titles, descriptions, labels and command text, with matches highlighted. Type `#label` to filter by category, e.g. `#kube pod`.
- **Two-column layout**: a compact list on the left, details and full code on the right. In a narrow panel, the details open inside the selected row instead.
- **Multiple commands per cheatsheet**, each with its own label and language.
- **Themes**: follow the system, light or dark mode, with a choice of accent color (blue by default).
- **Syntax highlighting**: bash, yaml, python, json, sql, javascript, dockerfile, toml.
- **Placeholders** inside commands, filled in through a form when you copy (see below).
- **Categories / labels** per cheatsheet, with filter chips above the list.
- **Smart ordering**: title matches first, then most recently used.
- **Export / import** all cheatsheets as a JSON file (merge or replace).
- **Local data only**: no account, no cloud, no encryption. Everything is a single JSON file on your Mac.
- English and Indonesian interface (English by default), open at login, and an option to hide the menu bar icon.

## Requirements

- macOS 14 (Sonoma) or later
- Apple Silicon (the build targets `arm64`)
- Xcode or the Xcode Command Line Tools (`xcode-select --install`) for the Swift compiler

## Build and run

```bash
git clone https://github.com/ahmadazharrivaldy/CheatSheet.git
cd CheatSheet
./build.sh
open CheatSheet.dmg
```

The build produces `CheatSheet.dmg`. Open it and drag **CheatSheet** to **Applications**. The "Open at login" option is most reliable when the app lives there. You can also download the DMG from [Releases](https://github.com/ahmadazharrivaldy/CheatSheet/releases) instead of building it.

### macOS security warning

The app is signed **ad-hoc** (no Apple Developer account), so macOS may block it the first time you open it, especially if it was downloaded rather than built locally. On macOS 15, open **System Settings → Privacy & Security** and click **Open Anyway**. On macOS 14, right-click the app and choose **Open**. You can also run:

```bash
xattr -cr /Applications/CheatSheet.app
```

## Shortcuts

| Key | Action |
| --- | --- |
| `⌃⌥Space` | Show / hide the panel (global, configurable) |
| `↑` `↓` | Select a cheatsheet |
| `⏎` | Copy the active command |
| `⇥` / `⇧⇥` | Switch the active command (when there are several) |
| `⌘1` … `⌘9` | Copy the Nth command |
| `⌘N` | New cheatsheet |
| `⌘E` | Edit the selected cheatsheet |
| `⌘⌫` | Delete the selected cheatsheet (asks for confirmation) |
| `⌘,` | Settings |
| `esc` | Clear the search, then close the panel |
| `⌘⏎` | Save (in the editor) / copy (in the fill form) |

## Placeholders

Write `{{name}}` inside a command. When you copy it, a form appears with a live preview.

| Syntax | Meaning |
| --- | --- |
| `{{name}}` | Free-form value |
| `{{name:value}}` | Value with a default |
| `{{name:a\|b\|c}}` | Suggestions a, b, c (the first is the default) |

Example: `kubectl get pods -n {{namespace:default|prod|dev}}`

![Placeholder form](screenshots/fill-placeholders.png)

- Suggestions appear as chips. Click one, or press `⌥1`–`⌥9`. `⇥` completes with the first matching suggestion.
- Each placeholder can have a **description** in the editor, shown in the fill form.
- **Global suggestions** per name can be set in Settings, e.g. `namespace = default, prod, dev`.
- Values you filled in recently are remembered (up to 3 per name, stored locally, not included in exports).
- Helm/Jinja templates such as `{{ .Values.x }}` (with a space) are not treated as placeholders.

## Data

All cheatsheets are stored in:

```
~/Library/Application Support/CheatSheet/cheatsheet.json
```

To back up or move to another Mac, use **Export / Import** in Settings or in the menu bar icon's menu. File format:

```json
[
  {
    "id": "UUID",
    "title": "tar.gz",
    "categories": ["files"],
    "detail": "Optional description",
    "commands": [
      { "id": "UUID", "label": "Extract", "code": "tar -xzvf {{file}}", "lang": "bash" }
    ],
    "hints": { "file": "Archive name" }
  }
]
```

Files from older versions (a single `command` per cheatsheet) can still be read and imported. The first version of this app stored its data encrypted; a one-time migration reads that format into the JSON file.

## Project structure

```
Sources/        Swift code (SwiftUI + AppKit), no external dependencies
Info.plist      app metadata
build.sh        compiles, ad-hoc signs, packages CheatSheet.dmg
screenshots/    images used in this README
```

## License

MIT, see [LICENSE](LICENSE).
