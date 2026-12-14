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
    case projects
    case allTasks
    case statistics
    case notes
    case project(UUID)

    public var storageValue: String {
        switch self {
        case .inbox: "inbox"
        case .today: "today"
        case .projects: "projects"
        case .allTasks: "allTasks"
        case .statistics: "statistics"
        case .notes: "notes"
        case let .project(id): "project:\(id.uuidString)"
        }
    }

    public init?(storageValue: String) {
        if storageValue.hasPrefix("project:"),
           let id = UUID(uuidString: String(storageValue.dropFirst("project:".count))) {
            self = .project(id)
            return
        }
        switch storageValue {
        case "inbox": self = .inbox
        case "today": self = .today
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
    public var isQuickCapturePresented: Bool = false
    public var quickCaptureMode: QuickCaptureMode = .task
    public var isSearchPresented: Bool = false
    public var isNewProjectPresented: Bool = false
    public var editingProject: Project?
    public var isCommandPalettePresented: Bool = false
    public var commandPaletteMode: CommandPaletteMode = .commands
    public var isShortcutsPresented: Bool = false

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
        isQuickCapturePresented = true
    }

    public func presentSearch() {
        isSearchPresented = true
    }

    public func presentCommandPalette(_ mode: CommandPaletteMode = .commands) {
        deferredPaletteAction = nil
        commandPaletteMode = mode
        isCommandPalettePresented = true
    }

    /// Runs a palette action only after the sheet has finished dismissing, so an
    /// action that opens another sheet (capture, project editor) is not dropped.
    func deferPaletteAction(_ action: @escaping () -> Void) {
        deferredPaletteAction = action
    }

    func runDeferredPaletteAction() {
        let action = deferredPaletteAction
        deferredPaletteAction = nil
        action?()
    }

    public func presentShortcuts() {
        isShortcutsPresented = true
    }

    public func presentNewProject() {
        editingProject = nil
        isNewProjectPresented = true
    }

    public func presentEditProject(_ project: Project) {
        editingProject = project
        isNewProjectPresented = true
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
        case .allTasks:
            candidate = workspace.tasks.first(where: { !$0.isCompleted })
        case let .project(id):
            candidate = workspace.tasks(inProject: id).first(where: { !$0.isCompleted })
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

    /// Keeps a restored selection from pointing at a project that was deleted.
    public func reconcile(with projects: [Project]) {
        if case let .project(id) = selection,
           !projects.contains(where: { $0.id == id }) {
            selection = .projects
        }
    }
}
