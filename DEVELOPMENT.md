# Developing Slate

This guide covers the current engineering setup, module boundaries, persistence
rules and conventions for extending Slate.

## Toolchain

| Item | Value |
| --- | --- |
| Language | Swift 6 toolchain, targets compiled in Swift 5 language mode |
| UI | SwiftUI + Observation |
| Persistence | SQLite3 through `libsqlite3`, no ORM |
| Minimum OS | macOS 14 Sonoma |
| Package manager | Swift Package Manager |
| Runtime dependencies | None |

### Command Line Tools

The package supports a Command Line Tools only environment. Two toolchain
constraints shape the setup:

1. SwiftData's compiler plug-in and Core Data's model compiler are unavailable,
   so Slate uses a native SQLite layer.
2. XCTest and the `xctest` launcher are unavailable, so Swift Testing suites
   compile as a regular library and run through `SlateTestRunner`.

The test target uses framework search paths and rpaths only when standalone
Testing.framework is present. The package is therefore intended for this
repository, not as a reusable dependency.

### Common commands

```bash
make build                                  # debug build
swift build --target SlateCore              # fast core build
make test                                   # Swift Testing suite
swift run SlateSnapshot Artifacts/Snapshots
make app                                    # release .app bundle
make run                                    # build and open
```

Release builds use whole-module optimization and can take longer on a
Command Line Tools machine.

## Module boundaries

```text
Slate executable
  └── SlateUI
        └── SlateCore
              └── Foundation / Observation / SQLite3
```

### SlateCore

`SlateCore` must not import SwiftUI or AppKit. It owns:

- domain structs and enums
- repository protocols and SQLite implementations
- schema migrations
- attachment file storage
- `AppDependencies`
- `WorkspaceModel`

### SlateUI

`SlateUI` owns SwiftUI views, navigation, design tokens and reusable components.
It may read `SlateCore` types but must not open SQLite or touch files directly.

Feature views mutate the workspace through `WorkspaceModel`. Keep local draft
state in a view or a small `@MainActor @Observable` view model when it is
specific to one screen.

### Slate executable

`Slate` owns app lifecycle, scenes, commands, notification integration and
composition. `AppBootstrap` creates `AppDependencies.live()`, `WorkspaceModel`
and the shared `NavigationModel`.

Tools (`SlateSnapshot`, `SlateTestRunner`) may import the app modules but are
never bundled into the app.

## Application model

`WorkspaceModel` is `@MainActor @Observable`. It is the app-facing facade used
by views. It owns:

- load and failure state
- projects, tasks, notes, folders and saved filters
- sidebar counts and workspace search
- task, note, project and attachment mutations
- undo history
- statistics and backup/restore

Use a purpose-built `WorkspaceModel` method for mutations. Do not query
repositories from views.

`NavigationModel` is also `@MainActor @Observable`. It persists selection,
sidebar collapse and project expansion through `UserDefaults`. Use its methods
instead of mutating navigation properties directly.

## Persistence

### Library location

`AppPaths.live()` resolves to:

```text
~/Library/Application Support/Slate/
  library.sqlite
  library.sqlite-wal
  library.sqlite-shm
  Attachments/
```

The root and attachment directories are created with `0700` permissions.
`AppPaths.temporary()` is used by tests and the snapshot tool.

### Schema

The current schema version is 2. Version 1 creates the core workspace tables;
version 2 adds saved filters.

| Table | Purpose / deletion behavior |
| --- | --- |
| `projects` | Project metadata and archive state |
| `task_lists` | Ordered project lists |
| `tasks` | Task fields, status and placement |
| `subtasks` | Ordered task checklist |
| `tags`, `task_tags` | Many-to-many task tags |
| `note_folders` | Self-referencing folder hierarchy |
| `notes` | Plain text body and note placement |
| `note_tasks` | Many-to-many note/task links |
| `attachments` | File metadata and relative path |
| `recurrence_rules` | Optional recurring task rule |
| `reminders` | Optional pending reminder |
| `saved_filters` | Smart-view criteria and ordering |

All primary keys are UUID strings. Timestamps are `REAL` seconds since 1970.
Sort order is also `REAL`, allowing drag-to-reorder insertion without
renumbering the full list.

