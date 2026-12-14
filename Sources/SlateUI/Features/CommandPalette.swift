import AppKit
import Foundation
import SwiftUI
import SlateCore

// MARK: - Palette item

struct PaletteItem: Identifiable {
    let id: String
    let title: String
    let subtitle: String?
    let section: String
    let systemImage: String
    let tint: Color?
    let shortcut: String?
    let keywords: [String]
    let perform: () -> Void
}

// MARK: - Fuzzy matching

enum FuzzyMatcher {
    struct Match {
        let score: Int
        let positions: Set<Int>
    }

    /// Matches characters in order, favouring word starts and consecutive runs.
    /// Returns `nil` when the query is not a subsequence of the candidate.
    static func match(query: String, in candidate: String) -> Match? {
        let queryCharacters = Array(query.lowercased())
        guard !queryCharacters.isEmpty else {
            return Match(score: 0, positions: [])
        }

        let candidateCharacters = Array(candidate.lowercased())
        guard queryCharacters.count <= candidateCharacters.count else { return nil }

        var score = 0
        var positions = Set<Int>()
        var searchStart = 0
        var previousMatch = -2

        for (queryIndex, queryCharacter) in queryCharacters.enumerated() {
            var matchIndex: Int?
            var index = searchStart
            while index < candidateCharacters.count {
                if candidateCharacters[index] == queryCharacter {
                    matchIndex = index
                    break
                }
                index += 1
            }

            guard let found = matchIndex else { return nil }

            positions.insert(found)
            score += 1

            if found == previousMatch + 1 {
                score += 3
            }

            let isWordStart = found == 0
                || !candidateCharacters[found - 1].isLetter && !candidateCharacters[found - 1].isNumber
            if isWordStart {
                score += 4
            }

            if queryIndex == 0 && found == 0 {
                score += 6
            }

            previousMatch = found
            searchStart = found + 1
        }

        if candidate.lowercased().hasPrefix(query.lowercased()) {
            score += 12
        }

        if let first = positions.min(), let last = positions.max() {
            let span = last - first + 1
            score -= max(0, span - queryCharacters.count)
        }

        return Match(score: score, positions: positions)
    }
}

// MARK: - Palette catalogue

@MainActor
enum PaletteCatalog {
    static func items(
        mode: CommandPaletteMode,
        workspace: WorkspaceModel,
        navigation: NavigationModel
    ) -> [PaletteItem] {
        switch mode {
        case .commands:
            commandItems(workspace: workspace, navigation: navigation)
        case .goTo:
            destinationItems(workspace: workspace, navigation: navigation)
        }
    }

    // MARK: Commands

