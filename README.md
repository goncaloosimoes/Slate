# Slate

A native macOS workspace for tasks and notes, built with SwiftUI. Slate aims for
the structure of a serious task manager, the calm of a writing app, and the
speed of something that belongs on macOS.

**Phase 1 — Foundation & Architecture is complete.** The app shell, design
system, navigation, persistence layer, settings and test foundation are in
place. Task and note editing is intentionally **not** implemented yet; the
screens are honest empty states, not mock data.

```
┌──────────────────────────────────────────────────────────────┐
│  Slate      Inbox / Today / Projects / All Tasks / …         │
│  ───────    ───────────────────────────────────────────────  │
│  Inbox  3   Capture anything. Organize it later.             │
│  Today  1                                                    │
│  Projects                                                   │
│    Orbit                              [ illustrated empty  │
│  All Tasks                           state, no fake rows ]  │
│  Statistics                                                  │
│  Notes                                                       │
│                                                              │
│  Settings                                                    │
└──────────────────────────────────────────────────────────────┘
```

## Highlights

- **Native and self-contained.** Swift 6, SwiftUI, Observation and SQLite3.
  No runtime third-party dependencies.
- **Dark-first design system.** A complete dark and light palette, five accent
  colours, typography, spacing, radii, motion tokens and reusable components.
- **Persistent, collapsible sidebar.** Inbox, Today, Projects, All Tasks,
  Statistics and Notes. Selection, collapse state and project expansion are
  remembered between launches.
- **A real local library.** Normalised SQLite schema with migrations, foreign
  keys, WAL journaling and attachment files stored beside the database, not
  inside it.
- **Settings that stick.** Appearance, accent, startup view, sidebar behaviour,
  deletion confirmation and a live data inspector with an integrity check.
- **Fast, VS Code-style keyboard flow.** A fuzzy command palette (`⇧⌘P`), go to
  anything (`⌘P`), direct section shortcuts and an in-app shortcuts sheet
  (`⌘/`), all backed by one shortcut registry.
- **Tested foundation.** 27 unit tests cover the domain, repositories,
  relationships, attachment safety, workspace summaries and relaunch
  persistence.

## Requirements

- macOS 14 (Sonoma) or later.
- Swift 6 toolchain. The project builds with either a full Xcode 16+ install or
  the Command Line Tools.
- No package dependencies or network access are required to build.

## Quick start

```bash
git clone <this repository> slate
cd slate

make build        # debug build of every target
make test         # run the unit-test suite
make app          # build build/Slate.app (release)
make run          # build and open the app
```

You can also open `Package.swift` directly in Xcode and run the **Slate**
scheme. The settings window is available with `⌘,`.

Development tooling:

```bash
make snapshots    # render the real SwiftUI hierarchy to Artifacts/Snapshots
make icon         # regenerate Resources/AppIcon.icns from the vector script
make clean        # remove build products
```

## Project layout

```
Package.swift
Sources/
  SlateCore/                 Foundation only — no SwiftUI
    Domain/                  Projects, tasks, subtasks, tags, notes, folders,
                             attachments, recurrence, reminders, rules
    Persistence/             SQLite wrapper, migrations, repositories,
                             attachment store, composition root
    Application/             WorkspaceModel — the observable app façade
  SlateUI/                   SwiftUI presentation layer
    DesignSystem/            Palette, typography, spacing, motion, components
    Navigation/              Sidebar, content router, persisted navigation
    Features/                Page scaffold and Phase 1 empty states
    Settings/                General, Appearance, Data and About panes
    App/                     RootView, launch and failure states
  Slate/                     Executable: app lifecycle, scenes, commands
Tests/SlateCoreTests/        Swift Testing suites and shared fixtures
Tools/
  SlateSnapshot/             Off-screen renderer used for UI review
  SlateTestRunner/           Test host for CLT-only machines
scripts/                     Icon and .app bundle generation
Resources/                   Info.plist and AppIcon.icns
```

## Architecture

Slate is layered so that storage and UI can evolve independently:

```
Slate (executable)
  └── SlateUI (SwiftUI, navigation, design system)
        └── SlateCore (domain + application + persistence)
              └── SQLite3 / FileManager
```

- **Domain** types are plain `struct`/`enum` values with stable `UUID`s,
  timestamps and explicit methods for state transitions (complete, reopen,
  next recurrence, validate). They never import SwiftUI.
- **Repositories** are protocols in `SlateCore/Persistence`. SQLite
  implementations live behind those protocols, so a future sync engine or
  alternate store can be added without touching views.
- **`AppDependencies`** is the composition root. It opens the database, runs
  migrations and wires repositories, the attachment store and paths.
- **`WorkspaceModel`** is the single `@MainActor @Observable` façade used by the
  UI. It owns load state, sidebar counts, projects and note-folder trees.
- **`NavigationModel`** owns persisted navigation state and is injected into the
  view tree. Views read it from the environment and mutate it through methods.
- **Design system** values are accessed through `SlateTheme` in the SwiftUI
  environment. Feature code uses semantic tokens (`palette.textSecondary`,
  `SlateSpacing.lg`, `SlateFont.body`) instead of ad-hoc colours and sizes.

## Data and storage

Everything lives in one local library:

