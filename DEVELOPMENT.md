# Developing Slate

This document covers the engineering setup, architecture rules, data model and
the conventions to follow when extending Slate. It is written for Phase 1 (the
foundation) and for whoever picks up Phase 2.

## 1. Toolchain

| Item | Value |
| --- | --- |
| Language | Swift 6 toolchain, targets compiled in Swift 5 language mode |
| UI | SwiftUI + Observation |
| Persistence | SQLite3 (`libsqlite3`), no ORM |
| Minimum OS | macOS 14.0 (Sonoma) |
| Package manager | Swift Package Manager |
| Runtime dependencies | none |

### This machine: Command Line Tools only

There is no full Xcode installation and no `xcodebuild` on the development
machine used for Phase 1. Two consequences shaped the project:

1. **SwiftData is unavailable.** The `SwiftDataMacros.PersistentModelMacro`
   compiler plug-in is missing from the Command Line Tools installation, and
   the Core Data model compiler (`momc`) is also absent. A native SQLite layer
   was chosen instead of depending on a toolchain component that cannot build
   here. The repository abstractions keep the decision reversible.
2. **XCTest is unavailable.** `swift test` requires XCTest and the `xctest`
   launcher, neither of which ships with these tools. Swift Testing *is*
   present. The `SlateCoreTests` suites therefore compile as a normal library,
   and `Tools/SlateTestRunner` calls Swift Testing's entry point directly:

   ```bash
   swift run SlateTestRunner
   ```

   `Package.swift` conditionally adds the CLT framework search paths and rpaths
   used by Swift Testing. With full Xcode these flags are unnecessary; restore
   `SlateCoreTests` as a `.testTarget` and run `swift test` normally.

The package uses `unsafeFlags` for those test-only search paths, so it is not
intended to be consumed as a dependency by other packages.

### Common commands

```bash
swift build                     # debug build, all targets
swift build --target SlateCore  # fast domain/persistence loop
swift run SlateTestRunner       # unit tests
swift run SlateSnapshot Artifacts/Snapshots
./scripts/build-app.sh release  # build/Slate.app
open build/Slate.app
```

`make` wrappers exist for all of the above. Release builds use whole-module
optimisation and can take noticeably longer on CLT-only machines.

## 2. Module boundaries

```
Slate  ──▶ SlateUI ──▶ SlateCore ──▶ Foundation, Observation, SQLite3
```

Dependency rules:

- `SlateCore` **must not import SwiftUI or AppKit**. It owns domain values,
  persistence and the observable application model.
- `SlateUI` owns SwiftUI, navigation, design tokens and every view. It may read
  `SlateCore` types but must not open SQLite or touch files directly.
- `Slate` is the executable shell: app lifecycle, scenes, commands, settings
  window, and the only place that composes `AppDependencies.live()`.
- Tools (`SlateSnapshot`, `SlateTestRunner`) may import `SlateCore`/`SlateUI`
  but are never bundled into the app.

### Application model

`WorkspaceModel` is `@MainActor @Observable`. It is the only object feature
views should mutate. It exposes:

- `state`: `.loading`, `.ready` or `.failed(message)`
- `projects`, `folderTrees`, `counts`
- `loadIfNeeded()`, `retry()`, `refresh()`, `verifyDatabase()`, `shutdown()`

After any mutation in Phase 2, call `workspace.refresh()` (or a richer
purpose-built method) rather than reading repositories from a view.

`NavigationModel` is also `@MainActor @Observable`. It persists its own
selection, sidebar collapse and project expansion via `UserDefaults`. Views get
it from the environment. Use `select`, `toggleSidebar`, `setSidebarCollapsed`
and `reconcile(with:)` instead of writing its properties directly.

## 3. Persistence

### Files

`AppPaths.live()` resolves to:

```
~/Library/Application Support/Slate/
  library.sqlite
  Attachments/
```

The root and attachment directories are created with `0700` permissions.
`AppPaths.temporary()` is used by tests and the snapshot tool.
`AppDependencies.ephemeral()` removes its temporary library on deinit.

### Schema

Schema version 1 contains:

| Table | Purpose / deletion behaviour |
| --- | --- |
| `projects` | Project metadata. Archiving is a flag, not a delete. |
| `task_lists` | Ordered lists inside a project. `ON DELETE CASCADE` from projects. |
| `tasks` | Core task. Project/list references are `NULL` when those rows are deleted. |
| `subtasks` | Ordered checklist under a task. `ON DELETE CASCADE` from tasks. |
| `tags`, `task_tags` | Many-to-many tags. Join rows cascade from both sides. |
| `note_folders` | Self-referencing hierarchy. Parent deletion sets children's `parent_id` to `NULL`. |
| `notes` | Markdown body. Folder/project deletion sets the reference to `NULL`; notes survive. |
| `note_tasks` | Many-to-many note ↔ task links; cascades from either side. |
| `attachments` | File metadata + relative path. Cascades from note/task; the file itself is managed separately. |
| `recurrence_rules` | One optional rule per task (`task_id` unique), cascades with the task. |
| `reminders` | One optional reminder per task, cascades with the task. |

All primary keys are UUID strings, all timestamps are `REAL` seconds since
1970, and entity tables carry `created_at` / `updated_at`. Sort order uses
`REAL` so future drag-and-drop can insert between rows without renumbering.

### SQLite setup

`SQLiteDatabase`:

- opens the database read-write/create,
- enables `PRAGMA foreign_keys = ON`,
- enables WAL (`PRAGMA journal_mode = WAL`) for on-disk databases,
- exposes typed binds, row decoding, transactions and `PRAGMA integrity_check`,
- serialises access internally (the app is single-process, but tests and the
  snapshot tool may overlap).

Migrations are versioned through `PRAGMA user_version`. `SchemaMigrator` is
idempotent (`IF NOT EXISTS`) and refuses to open a library newer than the app
understands. To change the schema:

1. Increment `SchemaMigrator.currentVersion`.
2. Append verbose, additive migration statements for versions `N → N+1`;
   never rewrite an existing shipped migration.
3. Update the row mappers and repository tests.
4. Add a migration test that opens a v(N) fixture and verifies v(N+1).

### Attachments

`FileAttachmentStore` is the only code allowed to write attachment files. It:

- validates that a relative path is not absolute, empty or escaping the store,
- sanitises file names for the filesystem while preserving `originalName`,
- copies the source file into `<root>/<UUID>/<name>`,
- removes the containing directory when the last file in it is removed.

The database stores only the relative path. Never store an absolute path, and
never delete a file without going through the store.

### Repository conventions

Repositories are protocols (`ProjectRepository`, `TaskRepository`, …). SQL
mappers live in `RowMappers.swift`. When adding an entity:

- add the domain struct in `SlateCore/Domain`,
- add the table and indexes in `SchemaMigrator`,
- add an upsert/query mapper,
- add a protocol and SQLite implementation,
- expose it through `AppDependencies`,
- add round-trip, constraint and relationship tests.

Writes that touch several tables (task + subtasks + tags, note + task links)
must run in a single transaction.

## 4. Presentation conventions

### Design system

Use semantic tokens, never raw colours or magic spacing:

- `theme.palette.background`, `.sidebar`, `.surface`, `.raised`, `.hover`
- `theme.palette.textPrimary`, `.textSecondary`, `.textTertiary`,
  `.textDisabled`
- `theme.accent`, `theme.accentSoft`
- `SlateFont.*`, `SlateSpacing.*`, `SlateRadius.*`, `SlateLayout.*`,
  `SlateMotion.*`

The theme is resolved once in `RootView`/`SettingsView` and injected with
`.environment(\.slateTheme, theme)`. New screens should obtain it with
`@Environment(\.slateTheme)`.

Reusable components live in `SlateUI/DesignSystem`: `SlateButton`, `SlateCard`,
`SlateBadge`, `SlateIconButton`, `SlateTextField`, `SlateSearchField`,
`SlateProgressBar`, `SidebarRow`, `EmptyStateView`, `BrandMark`, `ProjectGlyph`,
priority/status/tag indicators.

### Navigation

- Add a section by extending `SidebarSelection`, its storage value and the
  router in `ContentRouter`.
- Add a sidebar row in `SidebarView`.
- Add a command and shortcut in `SlateCommands` if it deserves one. Declare the
  shortcut in `SlateShortcut` so the menu, command palette and shortcuts sheet
  stay in sync automatically.
- Update `StartupView` only for destinations that make sense as a launch view.
- Persisted selections are reconciled against real projects after load.

### Windows and chrome