    private static func commandItems(
        workspace: WorkspaceModel,
        navigation: NavigationModel
    ) -> [PaletteItem] {
        var items: [PaletteItem] = []

        func add(
            _ id: String,
            _ title: String,
            subtitle: String? = nil,
            section: String,
            icon: String,
            shortcut: SlateShortcut? = nil,
            keywords: [String] = [],
            action: @escaping () -> Void
        ) {
            items.append(PaletteItem(
                id: id,
                title: title,
                subtitle: subtitle,
                section: section,
                systemImage: icon,
                tint: nil,
                shortcut: shortcut?.display,
                keywords: keywords + [title],
                perform: action
            ))
        }

        add(
            "command.goTo",
            "Go to Anything",
            subtitle: "Jump to a view, project, task or note",
            section: "Navigate",
            icon: SlateShortcut.quickOpen.systemImage,
            shortcut: .quickOpen,
            keywords: ["open", "file", "quick", "jump", "find"],
            action: { navigation.presentCommandPalette(.goTo) }
        )

        add(
            "command.newTask",
            "New Task",
            subtitle: "Capture a task in the Inbox",
            section: "Create",
            icon: SlateShortcut.newTask.systemImage,
            shortcut: .newTask,
            keywords: ["add", "todo", "capture"],
            action: { navigation.presentQuickCapture(mode: .task) }
        )

        add(
            "command.newNote",
            "New Note",
            subtitle: "Start a Markdown note",
            section: "Create",
            icon: SlateShortcut.newNote.systemImage,
            shortcut: .newNote,
            keywords: ["add", "markdown", "write"],
            action: { navigation.presentQuickCapture(mode: .note) }
        )

        add(
            "command.newProject",
            "New Project",
            subtitle: "Group related tasks and notes",
            section: "Create",
            icon: SlateShortcut.newProject.systemImage,
            shortcut: .newProject,
            keywords: ["add", "workspace"],
            action: { navigation.presentNewProject() }
        )

        add(
            "command.newSmartView",
            "New Smart View",
            subtitle: "Save a reusable filter over your tasks",
            section: "Create",
            icon: "line.3.horizontal.decrease.circle",
            keywords: ["filter", "saved", "search", "view"],
            action: { navigation.presentNewSavedFilter() }
        )

        add(
            "command.search",
            "Search Workspace",
            subtitle: "Search tasks, notes, projects and tags",
            section: "Navigate",
            icon: SlateShortcut.search.systemImage,
            shortcut: .search,
            keywords: ["find", "query", "lookup"],
            action: { navigation.presentSearch() }
        )

        for shortcut in [SlateShortcut.inbox, .today, .upcoming, .projects, .allTasks, .statistics, .notes] {
            add(
                "command.\(shortcut.rawValue)",
                shortcut.shortTitle,
                subtitle: shortcut.title,
                section: "Navigate",
                icon: shortcut.systemImage,
                shortcut: shortcut,
                keywords: ["go", "show", "open"],
                action: { navigation.select(shortcut: shortcut) }
            )
        }

        add(
            "command.toggleSidebar",
            "Toggle Sidebar",
            subtitle: navigation.isSidebarCollapsed ? "Show the sidebar" : "Hide the sidebar",
            section: "Workspace",
            icon: SlateShortcut.toggleSidebar.systemImage,
            shortcut: .toggleSidebar,
            keywords: ["hide", "show", "collapse"],
            action: { navigation.toggleSidebar() }
        )

        add(
            "command.toggleInspector",
            "Toggle Task Inspector",
            subtitle: navigation.selectedTaskID == nil ? "Open the inspector for the current task" : "Close the task inspector",
            section: "Workspace",
            icon: SlateShortcut.toggleInspector.systemImage,
            shortcut: .toggleInspector,
            keywords: ["panel", "details", "close"],
            action: { navigation.toggleTaskInspector(workspace: workspace) }
        )

        if !workspace.overdueTasks.isEmpty {
            add(
                "command.rescheduleOverdue",
                "Reschedule Overdue Tasks",
                subtitle: "Move \(workspace.overdueTasks.count) overdue \(workspace.overdueTasks.count == 1 ? "task" : "tasks") to today",
                section: "Workspace",
                icon: "calendar.badge.clock",
                keywords: ["overdue", "today", "move", "postpone"],
                action: { workspace.rescheduleOverdueTasksToToday() }
            )
        }

        if !workspace.missedReminders.isEmpty {
            add(
                "command.missedReminders",
                "Review Missed Reminders",
                subtitle: "\(workspace.missedReminders.count) waiting",
                section: "Workspace",
                icon: "bell.badge",
                keywords: ["reminder", "notification", "snooze", "late"],
                action: { navigation.presentMissedReminders() }
            )
        }

        if let taskID = navigation.selectedTaskID, let task = workspace.findTask(id: taskID) {
            add(
                "command.toggleSelectedTask",
                task.isCompleted ? "Reopen Selected Task" : "Complete Selected Task",
                subtitle: task.displayTitle,
                section: "Selected Task",
                icon: task.isCompleted ? "arrow.uturn.backward.circle" : "checkmark.circle",
                keywords: ["done", "complete", "toggle"],
                action: { workspace.toggleTaskCompletion(task) }
            )

            add(
                "command.scheduleSelectedTaskToday",
                "Schedule Selected Task for Today",
                subtitle: task.displayTitle,
                section: "Selected Task",
                icon: "sun.max",
                keywords: ["due", "date", "today"],
                action: {
                    var updated = task
                    updated.dueAt = TaskDateHelper.todayDue(from: workspace.currentDate)
                    workspace.updateTask(updated)
                }
            )

            if task.dueAt != nil {
                add(
                    "command.clearSelectedTaskDueDate",
                    "Clear Selected Task Due Date",
                    subtitle: task.displayTitle,
                    section: "Selected Task",
                    icon: "calendar.badge.minus",
                    keywords: ["due", "date", "remove"],
                    action: {
                        var updated = task
                        updated.dueAt = nil
                        workspace.updateTask(updated)
                    }
                )
            }

            if !task.isInbox {
                add(
                    "command.moveSelectedTaskToInbox",
                    "Move Selected Task to Inbox",
                    subtitle: task.displayTitle,
                    section: "Selected Task",
                    icon: "tray",
                    keywords: ["move", "inbox"],
                    action: {
                        workspace.moveTask(task, toProject: nil, listID: nil, isInbox: true)
                    }
                )
            }
        }

        if let noteID = navigation.selectedNoteID, let note = workspace.findNote(id: noteID) {
            add(
                "command.toggleNoteFavorite",
                note.isFavorite ? "Remove Note from Favorites" : "Favorite Selected Note",
                subtitle: note.displayTitle,
                section: "Selected Note",
                icon: note.isFavorite ? "star.slash" : "star",
                keywords: ["favorite", "star", "pin"],
                action: { workspace.toggleNoteFavorite(note) }
            )
        }

        add(
            "command.shortcuts",
            "Keyboard Shortcuts",
            subtitle: "See every shortcut in one place",
            section: "Help",
            icon: SlateShortcut.shortcutsHelp.systemImage,
            shortcut: .shortcutsHelp,
            keywords: ["keys", "bindings", "help", "cheat"],
            action: { navigation.presentShortcuts() }
        )

        add(
            "command.settings",
            "Open Settings",
            subtitle: "Appearance, behaviour and data",
            section: "Help",
            icon: SlateShortcut.settings.systemImage,
            shortcut: .settings,
            keywords: ["preferences", "options", "config"],
            action: { navigation.presentSettings() }
        )

        return items
    }

