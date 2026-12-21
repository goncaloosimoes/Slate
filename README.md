<div align="center">

<img src="Resources/AppIcon.png" alt="Slate app icon" width="128">

**A quieter place to get things done.**

Native macOS workspace for tasks, notes and momentum — kept locally on your Mac.

<img src="Artifacts/Snapshots/dark-populated-today-inspector.png" alt="Slate task workspace with an open task inspector" width="920">

</div>

Slate combines fast capture, project organization, plain-text notes with
syntax-highlighted code blocks and local-first storage in one focused SwiftUI
app. No account, network dependency, cloud sync or collaboration layer is
required.

## What Slate brings together

| | |
| --- | --- |
| **Capture** | Inbox, Today, Upcoming and quick keyboard entry |
| **Organize** | Projects, ordered lists, tags, subtasks and bulk actions |
| **Write** | Plain-text notes with folders, favorites, attachments, inline code and syntax-highlighted code blocks |
| **Plan** | Monthly calendar with task filtering and drag-to-reschedule |
| **Understand** | Completion statistics, streaks and project breakdowns |
| **Stay local** | SQLite library, managed attachments and portable backup |

## In the app

<div align="center">

<img src="Artifacts/Snapshots/dark-populated-notes.png" alt="Slate notes workspace with a syntax-highlighted code block" width="49%">
<img src="Artifacts/Snapshots/dark-populated-calendar.png" alt="Slate monthly calendar" width="49%">

</div>

- **Today** keeps due work and the task inspector close together.
- **Notes** pairs folders, a searchable note list and a focused editor with
  fenced code blocks in JetBrains Mono, language-aware syntax highlighting,
  inline code, and customizable body typography (font, size and line spacing)
  under **Settings → Appearance → Notes**.
- **Calendar** turns scheduled tasks into a full monthly view.
- **Statistics** uses real completed-task activity to show momentum.
- **Command palette** and quick-open keep the whole workspace within reach.

## Quick start

### Requirements

- macOS 14 Sonoma or later
- Swift 6 toolchain
- Full Xcode 16+ or the macOS Command Line Tools
- No third-party packages or network access

### Build and run

```bash
git clone https://github.com/goncaloosimoes/Slate.git slate
cd slate

make build        # debug build of every target
make test         # Swift Testing suite
make app          # build build/Slate.app
make run          # build and open the app
```

You can also open `Package.swift` in Xcode and run the `Slate` scheme.

JetBrains Mono is bundled with the app, so code blocks render consistently
without installing any fonts.

## Keyboard-first

| Action | Shortcut |
| --- | --- |
| Command palette | `⇧⌘P` |
| Go to anything | `⌘P` |
| New task | `⌘N` |
| New note | `⇧⌘N` |
| New project | `⌥⌘N` |
| Search workspace | `⌘K` |
| Toggle sidebar | `⌘B` |
| Toggle task inspector | `⌘J` |
| Inbox / Today / Upcoming | `⌘1` / `⌘2` / `⌘7` |
| Projects / All Tasks / Statistics / Notes | `⌘3` / `⌘4` / `⌘5` / `⌘6` |
| Settings | `⌘,` |

## Local data

The library lives under:

```text
~/Library/Application Support/Slate/
  library.sqlite
  library.sqlite-wal
  library.sqlite-shm
  Attachments/
```

SQLite uses foreign keys, WAL journaling and additive migrations. Attachments
are copied into the managed store and referenced by relative paths.

The Data settings pane can:

- reveal the library and attachment folders
- copy the library path
- check SQLite integrity
- export a portable backup
- restore by merging or replacing the library
- export notes as plain text

## Architecture

```text
Slate executable
  └── SlateUI
        └── SlateCore
              └── Foundation / SQLite3 / FileManager
```

- **SlateCore** owns domain values, repositories, SQLite persistence,
  attachments and `WorkspaceModel`.
- **SlateUI** owns SwiftUI views, navigation, design tokens, the note syntax
  highlighter and bundled resources such as JetBrains Mono.
- **Slate** owns app lifecycle, scenes, commands and platform integration.
- **Tools** contain the off-screen snapshot renderer and Command Line Tools
  test runner.

## Development

```bash
make snapshots    # render real SwiftUI snapshots
make icon         # regenerate Resources/AppIcon.icns
make clean        # remove build products
make clean-db     # remove the live Slate library and attachments
```

The test suite uses Swift Testing and runs against temporary libraries. It
covers domain rules, persistence, migrations, relationships, attachments,
recurrence, reminders, workspace counts, search, bulk actions, undo,
backup/restore and relaunch persistence.

See [DEVELOPMENT.md](DEVELOPMENT.md) for module boundaries, persistence rules,
schema migrations, UI review and packaging.

## Current limitations

- No iCloud sync, collaboration or account system
- No UI automation target in the Command Line Tools environment
- Ad-hoc signed and not sandboxed or notarized
- Reminders require notification permission and run locally on the Mac

## License

Copyright © 2026 Slate. All rights reserved.
