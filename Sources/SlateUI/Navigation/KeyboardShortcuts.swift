import SwiftUI

/// The single source of truth for every global shortcut in the app. The menu
/// commands, the command palette and the shortcuts sheet all read from here so
/// the displayed key equivalents can never drift from the real bindings.
public enum SlateShortcut: String, CaseIterable, Identifiable, Sendable {
    case commandPalette
    case newTask
    case newNote
    case search
    case toggleSidebar
    case inbox
    case today
    case notes
    case settings

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .commandPalette: "Command Palette"
        case .newTask: "New Task"
        case .newNote: "New Note"
        case .search: "Search Workspace"
        case .toggleSidebar: "Toggle Sidebar"
        case .inbox: "Go to Inbox"
        case .today: "Go to Today"
        case .notes: "Go to Notes"
        case .settings: "Settings"
        }
    }

    public var shortTitle: String {
        switch self {
        case .inbox: "Inbox"
        case .today: "Today"
        case .notes: "Notes"
        default: title
        }
    }

    public var systemImage: String {
        switch self {
        case .commandPalette: "command"
        case .newTask: "plus.circle"
        case .newNote: "square.and.pencil"
        case .search: "magnifyingglass"
        case .toggleSidebar: "sidebar.left"
        case .inbox: "tray"
        case .today: "sun.max"
        case .notes: "note.text"
        case .settings: "gearshape"
        }
    }

    public var key: KeyEquivalent {
        switch self {
        case .commandPalette: "p"
        case .newTask: "t"
        case .newNote: "n"
        case .search: "k"
        case .toggleSidebar: "b"
        case .inbox: "1"
        case .today: "2"
        case .notes: "3"
        case .settings: ","
        }
    }

    public var modifiers: EventModifiers {
        switch self {
        case .commandPalette:
            [.command, .shift]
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
        case .commandPalette, .settings:
            .general
        case .newTask, .newNote, .search:
            .capture
        case .inbox, .today, .notes:
            .navigate
        case .toggleSidebar:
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
        case .notes: select(.notes)
        default: break
        }
    }
}
