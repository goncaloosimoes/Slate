import AppKit
import SwiftUI
import SlateCore
import SlateUI

@MainActor
final class AppBootstrap {
    static let shared = AppBootstrap()

    let navigation: NavigationModel
    let workspace: WorkspaceModel?
    let startupError: String?

    private init() {
        navigation = NavigationModel()
        do {
            let dependencies = try AppDependencies.live()
            workspace = WorkspaceModel(
                dependencies: dependencies,
                reminderScheduler: UserNotificationReminderScheduler()
            )
            startupError = nil
        } catch {
            workspace = nil
            startupError = error.localizedDescription
        }
    }

    func shutdown() {
        workspace?.shutdown()
    }
}

@main
@MainActor
struct SlateApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    private let bootstrap = AppBootstrap.shared

    var body: some Scene {
        WindowGroup(AppBrand.name) {
            RootView(
                workspace: bootstrap.workspace,
                navigation: bootstrap.navigation,
                startupError: bootstrap.startupError
            )
        }
        .defaultSize(width: 1180, height: 760)
        .defaultPosition(.center)
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .commands {
            SlateCommands(navigation: bootstrap.navigation, workspace: bootstrap.workspace)
        }

        Settings {
            SettingsView(workspace: bootstrap.workspace, navigation: bootstrap.navigation)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        NSApp.setActivationPolicy(.regular)
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppBootstrap.shared.shutdown()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            sender.windows.first(where: { $0.canBecomeMain })?.makeKeyAndOrderFront(nil)
        }
        return true
    }
}

struct SlateCommands: Commands {
    let navigation: NavigationModel
    let workspace: WorkspaceModel?

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Task") {
                navigation.presentQuickCapture(mode: .task)
            }
            .slateShortcut(.newTask)

            Button("New Note") {
                navigation.presentQuickCapture(mode: .note)
            }
            .slateShortcut(.newNote)

            Button("New Project") {
                navigation.presentNewProject()
            }
            .slateShortcut(.newProject)

            Divider()

            Button("Search Workspace…") {
                navigation.presentSearch()
            }
            .slateShortcut(.search)
        }

        // A VS Code-style View menu: the palette and the panel toggle live
        // next to the sidebar controls.
        CommandGroup(after: .sidebar) {
            Button("Command Palette…") {
                navigation.presentCommandPalette(.commands)
            }
            .slateShortcut(.commandPalette)

            Button("Keyboard Shortcuts…") {
                navigation.presentShortcuts()
            }
            .slateShortcut(.shortcutsHelp)

            Divider()

            Button("Toggle Sidebar") {
                navigation.toggleSidebar()
            }
            .slateShortcut(.toggleSidebar)

            Button("Toggle Task Inspector") {
                if let workspace {
                    navigation.toggleTaskInspector(workspace: workspace)
                }
            }
            .disabled(workspace == nil)
            .slateShortcut(.toggleInspector)
        }

        CommandMenu("Go") {
            Button("Go to Anything…") {
                navigation.presentCommandPalette(.goTo)
            }
            .slateShortcut(.quickOpen)

            Divider()

            Button(SlateShortcut.inbox.shortTitle) { navigation.select(.inbox) }
                .slateShortcut(.inbox)
            Button(SlateShortcut.today.shortTitle) { navigation.select(.today) }
                .slateShortcut(.today)
            Button(SlateShortcut.projects.shortTitle) { navigation.select(.projects) }
                .slateShortcut(.projects)
            Button(SlateShortcut.allTasks.shortTitle) { navigation.select(.allTasks) }
                .slateShortcut(.allTasks)
            Button(SlateShortcut.statistics.shortTitle) { navigation.select(.statistics) }
                .slateShortcut(.statistics)
            Button(SlateShortcut.notes.shortTitle) { navigation.select(.notes) }
                .slateShortcut(.notes)
        }
    }
}