### SQLite setup

`SQLiteDatabase`:

- opens read-write/create
- enables `PRAGMA foreign_keys = ON`
- enables WAL journaling for on-disk databases
- exposes typed binds, row decoding, transactions and integrity checks
- serializes access internally

Migrations are versioned through `PRAGMA user_version`. `SchemaMigrator` rejects
a database newer than the app understands.

To change the schema:

1. Increment `SchemaMigrator.currentVersion`.
2. Append additive statements for the next version.
3. Update row mappers and repository implementations.
4. Add round-trip, relationship and migration tests.
5. Never rewrite a shipped migration in place.

### Attachments

`FileAttachmentStore` is the only code allowed to write attachment files.

- Relative paths must be non-empty, relative and contained by the store.
- File names are sanitized while `originalName` is preserved.
- Files are copied to `<root>/<UUID>/<name>`.
- The containing directory is removed when its final file is deleted.

Never store an absolute path. Never delete an attachment file without going
through the store.

### Repository conventions

Repositories are protocols in `SlateCore/Persistence`. SQLite implementations
are behind those protocols.

When adding an entity:

1. Add the domain value in `SlateCore/Domain`.
2. Add tables and indexes in `SchemaMigrator`.
3. Add mappers and repository methods.
4. Expose the repository through `AppDependencies`.
5. Add round-trip, constraint and relationship tests.

Writes that span several tables, such as task + subtasks + tags or note + task
links, must run in one transaction.

## Presentation conventions

### Design system

Use semantic tokens instead of raw colors or magic values:

- `theme.palette.background`, `.sidebar`, `.surface`, `.raised`, `.hover`
- `theme.palette.textPrimary`, `.textSecondary`, `.textTertiary`,
  `.textDisabled`
- `theme.accent`, `theme.accentSoft`
- `SlateFont.*`, `SlateSpacing.*`, `SlateRadius.*`, `SlateLayout.*`,
  `SlateMotion.*`

`RootView` resolves the theme once and injects it into the app. Settings
resolves the same theme and injects it into the settings sheet.

Reusable components live in `SlateUI/DesignSystem`: buttons, cards, inputs,
sidebar rows, indicators, empty states, brand mark and project glyph.

### Navigation

To add a destination:

1. Extend `SidebarSelection`, its storage value and `ContentRouter`.
2. Add the sidebar row in `SidebarView`.
3. Add a shortcut in `SlateShortcut` if it needs one.
4. Update `SlateCommands` and the command palette catalogue.
5. Update `StartupView` only if the destination is valid at launch.

Persisted selections are reconciled against real projects after load.

### Windows and chrome

The app uses `.windowStyle(.hiddenTitleBar)`. `WindowDragArea()` supplies drag
regions around page and sidebar headers.

Settings is an in-window sheet, not a second app window. `⌘,`, the sidebar
button and the command palette all call `NavigationModel.presentSettings()`.

All Tasks includes a List/Kanban view switch. Its Kanban columns use
`TaskStatus` and mutate tasks through
`WorkspaceModel.setTaskStatus`; drag-and-drop also calls
`WorkspaceModel.reorderTask` to preserve column order.

Calendar is a `SidebarSelection` destination routed by `ContentRouter`. It
groups scheduled `TaskItem` values by `dueAt`, edits dates through
`WorkspaceModel.updateTask`, and uses `TaskCalendar` for deterministic grouping
and date moves.

### Empty states

Empty states remain first-class. They explain the zero-data case without
inventing tasks, counts or charts. Replace the relevant empty state only when
the real feature is implemented.

## Preferences

Keys are centralized in `PreferenceKeys`:

| Key | Type | Default |
| --- | --- | --- |
| `appearance.mode` | `AppearanceMode` raw value | `dark` |
| `appearance.accent` | `AccentChoice` raw value | `iris` |
| `startup.view` | `StartupView` raw value | `inbox` |
| `startup.restoreLastView` | Bool | `true` |
| `behavior.confirmDeletions` | Bool | `true` |
| `ui.sidebarCollapsed` | Bool | `false` |
| `ui.sidebarSelection` | stable string | startup view |
| `ui.projectsExpanded` | Bool | `true` |
| `notes.fontFamily` | `NoteFontFamily` raw value | `system` |
| `notes.fontSize` | Double (pt) | `13` |
| `notes.lineSpacing` | `NoteLineSpacing` raw value | `comfortable` |

