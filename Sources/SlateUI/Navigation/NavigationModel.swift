import Foundation
import Observation
import SwiftUI
import SlateCore

public enum PreferenceKeys {
    public static let appearanceMode = "appearance.mode"
    public static let accent = "appearance.accent"
    public static let startupView = "startup.view"
    public static let restoreLastView = "startup.restoreLastView"
    public static let confirmDeletions = "behavior.confirmDeletions"
    public static let sidebarCollapsed = "ui.sidebarCollapsed"
    public static let sidebarSelection = "ui.sidebarSelection"
    public static let projectsExpanded = "ui.projectsExpanded"
}

public enum StartupView: String, CaseIterable, Identifiable, Sendable {
    case inbox
    case today
    case allTasks
    case notes

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .inbox: "Inbox"
        case .today: "Today"
        case .allTasks: "All Tasks"
        case .notes: "Notes"
        }
    }

    public var selection: SidebarSelection {
        switch self {
        case .inbox: .inbox
        case .today: .today
        case .allTasks: .allTasks
        case .notes: .notes
        }
    }
}

public enum SidebarSelection: Hashable, Sendable {
    case inbox
    case today
    case upcoming
    case projects
    case allTasks
    case statistics
    case notes
    case project(UUID)
    case savedFilter(UUID)

    public var storageValue: String {
        switch self {
        case .inbox: "inbox"
        case .today: "today"
        case .upcoming: "upcoming"
        case .projects: "projects"
        case .allTasks: "allTasks"
        case .statistics: "statistics"
        case .notes: "notes"
        case let .project(id): "project:\(id.uuidString)"
        case let .savedFilter(id): "filter:\(id.uuidString)"
        }
    }

    public init?(storageValue: String) {
        if storageValue.hasPrefix("project:"),
           let id = UUID(uuidString: String(storageValue.dropFirst("project:".count))) {
            self = .project(id)
            return
        }
        if storageValue.hasPrefix("filter:"),
           let id = UUID(uuidString: String(storageValue.dropFirst("filter:".count))) {
            self = .savedFilter(id)
            return
        }
        switch storageValue {
        case "inbox": self = .inbox
        case "today": self = .today
        case "upcoming": self = .upcoming
        case "projects": self = .projects
        case "allTasks": self = .allTasks
        case "statistics": self = .statistics
        case "notes": self = .notes
        default: return nil
        }
    }
}

public enum QuickCaptureMode: String, CaseIterable, Identifiable, Sendable {
    case task
    case note

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .task: "Task"
        case .note: "Note"
        }
    }
}

public enum CommandPaletteMode: String, CaseIterable, Identifiable, Sendable {
    /// The VS Code-style command palette (⇧⌘P): run an action.
    case commands
    /// The VS Code-style quick open (⌘P): jump to a view or an item.
    case goTo

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .commands: "Commands"
        case .goTo: "Go to"
        }
    }

    public var placeholder: String {
        switch self {
        case .commands: "Type a command…"
        case .goTo: "Go to a view, project, task or note…"
        }
    }

    public var emptyMessage: String {
        switch self {
        case .commands: "No matching commands"
        case .goTo: "No matching destinations"
        }
    }
}

/// A single modal surface at a time. Keeping this as one state value avoids
/// stacking several `.sheet` modifiers on the same view, which SwiftUI does
/// not reliably support.
public enum WorkspaceSheet: String, Identifiable, Sendable {
    case quickCapture
    case search
    case projectEditor
    case commandPalette
    case shortcuts
    case savedFilterEditor
    case missedReminders
    case settings

    public var id: String { rawValue }
}

@MainActor
@Observable
public final class NavigationModel {
    public private(set) var selection: SidebarSelection {
        didSet { defaults.set(selection.storageValue, forKey: PreferenceKeys.sidebarSelection) }
    }

    public var isSidebarCollapsed: Bool {
        didSet { defaults.set(isSidebarCollapsed, forKey: PreferenceKeys.sidebarCollapsed) }
    }

    public var isProjectsExpanded: Bool {
        didSet { defaults.set(isProjectsExpanded, forKey: PreferenceKeys.projectsExpanded) }
    }

    // Transient workspace coordination state
    public var selectedTaskID: UUID?
    public var selectedNoteID: UUID?
    public var presentedSheet: WorkspaceSheet?
    public var quickCaptureMode: QuickCaptureMode = .task
    public var editingProject: Project?
    public var editingSavedFilter: SavedFilter?
    public var commandPaletteMode: CommandPaletteMode = .commands

    @ObservationIgnored private var deferredPaletteAction: (() -> Void)?

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let restoreLast = defaults.object(forKey: PreferenceKeys.restoreLastView) as? Bool ?? true
        let stored = defaults.string(forKey: PreferenceKeys.sidebarSelection)
        let startupRaw = defaults.string(forKey: PreferenceKeys.startupView) ?? StartupView.inbox.rawValue
        let startup = StartupView(rawValue: startupRaw) ?? .inbox