    // MARK: Go to

    private static func destinationItems(
        workspace: WorkspaceModel,
        navigation: NavigationModel
    ) -> [PaletteItem] {
        var items: [PaletteItem] = []

        func add(_ item: PaletteItem) {
            items.append(item)
        }

        for shortcut in [SlateShortcut.inbox, .today, .upcoming, .projects, .allTasks, .statistics, .notes] {
            add(PaletteItem(
                id: "view.\(shortcut.rawValue)",
                title: shortcut.shortTitle,
                subtitle: nil,
                section: "Views",
                systemImage: shortcut.systemImage,
                tint: nil,
                shortcut: shortcut.display,
                keywords: ["go", "section", shortcut.title],
                perform: { navigation.select(shortcut: shortcut) }
            ))
        }

        for filter in workspace.savedFilters {
            add(PaletteItem(
                id: "filter.\(filter.id.uuidString)",
                title: filter.displayName,
                subtitle: filter.summaryDescription,
                section: "Smart Views",
                systemImage: filter.iconName,
                tint: Color(hex: filter.colorHex),
                shortcut: nil,
                keywords: ["filter", "smart", "view", filter.name],
                perform: { navigation.select(.savedFilter(filter.id)) }
            ))
        }

        for project in workspace.projects {
            add(PaletteItem(
                id: "project.\(project.id.uuidString)",
                title: project.displayName,
                subtitle: project.summary.isEmpty ? "Project" : project.summary,
                section: "Projects",
                systemImage: project.iconName,
                tint: Color(hex: project.accentHex),
                shortcut: nil,
                keywords: ["project", project.name, project.summary],
                perform: { navigation.select(.project(project.id)) }
            ))
        }

        for note in workspace.notes {
            let subtitle: String
            if note.isFavorite {
                subtitle = note.excerpt.isEmpty ? "Favorite note" : "★ \(note.excerpt)"
            } else {
                subtitle = note.excerpt.isEmpty ? "Empty note" : note.excerpt
            }
            add(PaletteItem(
                id: "note.\(note.id.uuidString)",
                title: note.displayTitle,
                subtitle: subtitle,
                section: "Notes",
                systemImage: note.isFavorite ? "star.fill" : "note.text",
                tint: nil,
                shortcut: nil,
                keywords: ["note", note.title, String(note.bodyMarkdown.prefix(400))],
                perform: { navigation.openNote(note.id) }
            ))
        }

        for task in workspace.tasks {
            let subtitle: String
            if task.isCompleted {
                subtitle = "Completed"
            } else if let projectID = task.projectID,
                      let project = workspace.findProject(id: projectID) {
                subtitle = project.displayName
            } else if task.isInbox {
                subtitle = "Inbox"
            } else {
                subtitle = "No project"
            }

            add(PaletteItem(
                id: "task.\(task.id.uuidString)",
                title: task.displayTitle,
                subtitle: subtitle,
                section: "Tasks",
                systemImage: task.isCompleted ? "checkmark.circle.fill" : "circle",
                tint: nil,
                shortcut: nil,
                keywords: ["task", task.title, String(task.details.prefix(400))],
                perform: { reveal(task, navigation: navigation) }
            ))
        }

        return items
    }

