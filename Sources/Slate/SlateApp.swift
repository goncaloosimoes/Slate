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
            SlateCommands(navigation: bootstrap.navigation)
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

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Task") {
                navigation.presentQuickCapture(mode: .task)
            }
            .keyboardShortcut("n", modifiers: [.command])

            Button("New Note") {
                navigation.presentQuickCapture(mode: .note)
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])

            Button("New Project") {
                navigation.presentNewProject()
            }
            .keyboardShortcut("n", modifiers: [.command, .option])

            Divider()

            Button("Search Workspace…") {
                navigation.presentSearch()
            }
            .keyboardShortcut("k", modifiers: [.command])
        }

        CommandGroup(after: .sidebar) {
            Button("Toggle Sidebar") {
                navigation.toggleSidebar()
            }
            .keyboardShortcut("\\", modifiers: [.command])

            Divider()

            Button("Inbox") { navigation.select(.inbox) }
                .keyboardShortcut("1", modifiers: [.command])
            Button("Today") { navigation.select(.today) }
                .keyboardShortcut("2", modifiers: [.command])
            Button("Projects") { navigation.select(.projects) }
                .keyboardShortcut("3", modifiers: [.command])
            Button("All Tasks") { navigation.select(.allTasks) }
                .keyboardShortcut("4", modifiers: [.command])
            Button("Statistics") { navigation.select(.statistics) }
                .keyboardShortcut("5", modifiers: [.command])
            Button("Notes") { navigation.select(.notes) }
                .keyboardShortcut("6", modifiers: [.command])
        }
    }
}
