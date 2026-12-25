<p align="center"><img src="Resources/ClipHistory.png" width="96" alt="ClipHistory"></p>
<h1 align="center">ClipHistory</h1>
<p align="center">Press <kbd>⇧ ⌘ V</kbd>, find a clip and paste it back into your editor.</p>
<p align="center"><a href="https://github.com/jhln22/ClipHistory/releases/latest"><b>Download for Mac</b></a> · <a href="README.zh-CN.md">简体中文</a> · <a href="PRIVACY.md">Privacy</a> · <a href="CHANGELOG.md">Changelog</a></p>

Independent fork by **[jhln22](https://github.com/jhln22)**, based on [Nico Banegas’s ClipHistory v1.2](https://github.com/Banegasn/clip-history/tree/v1.2). [Upstream MIT license](LICENSES/MIT-upstream.txt) · [MITNC-1.0 contributions](LICENSE)

![Pinned clips on the left, searchable history in the center and a multiline preview on the right](docs/screenshots/hero.png)

## One shortcut, three panels

- **Find a clip.** Search locally saved text, images and file references. Choose a limit of 100, 200, 500 or 1,000 unpinned items.
- **Keep favorites nearby.** Pin an item to the left panel. Click × to unpin it without deleting it.
- **Check before pasting.** Hover over a long entry or image to open a preview when needed. Click a row to paste, or Option-click to copy only.

This fork adds a separate favorites panel, hover previews, compact rows, capture filters and a configurable shortcut. It also checks the paste destination and avoids recentering the list during background refresh. The interface uses Chinese and English.

<details>
<summary>Dark mode, compact list, preview and preferences</summary>

![Dark appearance](docs/screenshots/dark-mode.png)
![Preview of a release checklist](docs/screenshots/preview.png)
<img src="docs/screenshots/compact.png" width="46%" alt="Compact history"> <img src="docs/screenshots/settings.png" width="46%" alt="Settings">

Screenshots use the app’s SwiftUI views with synthetic clips.
</details>

## Install

1. On **Apple silicon running macOS 14 or later**, download the [DMG or ZIP](https://github.com/jhln22/ClipHistory/releases/latest). Check the downloaded file with `shasum -a 256 <file>` against the release’s SHA256SUMS.txt.
2. Quit any other ClipHistory build. Keep a backup before replacing an older app of the same name. Drag ClipHistory into Applications and open it from there.
3. The release uses an ad-hoc signature and has no Apple notarization. macOS may block launch. Only if you trust the build, review the warning in **System Settings → Privacy & Security**. You can also build from source below.
4. Enable ClipHistory in **Privacy & Security → Accessibility** for automatic paste. Without access, select a clip and press ⌘V yourself.

**Upgrading from upstream or a development build?** This distribution has a separate bundle identifier, preferences and database. Old history stays in its original directory. No automatic migration is performed. Review exclusions before copying sensitive content. You may need to grant access again after an update.

## Keyboard and mouse

| Action | Control |
|---|---|
| Show history | ⇧⌘V by default |
| Move / jump five rows | ↑ ↓ / ⌥↑ ⌥↓ |
| Switch lists / toggle pin | Tab / ⌘P |
| Expand / go back | → / ← |
| Paste / copy only | Return or click / Option-click |
| Delete / dismiss | ⌘⌫ / Esc |

## Privacy

History is stored locally in SQLite without application-level encryption. Pause recording, exclude apps or disable individual capture types in Settings. Sensitive-item flags cannot identify every secret. Read [storage and deletion details](PRIVACY.md).

## Build and test

Use macOS 14+ with a Swift 6 toolchain. The release packages target Apple silicon. Other architectures have not been verified.

```sh
git clone https://github.com/jhln22/ClipHistory.git
cd ClipHistory
swift test
./scripts/build-app.sh
open ClipHistory.app
```

The build does not install the app. For a local signing identity set `CODE_SIGN_IDENTITY` explicitly. Run `./scripts/make-dmg.sh` to package the app in `dist/`.

[Architecture](docs/ARCHITECTURE.md) · [Performance measurements](docs/PERFORMANCE.md) · [Contributing](CONTRIBUTING.md) · [Report a vulnerability](SECURITY.md)

## Credits and licensing

Thank you to Nico Banegas for the original application. The upstream code retains its [MIT terms](LICENSES/MIT-upstream.txt). New contributions by jhln22 use [MITNC-1.0](LICENSE), a source-available license with exclusions affecting Anthropic and related parties. Commercial use is permitted for eligible parties subject to the terms. See [NOTICE](NOTICE) for provenance.