    private static func reveal(_ task: TaskItem, navigation: NavigationModel) {
        if let projectID = task.projectID {
            navigation.select(.project(projectID))
        } else if task.isInbox {
            navigation.select(.inbox)
        } else {
            navigation.select(.allTasks)
        }
        navigation.openTask(task.id)
    }
}

// MARK: - Command palette sheet

public struct CommandPaletteSheet: View {
    var onDefer: (@escaping () -> Void) -> Void

    public init(onDefer: @escaping (@escaping () -> Void) -> Void) {
        self.onDefer = onDefer
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation

    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @State private var scrollTrigger: Int = 0
    @State private var keyMonitor: Any?
    @FocusState private var isSearchFocused: Bool

    private struct RankedItem: Identifiable {
        let item: PaletteItem
        let score: Int
        let order: Int
        let titleMatch: FuzzyMatcher.Match?

        var id: String { item.id }
    }

    private var mode: CommandPaletteMode { navigation.commandPaletteMode }

    private var results: [RankedItem] {
        let allItems = PaletteCatalog.items(
            mode: mode,
            workspace: workspace,
            navigation: navigation
        )
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty else {
            return allItems.enumerated().map {
                RankedItem(item: $1, score: 0, order: $0, titleMatch: nil)
            }
        }

        let matches = allItems.enumerated().compactMap { order, item -> RankedItem? in
            let titleMatch = FuzzyMatcher.match(query: trimmed, in: item.title)
            let titleScore = titleMatch.map { $0.score + 12 }
            let subtitleScore = item.subtitle.flatMap { FuzzyMatcher.match(query: trimmed, in: $0)?.score }
            let keywordScore = item.keywords
                .compactMap { FuzzyMatcher.match(query: trimmed, in: $0)?.score }
                .max()

            guard let best = [titleScore, subtitleScore, keywordScore].compactMap({ $0 }).max() else {
                return nil
            }

            return RankedItem(item: item, score: best, order: order, titleMatch: titleMatch)
        }
        .sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return lhs.order < rhs.order
        }

        return Array(matches.prefix(60))
    }

    private func clampedIndex(in count: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(max(selectedIndex, 0), count - 1)
    }

