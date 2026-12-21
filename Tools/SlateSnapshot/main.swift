import AppKit
import SwiftUI
import SlateCore
import SlateUI

// Internal developer tool: renders the real SwiftUI hierarchy off-screen so the
// UI can be reviewed on machines without Xcode previews.
@MainActor
func runSnapshots() throws {
    let arguments = CommandLine.arguments
    let outputPath = arguments.dropFirst().first ?? "Artifacts/Snapshots"
    let outputURL = URL(fileURLWithPath: outputPath, isDirectory: true)
    try FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true)

    NSApplication.shared.setActivationPolicy(.prohibited)

    let defaults = UserDefaults.standard
    // Snapshot runs are development-only, but they must not leave the user's
    // real launch preferences changed. Save and restore every key we touch.
    let touchedKeys = [
        PreferenceKeys.restoreLastView,
        PreferenceKeys.startupView,
        PreferenceKeys.sidebarCollapsed,
        PreferenceKeys.accent,
        PreferenceKeys.sidebarSelection,
        PreferenceKeys.appearanceMode
    ]
    let savedDefaults = touchedKeys.map { ($0, defaults.object(forKey: $0)) }
    defer {
        for (key, value) in savedDefaults {
            if let value {
                defaults.set(value, forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
        }
    }

    defaults.set(true, forKey: PreferenceKeys.restoreLastView)
    defaults.set(StartupView.inbox.rawValue, forKey: PreferenceKeys.startupView)
    defaults.set(false, forKey: PreferenceKeys.sidebarCollapsed)
    defaults.set(AccentChoice.iris.rawValue, forKey: PreferenceKeys.accent)
    defaults.set(SidebarSelection.inbox.storageValue, forKey: PreferenceKeys.sidebarSelection)

    let dependencies = try AppDependencies.ephemeral()
    let workspace = WorkspaceModel(dependencies: dependencies)
    workspace.load()
    guard workspace.state == .ready else {
        throw NSError(domain: "SlateSnapshot", code: 1, userInfo: [
            NSLocalizedDescriptionKey: "Workspace failed to load: \(workspace.state)"
        ])
    }

    let navigation = NavigationModel()
    let pageSize = CGSize(width: 1440, height: 900)
    let settingsSize = CGSize(width: 760, height: 540)

    func setTheme(_ mode: AppearanceMode, accent: AccentChoice = .iris) {
        defaults.set(mode.rawValue, forKey: PreferenceKeys.appearanceMode)
        defaults.set(accent.rawValue, forKey: PreferenceKeys.accent)
        defaults.synchronize()
    }

    // Dark workspace pages
    setTheme(.dark)
    navigation.setSidebarCollapsed(false)

    let pages: [(String, SidebarSelection)] = [
        ("inbox", .inbox),
        ("today", .today),
        ("projects", .projects),
        ("all-tasks", .allTasks),
        ("calendar", .calendar),
        ("statistics", .statistics),
        ("notes", .notes)
    ]

    for (name, selection) in pages {
        navigation.select(selection)
        try render(
            RootView(workspace: workspace, navigation: navigation),
            size: pageSize,
            name: "dark-\(name)",
            isDark: true,
            outputURL: outputURL
        )
    }

    navigation.setSidebarCollapsed(true)
    try render(
        RootView(workspace: workspace, navigation: navigation),
        size: pageSize,
        name: "dark-collapsed-sidebar",
        isDark: true,
        outputURL: outputURL
    )
    navigation.setSidebarCollapsed(false)

    // Settings, dark
    for tab in SettingsTab.allCases {
        try render(
            SettingsView(workspace: workspace, navigation: navigation, initialTab: tab),
            size: settingsSize,
            name: "dark-settings-\(tab.rawValue)",
            isDark: true,
            outputURL: outputURL
        )
    }

    // Light theme
    setTheme(.light)
    navigation.select(.inbox)
    try render(
        RootView(workspace: workspace, navigation: navigation),
        size: pageSize,
        name: "light-inbox",
        isDark: false,
        outputURL: outputURL
    )
    try render(
        SettingsView(workspace: workspace, navigation: navigation, initialTab: .appearance),
        size: settingsSize,
        name: "light-settings-appearance",
        isDark: false,
        outputURL: outputURL
    )

    // Alternate accent sample
    setTheme(.dark, accent: .ocean)
    try render(
        SettingsView(workspace: workspace, navigation: navigation, initialTab: .appearance),
        size: settingsSize,
        name: "dark-settings-ocean",
        isDark: true,
        outputURL: outputURL
    )

    setTheme(.dark, accent: .iris)

    // Populated workspace snapshots (using a fresh ephemeral library)
    let populatedDeps = try AppDependencies.ephemeral()
    let populated = WorkspaceModel(dependencies: populatedDeps)
    populated.load()

    let projOrbit = populated.createProject(name: "Orbit", summary: "v1.0 release preparation and polish.", iconName: "sparkles", accentHex: "#8B8EFB")!
    let projStudio = populated.createProject(name: "Studio Notes", summary: "Reading highlights and architecture sketches.", iconName: "book", accentHex: "#55B8EA")!
    let listLaunch = populated.createTaskList(projectID: projOrbit.id, name: "Launch Checklist")!

    let tagDesign = populated.createTag(name: "Design", colorHex: "#F292A6")!
    let tagCore = populated.createTag(name: "Core", colorHex: "#63CE92")!

    let todayDue = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: .now) ?? .now
    let yesterdayDue = Calendar.current.date(byAdding: .day, value: -1, to: todayDue) ?? todayDue

    let t1 = populated.createTask(title: "Finalize dark mode contrast tokens", details: "Verify WCAG AA contrast on muted surfaces.", priority: .high, dueAt: todayDue, projectID: projOrbit.id, listID: listLaunch.id, tagIDs: [tagDesign.id])!
    populated.addSubtask(to: t1.id, title: "Audit sidebar hover tokens")
    populated.addSubtask(to: t1.id, title: "Verify light theme borders")
    if let loadedT1 = populated.findTask(id: t1.id), let firstSub = loadedT1.subtasks.first {
        populated.toggleSubtask(taskID: t1.id, subtaskID: firstSub.id)
    }

    _ = populated.createTask(title: "Send TestFlight notes to beta group", priority: .medium, dueAt: yesterdayDue, projectID: projOrbit.id, listID: listLaunch.id, tagIDs: [tagCore.id])
    _ = populated.createTask(title: "Capture quick reading list idea", isInbox: true)
    let doneTask = populated.createTask(title: "Wire SQLite migrations", priority: .high, dueAt: todayDue, projectID: projOrbit.id, tagIDs: [tagCore.id])!
    populated.toggleTaskCompletion(doneTask)

    let folderSpecs = populated.createFolder(name: "Architecture")!
    let note1 = populated.createNote(
        title: "Slate Design Principles",
        bodyMarkdown: "Calm Productivity\n\nKeep writing and tasks close together. Use `inline code` when a short expression is enough.\n\n```swift\nstruct Note {\n    let title: String\n    // Code blocks use JetBrains Mono\n    func greet() -> String {\n        \"Hello, \\(title)\"\n    }\n}\n```\n\nLocal-first storage keeps everything fast.",
        folderID: folderSpecs.id,
        projectID: projOrbit.id,
        isFavorite: true
    )!
    populated.linkNote(note1.id, toTask: t1.id)

    let popNav = NavigationModel()
    popNav.setSidebarCollapsed(false)
    popNav.select(.today)
    popNav.openTask(t1.id)
    try render(
        RootView(workspace: populated, navigation: popNav),
        size: pageSize,
        name: "dark-populated-today-inspector",
        isDark: true,
        outputURL: outputURL
    )
    popNav.closeTaskInspector()

    popNav.select(.project(projOrbit.id))
    try render(
        RootView(workspace: populated, navigation: popNav),
        size: pageSize,
        name: "dark-populated-project",
        isDark: true,
        outputURL: outputURL
    )

    popNav.select(.calendar)
    try render(
        RootView(workspace: populated, navigation: popNav),
        size: pageSize,
        name: "dark-populated-calendar",
        isDark: true,
        outputURL: outputURL
    )

    popNav.openNote(note1.id)
    try render(
        RootView(workspace: populated, navigation: popNav),
        size: pageSize,
        name: "dark-populated-notes",
        isDark: true,
        outputURL: outputURL
    )

    popNav.select(.statistics)
    try render(
        RootView(workspace: populated, navigation: popNav),
        size: pageSize,
        name: "dark-populated-statistics",
        isDark: true,
        outputURL: outputURL
    )
    _ = projStudio

    // Keyboard-first surfaces
    let paletteTheme = SlateTheme(appearance: .dark, isDark: true, accentChoice: .iris)

    popNav.commandPaletteMode = .commands
    try render(
        ZStack {
            paletteTheme.palette.background
            CommandPaletteSheet { _ in }
                .environment(populated)
                .environment(popNav)
                .environment(\.slateTheme, paletteTheme)
        },
        size: CGSize(width: 620, height: 460),
        name: "dark-command-palette",
        isDark: true,
        outputURL: outputURL
    )

    popNav.commandPaletteMode = .goTo
    try render(
        ZStack {
            paletteTheme.palette.background
            CommandPaletteSheet { _ in }
                .environment(populated)
                .environment(popNav)
                .environment(\.slateTheme, paletteTheme)
        },
        size: CGSize(width: 620, height: 460),
        name: "dark-go-to",
        isDark: true,
        outputURL: outputURL
    )

    try render(
        ZStack {
            paletteTheme.palette.background
            KeyboardShortcutsSheet()
                .environment(\.slateTheme, paletteTheme)
        },
        size: CGSize(width: 560, height: 560),
        name: "dark-keyboard-shortcuts",
        isDark: true,
        outputURL: outputURL
    )

    print("Snapshots written to \(outputURL.path)")
}