The app uses `.windowStyle(.hiddenTitleBar)`. Drag regions are provided by
`WindowDragArea()`, especially around page and sidebar headers. Do not add a
standard toolbar without rethinking the top inset and traffic-light spacing.

### Empty states

Phase 1 is deliberately honest: no sample tasks, charts or fake counts. When
adding a feature, replace the relevant `EmptyStateView` with the real view and
keep an empty state for the zero-data case.

## 5. Preferences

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

`NavigationModel` reads `startup.*` and `ui.*`; views use `@AppStorage` for
appearance, accent and general behaviour. Keep defaults consistent between the
two, and add a test if a preference changes navigation or startup semantics.

## 6. Testing

Tests use **Swift Testing** (`import Testing`, `@Suite`, `@Test`, `#expect`,
`#require`). Fixtures are in `TestSupport.swift`:

- `TestSupport.database()` creates an in-memory database and migrates it.
- `TestSupport.temporaryDirectory()` creates isolated file-system roots.
- `TestSupport.calendar()` pins UTC and `en_US_POSIX`.
- `TestSupport.date(...)` builds deterministic dates.

Rules:

- Never test against the real `~/Library/Application Support/Slate` library.
- Prefer in-memory SQLite for repository tests and temporary directories for
  file/persistence tests.
- Assert exact timestamps and UUIDs; avoid sleeping or wall-clock time.
- For time-dependent logic, inject `calendar` and `now` into `WorkspaceModel`.
- Cover the relationship contract when changing schema: project deletion,
  folder moves/cycles, note/task links, attachment cascades.

Run everything with `swift run SlateTestRunner`. A passing run ends with
`Test run with N tests in M suites passed`.

## 7. UI review without Xcode previews

`Tools/SlateSnapshot` renders the real SwiftUI hierarchy off-screen at 2× and
writes PNGs to `Artifacts/Snapshots`:

```bash
make snapshots
```

It covers every section in dark mode, every settings pane, a collapsed sidebar,
the light theme and an alternate accent. The tool uses an ephemeral library and
`NSApplication` in prohibited-activation mode, so it does not touch your data or
steal focus.

When changing a screen, regenerate snapshots and inspect the output. This is
the substitute for Xcode previews and UI tests in this environment. Note that
the tool writes appearance/startup preferences to the standard defaults
domain—development-only behaviour.

## 8. Packaging

`scripts/build-app.sh [debug|release]`:

1. builds the `Slate` product,
2. assembles `build/Slate.app/Contents/{MacOS,Resources}`,
3. copies `Resources/Info.plist` and `Resources/AppIcon.icns`,
4. writes `PkgInfo`,
5. ad-hoc signs the bundle (`codesign --force --deep --sign -`).

Bundle identity: `dev.slate.app`. Storage folder name comes from
`AppBrand.storageFolderName`.

The icon is generated from `scripts/generate-icon.swift` into an `.iconset` by
`scripts/generate-icon.sh`, then compiled with `iconutil`. Regenerate it with
`make icon` after changing the mark.

Before distribution you would need a Developer ID signature, sandbox
entitlements, notarisation and a hardened runtime. None of that is in Phase 1.

## 9. Debugging data

- Real library: `~/Library/Application Support/Slate/`
- Integrity: Settings → Data → Check Integrity, or
  `sqlite3 library.sqlite 'PRAGMA integrity_check;'`
- Schema version: `sqlite3 library.sqlite 'PRAGMA user_version;'`
- To start clean during development, quit Slate and move the `Slate` folder
  aside; the app recreates an empty library on next launch.
- Snapshot output and the built `.app` are ignored by git (`Artifacts/`,
  `build/`, `.build/`).

## 10. Phase 2 handoff

Do not start Phase 2 until the Phase 1 build and tests are green. When you do:

- Prefer adding behaviour to `WorkspaceModel` and repositories over embedding
  persistence in views.
- Introduce per-feature view models only where a screen has real local state
  (draft task, note editor, filters); keep them `@MainActor @Observable`.
- Replace empty states section by section; keep the shell and design tokens.
- Preserve the deletion contract: projects and folders are containers, not
  owners of user writing. Never cascade-delete notes or tasks with a project.
- Add migrations additively and test them; do not edit schema version 1 in
  place once the app has been used.
- Add a UI test target only after moving to a full Xcode installation.