    public var body: some View {
        let visibleResults = results
        let selected = clampedIndex(in: visibleResults.count)

        return VStack(spacing: 0) {
            searchHeader
            Rectangle().fill(theme.palette.border).frame(height: 1)
            resultList(visibleResults, selected: selected, scrollTrigger: scrollTrigger)
            Rectangle().fill(theme.palette.border).frame(height: 1)
            footer(resultCount: visibleResults.count)
        }
        .frame(width: 620)
        .background(theme.palette.background)
        .onChange(of: query) { _, _ in
            selectedIndex = 0
            scrollTrigger += 1
        }
        .onAppear {
            DispatchQueue.main.async {
                isSearchFocused = true
            }
            installKeyMonitor()
        }
        .onDisappear(perform: removeKeyMonitor)
    }

    private var searchHeader: some View {
        HStack(spacing: SlateSpacing.lg) {
            Image(systemName: mode == .commands ? "command" : "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.accent)
                .frame(width: 18)

            TextField(mode.placeholder, text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(theme.palette.textPrimary)
                .focused($isSearchFocused)
                .onSubmit { activateSelected() }
                .onKeyPress(.downArrow) {
                    moveSelection(by: 1)
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    moveSelection(by: -1)
                    return .handled
                }
                .onKeyPress(.escape) {
                    dismiss()
                    return .handled
                }

            Text(mode.displayName)
                .font(SlateFont.micro)
                .tracking(0.6)
                .foregroundStyle(theme.palette.textTertiary)
                .padding(.horizontal, 6)
                .frame(height: 18)
                .background(
                    RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                        .fill(theme.palette.raised)
                )

            SlateIconButton(systemImage: "xmark", help: "Close (Esc)", size: 24) {
                dismiss()
            }
        }
        .padding(.horizontal, SlateSpacing.xl)
        .padding(.vertical, SlateSpacing.lg)
    }

    @ViewBuilder
    private func resultList(_ visibleResults: [RankedItem], selected: Int, scrollTrigger: Int) -> some View {
        if visibleResults.isEmpty {
            VStack(spacing: SlateSpacing.sm) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 18))
                    .foregroundStyle(theme.palette.textDisabled)
                Text(mode.emptyMessage)
                    .font(SlateFont.bodyMedium)
                    .foregroundStyle(theme.palette.textSecondary)
                Text("Try a shorter or different query.")
                    .font(SlateFont.small)
                    .foregroundStyle(theme.palette.textTertiary)
            }
            .frame(maxWidth: .infinity, minHeight: 260)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(visibleResults.enumerated()), id: \.element.id) { index, result in
                            paletteRow(result, index: index, isSelected: index == selected)
                                .id(result.id)
                        }
                    }
                    .padding(SlateSpacing.sm)
                }
                .scrollIndicators(.hidden)
                .frame(height: 316)
                .onChange(of: scrollTrigger) { _, _ in
                    guard visibleResults.indices.contains(selected) else { return }
                    withAnimation(SlateMotion.selection) {
                        proxy.scrollTo(visibleResults[selected].id, anchor: .center)
                    }
                }
            }
        }
    }

    private func paletteRow(_ result: RankedItem, index: Int, isSelected: Bool) -> some View {
        let item = result.item

        return Button {
            activate(item)
        } label: {
            HStack(spacing: SlateSpacing.lg) {
                Image(systemName: item.systemImage)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(item.tint ?? (isSelected ? theme.accent : theme.palette.textTertiary))
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 2) {
                    highlightedTitle(item, match: result.titleMatch)
                        .font(SlateFont.bodyMedium)
                        .foregroundStyle(theme.palette.textPrimary)
                        .lineLimit(1)

                    if let subtitle = item.subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(SlateFont.caption)
                            .foregroundStyle(theme.palette.textSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: SlateSpacing.md)

                if !item.section.isEmpty {
                    Text(item.section.uppercased())
                        .font(SlateFont.micro)
                        .tracking(0.6)
                        .foregroundStyle(theme.palette.textDisabled)
                }

                if let shortcut = item.shortcut {
                    ShortcutKeyCap(text: shortcut, isProminent: isSelected)
                }
            }
            .padding(.horizontal, SlateSpacing.md)
            .frame(height: 42)
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                    .fill(isSelected ? theme.accentSoft : .clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                    .strokeBorder(isSelected ? theme.selectionBorder : .clear, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering {
                selectedIndex = index
            }
        }
    }

    private func highlightedTitle(_ item: PaletteItem, match: FuzzyMatcher.Match?) -> Text {
        guard let match, !match.positions.isEmpty else {
            return Text(item.title)
        }

        var result = Text("")
        for (index, character) in item.title.enumerated() {
            let segment = String(character)
            if match.positions.contains(index) {
                result = result + Text(segment).foregroundColor(theme.accent).bold()
            } else {
                result = result + Text(segment)
            }
        }
        return result
    }

    private func footer(resultCount: Int) -> some View {
        HStack(spacing: SlateSpacing.lg) {
            hint("↑↓", "Navigate")
            hint("↵", "Run")
            hint("esc", "Close")

            Spacer()

            if resultCount > 0 {
                Text("\(resultCount) \(resultCount == 1 ? "result" : "results")")
                    .font(SlateFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(theme.palette.textDisabled)
            }
        }
        .padding(.horizontal, SlateSpacing.xl)
        .padding(.vertical, SlateSpacing.md)
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: SlateSpacing.xs) {
            ShortcutKeyCap(text: key)
            Text(label)
                .font(SlateFont.caption)
                .foregroundStyle(theme.palette.textTertiary)
        }
    }

    private func moveSelection(by delta: Int) {
        let count = results.count
        guard count > 0 else { return }
        let index = clampedIndex(in: count)
        selectedIndex = (index + delta + count) % count
        scrollTrigger += 1
    }

    private func activateSelected() {
        let currentResults = results
        guard !currentResults.isEmpty else { return }
        activate(currentResults[clampedIndex(in: currentResults.count)].item)
    }

    private func activate(_ item: PaletteItem) {
        onDefer(item.perform)
        dismiss()
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Never steal keys while an input method is composing.
            if let textView = NSApp.keyWindow?.firstResponder as? NSTextView,
               textView.hasMarkedText() {
                return event
            }

            switch event.keyCode {
            case 125: // ↓
                moveSelection(by: 1)
                return nil
            case 126: // ↑
                moveSelection(by: -1)
                return nil
            case 36, 76: // return, keypad enter
                activateSelected()
                return nil
            case 53: // escape
                dismiss()
                return nil
            case 35: // P — switch between commands and go-to like VS Code
                guard event.modifierFlags.contains(.command) else { return event }
                navigation.commandPaletteMode = event.modifierFlags.contains(.shift)
                    ? .commands
                    : .goTo
                selectedIndex = 0
                scrollTrigger += 1
                return nil
            default:
                return event
            }
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }
}

// MARK: - Keyboard shortcuts sheet

public struct KeyboardShortcutsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.slateTheme) private var theme

    @State private var query: String = ""
    @FocusState private var isSearchFocused: Bool

    public init() {}

    private var filteredGroups: [(group: ShortcutGroup, shortcuts: [SlateShortcut])] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return ShortcutGroup.allCases.compactMap { group in
            let shortcuts = SlateShortcut.allCases.filter { shortcut in
                guard shortcut.group == group else { return false }
                guard !trimmed.isEmpty else { return true }
                return FuzzyMatcher.match(query: trimmed, in: shortcut.title) != nil
                    || FuzzyMatcher.match(query: trimmed, in: shortcut.display) != nil
            }
            return shortcuts.isEmpty ? nil : (group, shortcuts)
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(theme.palette.border).frame(height: 1)
            shortcutList
            Rectangle().fill(theme.palette.border).frame(height: 1)
            footer
        }
        .frame(width: 560, height: 560)
        .background(theme.palette.background)
        .onExitCommand {
            if query.isEmpty {
                dismiss()
            } else {
                query = ""
            }
        }
        .onAppear {
            DispatchQueue.main.async {
                isSearchFocused = true
            }
        }
    }

    private var header: some View {
        HStack(spacing: SlateSpacing.lg) {
            Image(systemName: "keyboard")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.accent)
                .frame(width: 18)

            TextField("Filter shortcuts…", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(theme.palette.textPrimary)
                .focused($isSearchFocused)
                .onKeyPress(.escape) {
                    if query.isEmpty {
                        dismiss()
                    } else {
                        query = ""
                    }
                    return .handled
                }

            SlateIconButton(systemImage: "xmark", help: "Close (Esc)", size: 24) {
                dismiss()
            }
        }
        .padding(.horizontal, SlateSpacing.xl)
        .padding(.vertical, SlateSpacing.lg)
    }

    @ViewBuilder
    private var shortcutList: some View {
        if filteredGroups.isEmpty {
            VStack(spacing: SlateSpacing.sm) {
                Image(systemName: "keyboard")
                    .font(.system(size: 18))
                    .foregroundStyle(theme.palette.textDisabled)
                Text("No matching shortcuts")
                    .font(SlateFont.bodyMedium)
                    .foregroundStyle(theme.palette.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: SlateSpacing.xxl) {
                    ForEach(filteredGroups, id: \.group) { entry in
                        VStack(alignment: .leading, spacing: SlateSpacing.sm) {
                            HStack(spacing: SlateSpacing.sm) {
                                Image(systemName: entry.group.systemImage)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(theme.palette.textTertiary)
                                Text(entry.group.displayName.uppercased())
                                    .font(SlateFont.micro)
                                    .tracking(0.7)
                                    .foregroundStyle(theme.palette.textTertiary)
                            }

                            VStack(spacing: 1) {
                                ForEach(entry.shortcuts) { shortcut in
                                    HStack(spacing: SlateSpacing.md) {
                                        Image(systemName: shortcut.systemImage)
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(theme.palette.textTertiary)
                                            .frame(width: 18)

                                        Text(shortcut.title)
                                            .font(SlateFont.body)
                                            .foregroundStyle(theme.palette.textPrimary)

                                        Spacer()

                                        ShortcutKeyCap(text: shortcut.display)
                                    }
                                    .padding(.horizontal, SlateSpacing.md)
                                    .frame(height: 32)
                                    .background(
                                        RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                                            .fill(theme.palette.surface)
                                    )
                                }
                            }
                        }
                    }
                }
                .padding(SlateSpacing.xl)
            }
            .scrollIndicators(.hidden)
        }
    }

    private var footer: some View {
        HStack(spacing: SlateSpacing.lg) {
            HStack(spacing: SlateSpacing.xs) {
                ShortcutKeyCap(text: SlateShortcut.commandPalette.display)
                Text("Open the command palette from anywhere")
                    .font(SlateFont.caption)
                    .foregroundStyle(theme.palette.textTertiary)
            }

            Spacer()

            HStack(spacing: SlateSpacing.xs) {
                ShortcutKeyCap(text: "esc")
                Text("Close")
                    .font(SlateFont.caption)
                    .foregroundStyle(theme.palette.textTertiary)
            }
        }
        .padding(.horizontal, SlateSpacing.xl)
        .padding(.vertical, SlateSpacing.md)
    }
}

// MARK: - Key cap

struct ShortcutKeyCap: View {
    let text: String
    var isProminent: Bool = false

    @Environment(\.slateTheme) private var theme

    var body: some View {
        Text(text)
            .font(SlateFont.captionMedium)
            .foregroundStyle(isProminent ? theme.accent : theme.palette.textSecondary)
            .padding(.horizontal, 6)
            .frame(minWidth: 22, minHeight: 19)
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                    .fill(isProminent ? theme.accentSoft : theme.palette.raised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                    .strokeBorder(isProminent ? theme.selectionBorder : theme.palette.border, lineWidth: 1)
            )
    }
}
