import AppKit
import SwiftUI
import SlateCore

public struct RootView: View {
    private let workspace: WorkspaceModel?
    private let navigation: NavigationModel
    private let startupError: String?

    @Environment(\.colorScheme) private var systemColorScheme
    @AppStorage(PreferenceKeys.appearanceMode) private var appearanceRaw: String = AppearanceMode.dark.rawValue
    @AppStorage(PreferenceKeys.accent) private var accentRaw: String = AccentChoice.iris.rawValue

    public init(workspace: WorkspaceModel?, navigation: NavigationModel, startupError: String? = nil) {
        self.workspace = workspace
        self.navigation = navigation
        self.startupError = startupError
    }

    private var appearance: AppearanceMode {
        AppearanceMode(rawValue: appearanceRaw) ?? .dark
    }

    private var accent: AccentChoice {
        AccentChoice(rawValue: accentRaw) ?? .iris
    }

    private var theme: SlateTheme {
        SlateTheme.resolve(appearance: appearance, system: systemColorScheme, accent: accent)
    }

    private var preferredScheme: ColorScheme? {
        switch appearance {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    public var body: some View {
        ZStack {
            theme.palette.background.ignoresSafeArea()

            if let startupError {
                StartupFailureView(message: startupError, theme: theme)
            } else if let workspace {
                workspaceContent(workspace)
            } else {
                StartupFailureView(message: "The library could not be opened.", theme: theme)
            }
        }
        .environment(\.slateTheme, theme)
        .preferredColorScheme(preferredScheme)
        .tint(theme.accent)
        .frame(
            minWidth: SlateLayout.minWindowWidth,
            idealWidth: 1180,
            maxWidth: .infinity,
            minHeight: SlateLayout.minWindowHeight,
            idealHeight: 760,
            maxHeight: .infinity
        )
    }

    @ViewBuilder
    private func workspaceContent(_ workspace: WorkspaceModel) -> some View {
        Group {
            switch workspace.state {
            case .loading:
                LaunchView()
            case .failed(let message):
                WorkspaceFailureView(message: message, workspace: workspace)
            case .ready:
                AppShell()
                    .environment(workspace)
                    .environment(navigation)
            }
        }
        .task {
            workspace.loadIfNeeded()
            navigation.reconcile(with: workspace.projects)
        }
        .onChange(of: workspace.state) { _, newState in
            if newState == .ready {
                navigation.reconcile(with: workspace.projects)
            }
        }
        .onChange(of: workspace.projects.map(\.id)) { _, _ in
            navigation.reconcile(with: workspace.projects)
        }
    }
}

private struct AppShell: View {
    @Environment(\.slateTheme) private var theme
    @Environment(NavigationModel.self) private var navigation
    @Environment(WorkspaceModel.self) private var workspace
    @AppStorage(PreferenceKeys.sidebarWidth) private var sidebarWidth: Double = Double(SlateLayout.sidebarWidth)
    @AppStorage(PreferenceKeys.taskInspectorWidth) private var taskInspectorWidth: Double = Double(SlateLayout.taskInspectorWidth)

    var body: some View {
        @Bindable var nav = navigation
        VStack(spacing: 0) {
            if let errorMessage = workspace.lastError {
                HStack(spacing: SlateSpacing.md) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.palette.warning)
                    Text(errorMessage)
                        .font(SlateFont.small)
                        .foregroundStyle(theme.palette.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    Button("Dismiss") {
                        workspace.clearError()
                    }
                    .buttonStyle(.plain)
                    .font(SlateFont.captionMedium)
                    .foregroundStyle(theme.accent)
                }
                .padding(.horizontal, SlateSpacing.xl)
                .padding(.vertical, 8)
                .background(theme.palette.raised)

                Rectangle()
                    .fill(theme.palette.border)
                    .frame(height: 1)
            }

            if !workspace.missedReminders.isEmpty {
                MissedRemindersBanner()

                Rectangle()
                    .fill(theme.palette.border)
                    .frame(height: 1)
            }

            HStack(spacing: 0) {
                if !navigation.isSidebarCollapsed {
                    SidebarView()
                        .frame(width: CGFloat(sidebarWidth))
                        .transition(.move(edge: .leading).combined(with: .opacity))

                    SlatePanelResizer(
                        width: Binding(
                            get: { CGFloat(sidebarWidth) },
                            set: { sidebarWidth = Double($0) }
                        ),
                        range: SlateLayout.sidebarMinWidth...SlateLayout.sidebarMaxWidth,
                        direction: .trailing
                    )
                }

                ContentRouter()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if let taskID = navigation.selectedTaskID {
                    SlatePanelResizer(
                        width: Binding(
                            get: { CGFloat(taskInspectorWidth) },
                            set: { taskInspectorWidth = Double($0) }
                        ),
                        range: SlateLayout.taskInspectorMinWidth...SlateLayout.taskInspectorMaxWidth,
                        direction: .leading
                    )

                    TaskInspectorView(taskID: taskID)
                        .frame(width: CGFloat(taskInspectorWidth))
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
        }
        .background(theme.palette.background)
        .animation(SlateMotion.sidebar, value: navigation.isSidebarCollapsed)
        .animation(SlateMotion.content, value: navigation.selectedTaskID)
        .animation(SlateMotion.content, value: workspace.lastUndoToast?.id)
        .environment(\.slateTheme, theme)
        .overlay(alignment: .bottom) {
            if let toast = workspace.lastUndoToast {
                UndoToastView(
                    toast: toast,
                    onUndo: { workspace.undo() },
                    onDismiss: { workspace.dismissUndoToast() }
                )
                .padding(.bottom, SlateSpacing.xxl)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .task(id: workspace.lastUndoToast?.id) {
            guard let toastID = workspace.lastUndoToast?.id else { return }
            try? await Task.sleep(for: .seconds(8))
            if workspace.lastUndoToast?.id == toastID {
                withAnimation(SlateMotion.content) {
                    workspace.dismissUndoToast()
                }
            }
        }
        .onChange(of: navigation.selectedTaskID) { _, id in
            recordTaskIfNeeded(id)
        }
        .onChange(of: navigation.selectedNoteID) { _, id in
            guard let id, let note = workspace.findNote(id: id) else { return }
            workspace.recordRecentItem(
                id: note.id,
                kind: .note,
                title: note.displayTitle,
                subtitle: note.excerpt.isEmpty ? "Note" : note.excerpt
            )
        }
        .onChange(of: navigation.selection) { _, selection in
            guard case let .project(id) = selection,
                  let project = workspace.findProject(id: id) else { return }
            workspace.recordRecentItem(
                id: project.id,
                kind: .project,
                title: project.displayName,
                subtitle: project.summary.isEmpty ? "Project" : project.summary
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            workspace.refreshMissedReminders()
            workspace.syncPendingReminderNotifications()
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                if Task.isCancelled { break }
                workspace.refreshMissedReminders()
            }
        }
        .sheet(item: $nav.presentedSheet, onDismiss: { navigation.runDeferredPaletteAction() }) { sheet in
            presentedSheet(sheet)
                .environment(workspace)
                .environment(navigation)
                .environment(\.slateTheme, theme)
        }
    }

    private func recordTaskIfNeeded(_ id: UUID?) {
        guard let id, let task = workspace.findTask(id: id) else { return }
        let subtitle: String
        if let projectID = task.projectID, let project = workspace.findProject(id: projectID) {
            subtitle = project.displayName
        } else if task.isInbox {
            subtitle = "Inbox"
        } else {
            subtitle = "Task"
        }
        workspace.recordRecentItem(id: task.id, kind: .task, title: task.displayTitle, subtitle: subtitle)
    }

    @ViewBuilder
    private func presentedSheet(_ sheet: WorkspaceSheet) -> some View {
        switch sheet {
        case .quickCapture:
            QuickCaptureSheet()
        case .search:
            QuickSearchSheet()
        case .projectEditor:
            ProjectEditorSheet(existingProject: navigation.editingProject)
        case .commandPalette:
            CommandPaletteSheet { action in
                navigation.deferPaletteAction(action)
            }
        case .shortcuts:
            KeyboardShortcutsSheet()
        case .missedReminders:
            MissedRemindersSheet()
        case .settings:
            SettingsView(workspace: workspace, navigation: navigation)
        }
    }
}

private struct LaunchView: View {
    @Environment(\.slateTheme) private var theme

    var body: some View {
        VStack(spacing: 14) {
            BrandMark(size: 40)
            Text(AppBrand.name)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.palette.textPrimary)
            ProgressView()
                .controlSize(.small)
                .tint(theme.accent)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel("Opening \(AppBrand.name)")
    }
}

private struct StartupFailureView: View {
    let message: String
    let theme: SlateTheme

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: SlateRadius.lg, style: .continuous)
                    .fill(theme.palette.surface)
                RoundedRectangle(cornerRadius: SlateRadius.lg, style: .continuous)
                    .strokeBorder(theme.palette.border, lineWidth: 1)
                Image(systemName: "externaldrive.badge.exclamationmark")
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(theme.palette.warning)
            }
            .frame(width: 54, height: 54)

            Text("Unable to open your library")
                .font(SlateFont.emptyTitle)
                .foregroundStyle(theme.palette.textPrimary)
                .padding(.top, SlateSpacing.xxl)

            Text(message)
                .font(SlateFont.small)
                .foregroundStyle(theme.palette.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
                .padding(.top, SlateSpacing.sm)

            HStack(spacing: SlateSpacing.md) {
                SlateButton("Reveal Library Folder", systemImage: "folder") {
                    NSWorkspace.shared.open(
                        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                            .appendingPathComponent(AppBrand.storageFolderName)
                    )
                }
                SlateButton("Quit", kind: .quiet) {
                    NSApplication.shared.terminate(nil)
                }
            }
            .padding(.top, SlateSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct WorkspaceFailureView: View {
    let message: String
    let workspace: WorkspaceModel

    @Environment(\.slateTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: SlateRadius.lg, style: .continuous)
                    .fill(theme.palette.surface)
                RoundedRectangle(cornerRadius: SlateRadius.lg, style: .continuous)
                    .strokeBorder(theme.palette.border, lineWidth: 1)
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(theme.palette.warning)
            }
            .frame(width: 54, height: 54)

            Text("The library could not be loaded")
                .font(SlateFont.emptyTitle)
                .foregroundStyle(theme.palette.textPrimary)
                .padding(.top, SlateSpacing.xxl)

            Text(message)
                .font(SlateFont.small)
                .foregroundStyle(theme.palette.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .frame(maxWidth: 460)
                .padding(.top, SlateSpacing.sm)

            HStack(spacing: SlateSpacing.md) {
                SlateButton("Try Again", systemImage: "arrow.clockwise", kind: .primary) {
                    workspace.retry()
                }
                SlateButton("Reveal Library Folder", systemImage: "folder", kind: .quiet) {
                    NSWorkspace.shared.open(workspace.libraryInfo.rootURL)
                }
            }
            .padding(.top, SlateSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