@MainActor
private func render<V: View>(
    _ view: V,
    size: CGSize,
    name: String,
    isDark: Bool,
    outputURL: URL
) throws {
    let hostingView = NSHostingView(rootView: view)
    hostingView.frame = NSRect(origin: .zero, size: size)
    hostingView.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)

    let window = NSWindow(
        contentRect: NSRect(origin: CGPoint(x: -20_000, y: -20_000), size: size),
        styleMask: [.borderless],
        backing: .buffered,
        defer: false
    )
    window.appearance = hostingView.appearance
    window.contentView = hostingView
    window.orderBack(nil)

    hostingView.layoutSubtreeIfNeeded()
    hostingView.displayIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.12))
    hostingView.layoutSubtreeIfNeeded()
    hostingView.displayIfNeeded()

    let scale: CGFloat = 2
    guard let representation = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(size.width * scale),
        pixelsHigh: Int(size.height * scale),
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        throw NSError(domain: "SlateSnapshot", code: 2, userInfo: [
            NSLocalizedDescriptionKey: "Could not allocate bitmap for \(name)"
        ])
    }
    representation.size = size
    hostingView.cacheDisplay(in: hostingView.bounds, to: representation)

    guard let data = representation.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "SlateSnapshot", code: 3, userInfo: [
            NSLocalizedDescriptionKey: "Could not encode PNG for \(name)"
        ])
    }
    try data.write(to: outputURL.appendingPathComponent("\(name).png"), options: .atomic)
    window.orderOut(nil)
}

try MainActor.assumeIsolated {
    try runSnapshots()
}
