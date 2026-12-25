# Architecture

A single SwiftPM executable uses AppKit for window management and SwiftUI for views. The package uses Swift 6 tools in Swift 5 language mode.

| Directory under Sources/ClipHistory | Responsibility |
|---|---|
| App | Menu bar, settings, login item, lifecycle and callbacks |
| Core | Pasteboard sampling, data types, thumbnail generation and SQLite |
| Services | Carbon hotkey and targeted paste |
| Panels | Selection, search, paging, floating windows and preview placement |
| Views | SwiftUI rows, native search field and preferences |

A change in pasteboard count triggers filtering and capture. The store deduplicates and trims unpinned rows. The panel loads ordered IDs and 48 previews per page. Query changes invalidate stale search results. Keyboard navigation requests scrolling explicitly. A new row can shift a selected index without requesting a scroll.

On selection the app reads the original, updates the pasteboard and checks the destination before synthesizing ⌘V. Option-click stops after the pasteboard write. Automatic paste can be cancelled if the destination or clipboard changes.