`NavigationModel` reads startup and navigation keys. Views use `@AppStorage`
for appearance, accent, note typography and behavior preferences.

### Note editor

The note editor wraps an `NSTextView` built with TextKit 1 so a custom
`NSLayoutManager` can paint rounded backgrounds behind fenced code blocks.
`NoteSyntaxHighlighter` reparses the text on edits and applies JetBrains Mono
plus token colors to code, while the body uses the note typography
preferences. JetBrains Mono files live in `Sources/SlateUI/Resources/Fonts`
and are registered from `Bundle.module` on first use.


## Testing

Tests use Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`,
`#require`). Fixtures live in `Tests/SlateCoreTests/TestSupport.swift`.

Rules:

- Never test against the real application library.
- Prefer in-memory SQLite for repository tests.
- Use temporary directories for file and persistence tests.
- Inject calendar and now values for time-dependent logic.
- Assert exact timestamps and UUIDs.
- Cover relationship contracts when schema or deletion behavior changes.

Run:

```bash
make test
# equivalent:
swift run SlateTestRunner
```

A passing run ends with `Test run with N tests in M suites passed`.

## UI review

`Tools/SlateSnapshot` renders the real SwiftUI hierarchy off-screen at 2× and
writes PNGs to `Artifacts/Snapshots`.

```bash
make snapshots
```

The tool covers the main workspace views, settings panes, alternate theme,
alternate accent and collapsed sidebar. It uses an ephemeral library and
`NSApplication` in prohibited-activation mode.

When changing a screen:

1. Run `make snapshots`.
2. Inspect the affected PNGs.
3. Check light/dark behavior and the selected accent.
4. Verify keyboard focus and empty states where applicable.

The snapshot tool writes development-only appearance and startup preferences
to the standard defaults domain.

## Packaging

`scripts/build-app.sh [debug|release]`:

1. builds the `Slate` product,
2. assembles `build/Slate.app/Contents/{MacOS,Resources}`,
3. copies `Resources/Info.plist` and `Resources/AppIcon.icns`,
4. copies the `Slate_SlateUI.bundle` resources,
5. writes `PkgInfo`,
6. ad-hoc signs the bundle.

Bundle identity is `dev.slate.app`. Storage folder name comes from
`AppBrand.storageFolderName`.

Replace the root `icon.png` source and run `make icon` to regenerate
`Resources/AppIcon.icns`. Rebuild the app bundle afterward so the new icon is
copied into `build/Slate.app`.

The in-app mark uses `Sources/SlateUI/Resources/SlateIconDark.png` in dark mode
and `SlateIconLight.png` in light mode. Keep the light resource as a true
color inversion of the dark source.

Before distribution, add a Developer ID signature, sandbox entitlements,
notarization and a hardened runtime.

## Continuous integration

- `.github/workflows/ci.yml` runs on pushes to `main` and pull requests: builds
  every target, runs `SlateTestRunner`, packages the release app bundle and
  uploads it as a workflow artifact.
- `.github/workflows/release.yml` runs on `v*` tags (or manually via workflow
  dispatch): tests, builds and zips `Slate.app`, uploads it as an artifact and
  attaches it to the GitHub release for the tag.

## Debugging data

- Real library: `~/Library/Application Support/Slate/`
- Integrity: Settings → Data → Check Integrity
- Schema version:
  `sqlite3 ~/Library/Application\ Support/Slate/library.sqlite 'PRAGMA user_version;'`
- Start clean: quit Slate and move the `Slate` folder aside
- Snapshot output and the built app are ignored by git

## Extending Slate

- Prefer behavior on `WorkspaceModel` and repositories over persistence in
  views.
- Preserve deletion contracts: projects and folders are containers, not owners
  of user writing.
- Add migrations additively and test them.
- Keep domain values independent of SwiftUI.
- Use existing design-system components and semantic tokens.
- Add tests for behavior changes, especially relationship and cascade changes.
- Add a UI test target only in a full-Xcode environment.
