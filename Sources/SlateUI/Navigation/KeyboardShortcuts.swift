import SwiftUI

/// The single source of truth for every global shortcut in the app. The menu
/// commands, the command palette and the shortcuts sheet all read from here so
/// the displayed key equivalents can never drift from the real bindings.
public enum SlateShortcut: String, CaseIterable, Identifiable, Sendable {
    case commandPalette
    case quickOpen
    case newTask
    case newNote
    case newProject
    case search
    case toggleSidebar
    case toggleInspector
    case shortcutsHelp
    case inbox
    case today
    case upcoming
    case projects
    case allTasks
    case statistics
    case notes
    case settings

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .commandPalette: "Command Palette"
        case .quickOpen: "Go to Anything"
        case .newTask: "New Task"
        case .newNote: "New Note"
        case .newProject: "New Project"
        case .search: "Search Workspace"
        case .toggleSidebar: "Toggle Sidebar"
        case .toggleInspector: "Toggle Task Inspector"
        case .shortcutsHelp: "Keyboard Shortcuts"
        case .inbox: "Go to Inbox"
        case .today: "Go to Today"
        case .upcoming: "Go to Upcoming"
        case .projects: "Go to Projects"
        case .allTasks: "Go to All Tasks"
        case .statistics: "Go to Statistics"
        case .notes: "Go to Notes"
        case .settings: "Settings"
        }
    }

    public var shortTitle: String {
        switch self {
        case .inbox: "Inbox"
        case .today: "Today"
        case .projects: "Projects"
        case .allTasks: "All Tasks"
        case .statistics: "Statistics"
        case .notes: "Notes"
        default: title
        }
    }

    public var systemImage: String {
        switch self {
        case .commandPalette: "command"
        case .quickOpen: "arrow.right.circle"
        case .newTask: "plus.circle"
        case .newNote: "square.and.pencil"
        case .newProject: "square.stack.3d.up"
        case .search: "magnifyingglass"
        case .toggleSidebar: "sidebar.left"
        case .toggleInspector: "sidebar.right"
        case .shortcutsHelp: "keyboard"
        case .inbox: "tray"
        case .today: "sun.max"
        case .upcoming: "calendar"
        case .projects: "square.stack.3d.up"
        case .allTasks: "checklist"
        case .statistics: "chart.bar.xaxis"
        case .notes: "note.text"
        case .settings: "gearshape"
        }
    }

    public var key: KeyEquivalent {
        switch self {
        case .commandPalette: "p"
        case .quickOpen: "p"
        case .newTask: "n"
        case .newNote: "n"
        case .newProject: "n"
        case .search: "k"
        case .toggleSidebar: "b"
        case .toggleInspector: "j"
        case .shortcutsHelp: "/"
        case .inbox: "1"
        case .today: "2"
        case .upcoming: "7"
        case .projects: "3"
        case .allTasks: "4"
        case .statistics: "5"
        case .notes: "6"
        case .settings: ","
        }
    }

    public var modifiers: EventModifiers {
        switch self {
        case .commandPalette, .newNote:
            [.command, .shift]
        case .newProject:
            [.command, .option]
        case .settings:
            [.command]
        default:
            [.command]
        }
    }

    /// Human readable key equivalent, e.g. `⇧⌘P`.
    public var display: String {
        var result = ""
        if modifiers.contains(.control) { result += "⌃" }
        if modifiers.contains(.option) { result += "⌥" }
        if modifiers.contains(.shift) { result += "⇧" }
        if modifiers.contains(.command) { result += "⌘" }
        result += String(key.character).uppercased()
        return result
    }

    public var group: ShortcutGroup {
        switch self {
        case .commandPalette, .quickOpen, .shortcutsHelp, .settings:
            .general
        case .newTask, .newNote, .newProject, .search:
            .capture
        case .inbox, .today, .upcoming, .projects, .allTasks, .statistics, .notes:
            .navigate
        case .toggleSidebar, .toggleInspector:
            .workspace
        }
    }
}

public enum ShortcutGroup: String, CaseIterable, Identifiable, Sendable {
    case general
    case capture
    case navigate
    case workspace

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .general: "General"
        case .capture: "Capture"
        case .navigate: "Navigate"
        case .workspace: "Workspace"
        }
    }

    public var systemImage: String {
        switch self {
        case .general: "command"
        case .capture: "plus.circle"
        case .navigate: "arrow.right.circle"
        case .workspace: "rectangle.split.3x1"
        }
    }
}

public extension View {
    /// Applies a shared `SlateShortcut` binding to any menu item or button.
    @ViewBuilder
    func slateShortcut(_ shortcut: SlateShortcut) -> some View {
        keyboardShortcut(shortcut.key, modifiers: shortcut.modifiers)
    }
}

public extension NavigationModel {
    func select(shortcut: SlateShortcut) {
        switch shortcut {
        case .inbox: select(.inbox)
        case .today: select(.today)
        case .upcoming: select(.upcoming)
        case .projects: select(.projects)
        case .allTasks: select(.allTasks)
        case .statistics: select(.statistics)
        case .notes: select(.notes)
        default: break
        }
    }
}
