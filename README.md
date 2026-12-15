# Slate

<p align="center">
  <img src="icon.png" alt="Slate app icon" width="128">
</p>

Slate is a native macOS workspace for tasks and notes. It combines fast capture,
project organization, Markdown writing and local-first storage in one calm
SwiftUI app.

<p align="center">
  <img src="Artifacts/Snapshots/dark-populated-today-inspector.png" alt="Slate Today view with task inspector" width="32%">
  <img src="Artifacts/Snapshots/dark-populated-notes.png" alt="Slate Markdown notes workspace" width="32%">
  <img src="Artifacts/Snapshots/dark-populated-statistics.png" alt="Slate statistics dashboard" width="32%">
</p>

## What Slate does

- **Capture quickly** — add tasks to Inbox, Today or a project, with priority,
  due dates, status and details.
- **Keep work organized** — projects, ordered task lists, tags, subtasks,
  bulk actions and drag-to-reorder.
- **Write in Markdown** — folders, favorites, edit/split/preview modes,
  note-to-task links and attachments.
- **Stay focused** — Inbox, Today, Upcoming, All Tasks (with list and Kanban
  views), and project views with real task counts and completion state.
- **Understand momentum** — completion statistics, streaks, project and
  priority breakdowns powered by Swift Charts.
- **Keep it local** — one SQLite library and managed attachment files, with
  backup/restore and Markdown export.
- **Work from the keyboard** — command palette, quick open, direct shortcuts
  and an in-app shortcut sheet.

Slate is deliberately local-first. It has no account, network dependency,
cloud sync or collaboration.

## Screens

The three screenshots above show the main work surfaces:

1. Today with the task inspector open
2. Markdown notes with edit and preview
3. Statistics from real completed-task activity

The app also includes a searchable command palette, project detail views,
settings and a persistent collapsible sidebar.

## Requirements

- macOS 14 Sonoma or later
- Swift 6 toolchain
- Full Xcode 16+ or the macOS Command Line Tools
- No third-party packages or network access required to build

## Quick start

```bash
git clone <this repository> slate
cd slate

make build        # debug build of every target
make test         # run the Swift Testing suite
make app          # build build/Slate.app
make run          # build and open the app
```

You can also open `Package.swift` in Xcode and run the `Slate` scheme.

Settings open inside the current window with `⌘,`.

The in-app brand mark follows the selected appearance: the original artwork in
dark mode and its inverted counterpart in light mode.

### Development commands

```bash
make snapshots    # render real SwiftUI snapshots to Artifacts/Snapshots
make icon         # regenerate Resources/AppIcon.icns
make clean        # remove build products
make clean-db     # close Slate and remove its database and attachments
```

## Project layout

```text
Package.swift
Sources/
  SlateCore/                 Domain, application model and persistence
  SlateUI/                   SwiftUI design system, navigation and features
  Slate/
    SlateApp.swift           App lifecycle, scene and commands
Tools/
  SlateSnapshot/             Off-screen UI renderer
  SlateTestRunner/           Swift Testing runner for CLT-only machines
Tests/SlateCoreTests/        Domain, persistence and application tests
scripts/                     App bundle and icon generation
Resources/                 Info.plist and AppIcon.icns
Artifacts/Snapshots/       Generated UI review images
```

## Architecture

```text
Slate executable
  └── SlateUI
        └── SlateCore
              └── SQLite3 / FileManager
```

- `SlateCore` is Foundation-only. It owns domain values, repository protocols,
  SQLite persistence, the attachment store and `WorkspaceModel`.
- `SlateUI` owns SwiftUI views, navigation, design tokens and reusable
  components. It reads and mutates the workspace through `WorkspaceModel`.
- `Slate` is the executable shell. It owns app lifecycle, scenes, commands and
  platform integration.
- `NavigationModel` persists sidebar selection and view state through
  `UserDefaults`.
- `AppDependencies` is the composition root for repositories, paths and the
  SQLite database.

## Data and storage

Everything is stored under:

```text
~/Library/Application Support/Slate/
  library.sqlite
  library.sqlite-wal
  library.sqlite-shm
  Attachments/
    <attachment-uuid>/<sanitised-file-name>
```

The database uses normalized tables, foreign keys, WAL journaling and additive
migrations. Attachments are copied into the managed store and referenced by
relative paths.

The Data settings pane can:

- reveal the library and attachment folders
- copy the library path
- check SQLite integrity
- export a portable backup
- restore by merging or replacing the library
- export notes as Markdown

## Keyboard shortcuts

Slate uses a VS Code-style command palette and quick-open flow.

| Action | Shortcut |
| --- | --- |
| Command palette | `⇧⌘P` |
| Go to anything | `⌘P` |
| Keyboard shortcuts | `⌘/` |
| New task | `⌘N` |
| New note | `⇧⌘N` |
| New project | `⌥⌘N` |
| Search workspace | `⌘K` |
| Toggle sidebar | `⌘B` |
| Toggle task inspector | `⌘J` |
| Inbox / Today / Upcoming | `⌘1` / `⌘2` / `⌘7` |
| Projects / All Tasks / Statistics / Notes | `⌘3` / `⌘4` / `⌘5` / `⌘6` |
| Settings | `⌘,` |

Inside the command palette, use `↑` / `↓` to move, `↵` to run and `esc` to
close.

## Testing

```bash
make test
# equivalent to:
swift run SlateTestRunner
```

The suite uses Swift Testing and runs against temporary libraries. It covers
domain rules, persistence, migrations, relationships, attachments,
recurrence, reminders, workspace counts, search, saved filters, bulk actions,
undo, backup/restore and relaunch persistence.

The test runner exists because this repository supports a Command Line Tools
only environment without the XCTest launcher. With full Xcode, the same suites
can be run through a `.testTarget`.

## Current limitations

- No iCloud sync, collaboration or account system
- No UI automation target in the Command Line Tools environment
- The app bundle is ad-hoc signed and not sandboxed or notarized
- Accessibility and keyboard-focus behavior have not had a full end-to-end audit
- Reminders require notification permission and scheduling is local to the
  current Mac

## Development

See [DEVELOPMENT.md](DEVELOPMENT.md) for module boundaries, persistence rules,
schema migrations, testing conventions, snapshot review and packaging.

## License

Copyright © 2026 Slate. All rights reserved.