```
~/Library/Application Support/Slate/
  library.sqlite
  library.sqlite-wal
  library.sqlite-shm
  Attachments/
    <attachment-uuid>/<sanitised-file-name>
```

- The database is normalised across `projects`, `task_lists`, `tasks`,
  `subtasks`, `tags`, `task_tags`, `note_folders`, `notes`, `note_tasks`,
  `attachments`, `recurrence_rules` and `reminders`.
- Relationships use `ON DELETE SET NULL` or `ON DELETE CASCADE` deliberately.
  Deleting a project never deletes its tasks or notes; deleting a note does
  remove its attachment metadata, and the attachment file is removed through
  the store.
- Folder moves reject cycles. Deleting a folder preserves its notes and
  promotes child folders rather than destroying content.
- Attachments are copied into the library and referenced by **relative** paths.
  Traversal attempts (`../`, absolute paths, empty paths) are rejected.
- SQLite runs with foreign keys on and WAL journaling. Schema version is tracked
  with `PRAGMA user_version`; migrations are idempotent and additive.
- The **Data** settings pane shows real paths and sizes, can reveal the folder,
  copy the path, and run `PRAGMA integrity_check`.

## Design

- **Default appearance:** dark. Light and system-following modes are complete.
- **Default accent:** Iris. Ocean, Moss, Amber and Rose are available.
- The palette is defined in `SlateUI/DesignSystem/Theme.swift`; every surface,
  border, text level and accent tint has a light and dark value.
- Shared components include brand mark, project glyph, sidebar rows, buttons,
  cards, badges, progress bars, text fields, search fields, settings rows and
  empty states.
- Empty states are first-class: each section explains what will appear there,
  without invented tasks, numbers or charts.
- Window chrome is a hidden title bar with explicit drag regions, so the sidebar
  and page headers can carry the layout.

## Keyboard shortcuts

Slate follows the muscle memory of VS Code: a command palette for actions and a
quick-open for destinations. Both are fuzzy searchable, keyboard driven and
share the same shortcut registry as the menus and the in-app cheat sheet.
Inside the palette use `↑` / `↓` to move, `↵` to run, `esc` to close and
`⌘P` / `⇧⌘P` to switch between Go to and Commands.

| Action | Shortcut |
| --- | --- |
| Command Palette | `⇧⌘P` |
| Go to Anything (views, projects,  tasks, notes) | `⌘P` |
| Keyboard shortcuts sheet | `⌘/` |
| New Task | `⌘N` |
| New Note | `⇧⌘N` |
| New Project | `⌥⌘N` |
| Search Workspace | `⌘K` |
| Toggle Sidebar | `⌘B` |
| Toggle Task Inspector | `⌘J` |
| Inbox | `⌘1` |
| Today | `⌘2` |
| Projects | `⌘3` |
| All Tasks | `⌘4` |
| Statistics | `⌘5` |
| Notes | `⌘6` |
| Settings | `⌘,` |

## Testing

```bash
make test
# equivalent to: swift run SlateTestRunner
```

The suite uses **Swift Testing** and runs against temporary libraries; it never
touches your real data. It covers domain transitions, time-zone-aware day
boundaries, validation, recurrence, folder trees, repository round-trips,
relationship cascades, attachment path safety, workspace counts and
close/reopen persistence.

> **Toolchain note:** this machine has Command Line Tools only. `swift test`
> requires XCTest and the `xctest` launcher, which are not installed. The test
> suites therefore live in a regular library target and are executed by the tiny
> `SlateTestRunner` target using Swift Testing's own entry point. With full
> Xcode, the target can be switched back to `.testTarget` without changing the
> tests. See `DEVELOPMENT.md` for details.

## Limitations (deliberate, Phase 1)

- No create/edit/delete UI yet for tasks, projects, notes or attachments. The
  data layer is ready; the screens are empty states.
- No Markdown editor or rendered note view yet.
- No task list view, filtering, search, drag-and-drop or statistics charts yet.
- Reminders and recurrence rules are modelled and persisted but not scheduled
  with UserNotifications.
- Statistics are not fabricated; the section waits for real activity.
- Single local library. No iCloud sync, collaboration or import/export.
- UI automation tests are not available with this toolchain. UI is reviewed via
  the off-screen snapshot tool and manual launch.
- The `.app` bundle is ad-hoc signed and not sandboxed/notarised. It is intended
  for local development, not distribution.
- Accessibility and keyboard-focus behaviour are considered in component
  design but have not been audited end-to-end.

## Phase 2 (not started)

Phase 1 stops here on purpose. The next phase can build on the existing
foundation without rework:

1. Task capture and editing: quick add, inline rename, details, priority, due
   dates, subtasks, tags, project/list assignment.
2. Project and list management: create, edit, archive, reorder, project detail
   with tasks and notes.
3. Notes: folder navigation, Markdown editor and preview, favourites, note/task
   links, attachment UI.
4. Today/Inbox/All Tasks views with grouping, filtering and search.
5. Statistics from real completed-task data, with Swift Charts.
6. Recurrence engine, notification scheduling and permission handling.
7. Bulk actions, undo, drag-and-drop, keyboard navigation and a UI test target
   in a full-Xcode environment.

## License

Copyright © 2026 Slate. All rights reserved.