        if restoreLast, let stored, let storedSelection = SidebarSelection(storageValue: stored) {
            selection = storedSelection
        } else {
            selection = startup.selection
        }

        isSidebarCollapsed = defaults.object(forKey: PreferenceKeys.sidebarCollapsed) as? Bool ?? false
        isProjectsExpanded = defaults.object(forKey: PreferenceKeys.projectsExpanded) as? Bool ?? true
    }

    public func select(_ selection: SidebarSelection) {
        guard self.selection != selection else { return }
        withAnimation(SlateMotion.selection) {
            self.selection = selection
            if selection == .notes || selection == .statistics || selection == .projects {
                selectedTaskID = nil
            }
        }
    }

    public func openTask(_ id: UUID) {
        withAnimation(SlateMotion.content) {
            selectedTaskID = id
        }
    }

    public func closeTaskInspector() {
        withAnimation(SlateMotion.content) {
            selectedTaskID = nil
        }
    }

    public func openNote(_ id: UUID) {
        withAnimation(SlateMotion.selection) {
            selectedTaskID = nil
            selectedNoteID = id
            selection = .notes
        }
    }

    public func presentQuickCapture(mode: QuickCaptureMode = .task) {
        quickCaptureMode = mode
        presentedSheet = .quickCapture
    }

    public func presentSearch() {
        presentedSheet = .search
    }

    public func presentCommandPalette(_ mode: CommandPaletteMode = .commands) {
        deferredPaletteAction = nil
        commandPaletteMode = mode
        presentedSheet = .commandPalette
    }

    /// Runs a palette action only after the sheet has finished dismissing, so an
    /// action that opens another sheet (capture, project editor) is not dropped.
    func deferPaletteAction(_ action: @escaping () -> Void) {
        deferredPaletteAction = action
    }

    func runDeferredPaletteAction() {
        let action = deferredPaletteAction
        deferredPaletteAction = nil
        guard let action else { return }
        // Defer one turn of the run loop so the dismissing sheet finishes its
        // transition before the next one is presented.
        DispatchQueue.main.async {
            action()
        }
    }

    public func presentShortcuts() {
        presentedSheet = .shortcuts
    }

    public func presentNewProject() {
        editingProject = nil
        presentedSheet = .projectEditor
    }

    public func presentEditProject(_ project: Project) {
        editingProject = project
        presentedSheet = .projectEditor
    }

    public func presentNewSavedFilter() {
        editingSavedFilter = nil
        presentedSheet = .savedFilterEditor
    }

    public func presentEditSavedFilter(_ filter: SavedFilter) {
        editingSavedFilter = filter
        presentedSheet = .savedFilterEditor
    }

    public func presentMissedReminders() {
        presentedSheet = .missedReminders
    }

    public func presentSettings() {
        presentedSheet = .settings
    }

    public func toggleSidebar() {
        withAnimation(SlateMotion.sidebar) {
            isSidebarCollapsed.toggle()
        }
    }

    /// `⌘J` mirrors the VS Code panel toggle. With no inspector open it picks
    /// the first actionable task in the current section; otherwise it closes.
    public func toggleTaskInspector(workspace: WorkspaceModel) {
        if selectedTaskID != nil {
            closeTaskInspector()
            return
        }

        let candidate: TaskItem?
        switch selection {
        case .inbox:
            candidate = workspace.inboxTasks.first(where: { !$0.isCompleted })
        case .today:
            candidate = workspace.overdueTasks.first ?? workspace.dueTodayTasks.first
        case .upcoming:
            candidate = workspace.upcomingTasks.first
        case .allTasks:
            candidate = workspace.tasks.first(where: { !$0.isCompleted })
        case let .project(id):
            candidate = workspace.tasks(inProject: id).first(where: { !$0.isCompleted })
        case let .savedFilter(id):
            candidate = workspace.savedFilter(id: id)
                .map { workspace.tasks(matching: $0).first }
                ?? nil
        case .projects, .statistics, .notes:
            candidate = nil
        }

        if let candidate {
            openTask(candidate.id)
        }
    }

    public func setSidebarCollapsed(_ collapsed: Bool) {
        guard isSidebarCollapsed != collapsed else { return }
        withAnimation(SlateMotion.sidebar) {
            isSidebarCollapsed = collapsed
        }
    }

    /// Keeps a restored selection from pointing at a project or smart view that
    /// was deleted.
    public func reconcile(with projects: [Project], savedFilters: [SavedFilter] = []) {
        if case let .project(id) = selection,
           !projects.contains(where: { $0.id == id }) {
            selection = .projects
        }
        if case let .savedFilter(id) = selection,
           !savedFilters.contains(where: { $0.id == id }) {
            selection = .allTasks
        }
    }
}
