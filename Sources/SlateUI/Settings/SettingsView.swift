import AppKit
import SwiftUI
import UniformTypeIdentifiers
import SlateCore

public struct SettingsView: View {
    private let workspace: WorkspaceModel?
    private let navigation: NavigationModel

    @Environment(\.colorScheme) private var systemColorScheme
    @AppStorage(PreferenceKeys.appearanceMode) private var appearanceRaw: String = AppearanceMode.dark.rawValue
    @AppStorage(PreferenceKeys.accent) private var accentRaw: String = AccentChoice.iris.rawValue
    @State private var tab: SettingsTab

    public init(workspace: WorkspaceModel?, navigation: NavigationModel, initialTab: SettingsTab = .general) {
        self.workspace = workspace
        self.navigation = navigation
        _tab = State(initialValue: initialTab)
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
        HStack(spacing: 0) {
            settingsSidebar
                .frame(width: 188)

            Rectangle()
                .fill(theme.palette.border)
                .frame(width: 1)

            settingsContent
        }
        .frame(width: SlateLayout.settingsWidth, height: SlateLayout.settingsHeight)
        .background(theme.palette.background)
        .environment(\.slateTheme, theme)
        .environment(navigation)
        .preferredColorScheme(preferredScheme)
        .tint(theme.accent)
    }

    private var settingsSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: SlateSpacing.md) {
                BrandMark(size: 20)
                Text("Settings")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.palette.textPrimary)
            }
            .padding(.horizontal, 14)
            .padding(.top, 22)
            .padding(.bottom, 20)

            VStack(spacing: 1) {
                ForEach(SettingsTab.allCases) { item in
                    SidebarRow(
                        title: item.title,
                        systemImage: item.systemImage,
                        isSelected: tab == item
                    ) {
                        withAnimation(SlateMotion.content) { tab = item }
                    }
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            Text("\(AppBrand.name) \(AppBrand.version)")
                .font(SlateFont.caption)
                .foregroundStyle(theme.palette.textDisabled)
                .padding(.horizontal, 24)
                .padding(.bottom, 18)
        }
        .background(theme.palette.sidebar)
    }

    @ViewBuilder
    private var settingsContent: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(tab.title)
                        .font(SlateFont.pageTitle)
                        .foregroundStyle(theme.palette.textPrimary)
                    Text(tab.subtitle)
                        .font(SlateFont.small)
                        .foregroundStyle(theme.palette.textSecondary)
                }
                Spacer()
            }
            .padding(.horizontal, 28)
            .padding(.top, 24)
            .padding(.bottom, 16)

            Rectangle()
                .fill(theme.palette.border)
                .frame(height: 1)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: SlateSpacing.xxxl) {
                    switch tab {
                    case .general:
                        GeneralSettingsPane(navigation: navigation)
                    case .appearance:
                        AppearanceSettingsPane(
                            appearanceRaw: $appearanceRaw,
                            accentRaw: $accentRaw,
                            systemIsDark: systemColorScheme == .dark
                        )
                    case .data:
                        DataSettingsPane(workspace: workspace)
                    case .about:
                        AboutPane()
                    }
                }
                .padding(28)
            }
            .scrollIndicators(.hidden)
        }
        .background(theme.palette.background)
    }
}

public enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case appearance
    case data
    case about

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .general: "General"
        case .appearance: "Appearance"
        case .data: "Data"
        case .about: "About"
        }
    }

    public var subtitle: String {
        switch self {
        case .general: "Startup, sidebar and safety preferences."
        case .appearance: "Theme and accent, applied across the app."
        case .data: "Your local library and attachments."
        case .about: "About this build."
        }
    }

    public var systemImage: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "paintbrush"
        case .data: "externaldrive"
        case .about: "info.circle"
        }
    }
}

// MARK: - General

private struct GeneralSettingsPane: View {
    let navigation: NavigationModel

    @Environment(\.slateTheme) private var theme
    @AppStorage(PreferenceKeys.startupView) private var startupRaw: String = StartupView.inbox.rawValue
    @AppStorage(PreferenceKeys.restoreLastView) private var restoreLastView: Bool = true
    @AppStorage(PreferenceKeys.confirmDeletions) private var confirmDeletions: Bool = true

    private var startupBinding: Binding<StartupView> {
        Binding(
            get: { StartupView(rawValue: startupRaw) ?? .inbox },
            set: { startupRaw = $0.rawValue }
        )
    }

    private var sidebarBinding: Binding<Bool> {
        Binding(
            get: { !navigation.isSidebarCollapsed },
            set: { navigation.setSidebarCollapsed(!$0) }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SlateSpacing.xxxl) {
            SettingsSection("Startup") {
                SettingsRow(
                    "Open to",
                    subtitle: "The section shown when no previous location is restored.",
                    systemImage: "rectangle.stack"
                ) {
                    Picker("Open to", selection: startupBinding) {
                        ForEach(StartupView.allCases) { view in
                            Text(view.displayName).tag(view)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 150)
                }

                SettingsRow(
                    "Restore last location",
                    subtitle: "Return to the section you used last, instead of the startup section.",
                    systemImage: "clock.arrow.circlepath",
                    showsTopDivider: true
                ) {
                    Toggle("Restore last location", isOn: $restoreLastView)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .tint(theme.accent)
                }
            }

            SettingsSection("Sidebar") {
                SettingsRow(
                    "Show sidebar",
                    subtitle: "The sidebar can also be toggled from any page or with ⌘B.",
                    systemImage: "sidebar.left"
                ) {
                    Toggle("Show sidebar", isOn: sidebarBinding)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .tint(theme.accent)
                }
            }

            SettingsSection("Safety") {
                SettingsRow(
                    "Confirm before deleting",
                    subtitle: "Ask before permanently removing projects, notes, tasks or folders.",
                    systemImage: "checkmark.shield"
                ) {
                    Toggle("Confirm before deleting", isOn: $confirmDeletions)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .tint(theme.accent)
                }
            }
        }
    }
}

// MARK: - Appearance

private struct AppearanceSettingsPane: View {
    @Binding var appearanceRaw: String
    @Binding var accentRaw: String
    let systemIsDark: Bool

    @Environment(\.slateTheme) private var theme

    private var selectedAppearance: AppearanceMode {
        AppearanceMode(rawValue: appearanceRaw) ?? .dark
    }

    private var selectedAccent: AccentChoice {
        AccentChoice(rawValue: accentRaw) ?? .iris
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SlateSpacing.xxxl) {
            SettingsSection("Theme", subtitle: "Dark is the default. System follows your Mac's appearance.") {
                HStack(spacing: SlateSpacing.lg) {
                    ForEach(AppearanceMode.allCases) { mode in
                        ThemePreviewCard(
                            mode: mode,
                            isSelected: selectedAppearance == mode,
                            previewIsDark: previewIsDark(for: mode),
                            accent: selectedAccent,
                            action: {
                                withAnimation(SlateMotion.content) {
                                    appearanceRaw = mode.rawValue
                                }
                            }
                        )
                    }
                }
                .padding(SlateSpacing.lg)
            }

            SettingsSection("Accent", subtitle: "Used for selection, focus rings and progress.") {
                HStack(spacing: SlateSpacing.xl) {
                    ForEach(AccentChoice.allCases) { choice in
                        AccentSwatch(
                            choice: choice,
                            isSelected: selectedAccent == choice,
                            isDark: theme.isDark
                        ) {
                            withAnimation(SlateMotion.content) {
                                accentRaw = choice.rawValue
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(SlateSpacing.lg)
            }
        }
    }

    private func previewIsDark(for mode: AppearanceMode) -> Bool {
        switch mode {
        case .system: systemIsDark
        case .light: false
        case .dark: true
        }
    }
}

private struct ThemePreviewCard: View {
    let mode: AppearanceMode
    let isSelected: Bool
    let previewIsDark: Bool
    let accent: AccentChoice
    let action: () -> Void

    @Environment(\.slateTheme) private var theme
    @State private var isHovered = false

    private var previewPalette: SlatePalette {
        previewIsDark ? .dark : .light
    }

    private var previewAccent: Color {
        Color(hex: accent.hex(dark: previewIsDark))
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: SlateSpacing.md) {
                miniWindow
                    .frame(height: 78)

                HStack(spacing: SlateSpacing.sm) {
                    Image(systemName: mode.symbolName)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(isSelected ? theme.accent : theme.palette.textTertiary)

                    Text(mode.displayName)
                        .font(SlateFont.smallMedium)
                        .foregroundStyle(theme.palette.textPrimary)

                    Spacer(minLength: 0)

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(theme.accent)
                    }
                }
            }
            .padding(SlateSpacing.md)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous)
                    .fill(isHovered ? theme.palette.raised : theme.palette.background)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous)
                    .strokeBorder(isSelected ? theme.accent.opacity(0.8) : theme.palette.border, lineWidth: isSelected ? 1.5 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(SlateMotion.hover) { isHovered = hovering }
        }
        .accessibilityLabel("\(mode.displayName) theme")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var miniWindow: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(previewPalette.background)
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(previewPalette.borderStrong, lineWidth: 1)
                )

            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 3) {
                        Circle().fill(previewAccent).frame(width: 5, height: 5)
                        RoundedRectangle(cornerRadius: 1)
                            .fill(previewPalette.textSecondary.opacity(0.8))
                            .frame(width: 24, height: 3)
                    }
                    .padding(.bottom, 4)

                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(previewAccent.opacity(0.35))
                        .frame(width: 38, height: 7)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(previewPalette.textSecondary.opacity(0.28))
                        .frame(width: 30, height: 4)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(previewPalette.textSecondary.opacity(0.18))
                        .frame(width: 34, height: 4)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 8)
                .frame(width: 60, alignment: .leading)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(previewPalette.sidebar)

                VStack(alignment: .leading, spacing: 5) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(previewPalette.textPrimary.opacity(0.72))
                        .frame(width: 52, height: 5)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(previewPalette.textSecondary.opacity(0.35))
                        .frame(width: 70, height: 3)
                    Spacer()
                    RoundedRectangle(cornerRadius: 3)
                        .strokeBorder(previewPalette.borderStrong, lineWidth: 1)
                        .frame(width: 68, height: 20)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }
}

private struct AccentSwatch: View {
    let choice: AccentChoice
    let isSelected: Bool
    let isDark: Bool
    let action: () -> Void

    @Environment(\.slateTheme) private var theme
    @State private var isHovered = false

    private var color: Color { Color(hex: choice.hex(dark: isDark)) }

    var body: some View {
        Button(action: action) {
            VStack(spacing: SlateSpacing.sm) {
                ZStack {
                    Circle()
                        .fill(color)
                        .frame(width: 26, height: 26)
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(isDark ? theme.palette.onAccent : .white)
                    }
                }
                .overlay(
                    Circle()
                        .strokeBorder(isSelected ? color.opacity(0.45) : .clear, lineWidth: 4)
                        .padding(-4)
                )
                .scaleEffect(isHovered ? 1.05 : 1)

                Text(choice.displayName)
                    .font(SlateFont.caption)
                    .foregroundStyle(isSelected ? theme.palette.textPrimary : theme.palette.textSecondary)
            }
            .frame(width: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(SlateMotion.hover) { isHovered = hovering }
        }
        .accessibilityLabel("\(choice.displayName) accent")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Data

private struct DataSettingsPane: View {
    let workspace: WorkspaceModel?

    @Environment(\.slateTheme) private var theme
    @State private var info: LibraryInfo?
    @State private var verification: VerificationState = .idle
    @State private var didCopyPath = false
    @State private var pendingRestoreURL: URL?
    @State private var showRestoreMode = false
    @State private var dataStatus: String?

    private enum VerificationState: Equatable {
        case idle
        case checking
        case healthy
        case failed(String)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SlateSpacing.xxxl) {
            SettingsSection("Library", subtitle: "Everything is stored on this Mac. No account or network connection is required.") {
                SettingsRow(
                    "Location",
                    subtitle: info?.rootURL.path ?? "Library unavailable",
                    systemImage: "folder"
                ) {
                    HStack(spacing: SlateSpacing.sm) {
                        SlateButton(didCopyPath ? "Copied" : "Copy Path", kind: .quiet, isSmall: true) {
                            copyPath()
                        }
                        SlateButton("Reveal", kind: .secondary, isSmall: true) {
                            if let url = info?.rootURL { NSWorkspace.shared.open(url) }
                        }
                    }
                }

                SettingsRow(
                    "Database",
                    subtitle: info.map { ByteCountFormatter.string(fromByteCount: $0.databaseBytes, countStyle: .file) } ?? "—",
                    systemImage: "cylinder",
                    showsTopDivider: true
                ) {
                    Text("library.sqlite")
                        .font(SlateFont.monoSmall)
                        .foregroundStyle(theme.palette.textTertiary)
                }
            }

            SettingsSection("Attachments") {
                SettingsRow(
                    "Stored files",
                    subtitle: attachmentSubtitle,
                    systemImage: "paperclip"
                ) {
                    SlateButton("Reveal", kind: .secondary, isSmall: true) {
                        if let url = info?.attachmentsURL { NSWorkspace.shared.open(url) }
                    }
                }
            }

            SettingsSection("Backup & Portability", subtitle: "Everything, including attachment files, travels in a single portable archive.") {
                SettingsRow(
                    "Export backup",
                    subtitle: "A JSON archive with tasks, notes, projects, smart views and attachments.",
                    systemImage: "arrow.down.doc"
                ) {
                    SlateButton("Export…", kind: .secondary, isSmall: true) {
                        exportBackup()
                    }
                    .disabled(workspace == nil)
                }

                SettingsRow(
                    "Restore backup",
                    subtitle: "Merge a backup into this library or replace everything.",
                    systemImage: "arrow.up.doc",
                    showsTopDivider: true
                ) {
                    SlateButton("Restore…", kind: .secondary, isSmall: true) {
                        chooseRestoreFile()
                    }
                    .disabled(workspace == nil)
                }

                SettingsRow(
                    "Export notes",
                    subtitle: "Write every note as a Markdown file into a folder.",
                    systemImage: "text.badge.arrow.up",
                    showsTopDivider: true
                ) {
                    SlateButton("Export…", kind: .secondary, isSmall: true) {
                        exportMarkdownNotes()
                    }
                    .disabled(workspace == nil)
                }

                if let dataStatus {
                    Text(dataStatus)
                        .font(SlateFont.caption)
                        .foregroundStyle(theme.palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, SlateSpacing.xs)
                }
            }

            SettingsSection("Maintenance", subtitle: "Quick checks operate only on your local library.") {
                SettingsRow(
                    "Library integrity",
                    subtitle: verificationSubtitle,
                    systemImage: "checkmark.seal"
                ) {
                    SlateButton(verification == .checking ? "Checking…" : "Verify", kind: .secondary, isSmall: true) {
                        verify()
                    }
                    .disabled(verification == .checking || workspace == nil)
                }
            }

            Text("Attachments are stored as separate files in an application-managed folder. The database only keeps their metadata and relative paths.")
                .font(SlateFont.caption)
                .foregroundStyle(theme.palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear(perform: refreshInfo)
        .confirmationDialog(
            "Restore Backup",
            isPresented: $showRestoreMode,
            titleVisibility: .visible
        ) {
            Button("Merge with Current Library") { restore(mode: .merge) }
            Button("Replace Current Library", role: .destructive) { restore(mode: .replace) }
            Button("Cancel", role: .cancel) {
                pendingRestoreURL = nil
            }
        } message: {
            Text("Merging keeps existing items and overwrites matching identifiers. Replacing deletes the current library first.")
        }
    }

    private var attachmentSubtitle: String {
        guard let info else { return "—" }
        let formatted = info.attachmentBytes == 0
            ? "0 KB"
            : ByteCountFormatter.string(fromByteCount: info.attachmentBytes, countStyle: .file)
        return "\(info.attachmentCount) file\(info.attachmentCount == 1 ? "" : "s") · \(formatted)"
    }

    private var verificationSubtitle: String {
        switch verification {
        case .idle: "Run a SQLite integrity check."
        case .checking: "Checking the database…"
        case .healthy: "The library is healthy."
        case .failed(let message): message
        }
    }

    private func refreshInfo() {
        info = workspace?.libraryInfo
    }

    private func copyPath() {
        guard let path = info?.rootURL.path else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(path, forType: .string)
        withAnimation(SlateMotion.content) { didCopyPath = true }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation(SlateMotion.content) { didCopyPath = false }
        }
    }

    private func verify() {
        guard let workspace else { return }
        verification = .checking
        let result = workspace.verifyDatabase()
        withAnimation(SlateMotion.content) {
            verification = result.lowercased() == "ok" ? .healthy : .failed(result)
        }
    }

    private func exportBackup() {
        guard let workspace else { return }
        let panel = NSSavePanel()
        panel.title = "Export \(AppBrand.name) Backup"
        panel.nameFieldStringValue = "Slate Backup \(Date.now.formatted(.dateTime.year().month().day())).json"
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try workspace.exportBackupData()
            try data.write(to: url, options: .atomic)
            dataStatus = "Backup saved to \(url.lastPathComponent) (\(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)))."
        } catch {
            dataStatus = "Could not export backup: \(error.localizedDescription)"
        }
    }

    private func chooseRestoreFile() {
        let panel = NSOpenPanel()
        panel.title = "Choose a \(AppBrand.name) Backup"
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        pendingRestoreURL = url
        showRestoreMode = true
    }

    private func restore(mode: BackupRestoreMode) {
        guard let workspace, let url = pendingRestoreURL else { return }
        defer { pendingRestoreURL = nil }
        do {
            let data = try Data(contentsOf: url)
            try workspace.restoreBackup(from: data, mode: mode)
            dataStatus = mode == .merge
                ? "Merged \(url.lastPathComponent) into this library."
                : "Replaced this library with \(url.lastPathComponent)."
            refreshInfo()
        } catch {
            dataStatus = "Could not restore backup: \(error.localizedDescription)"
        }
    }

    private func exportMarkdownNotes() {
        guard let workspace else { return }
        let panel = NSOpenPanel()
        panel.title = "Choose a Folder for Markdown Notes"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Export Here"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let count = try workspace.exportMarkdownNotes(to: url)
            dataStatus = "Exported \(count) \(count == 1 ? "note" : "notes") to \(url.lastPathComponent)."
        } catch {
            dataStatus = "Could not export notes: \(error.localizedDescription)"
        }
    }
}

// MARK: - About

private struct AboutPane: View {
    @Environment(\.slateTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            BrandMark(size: 56)
                .padding(.top, SlateSpacing.md)

            Text(AppBrand.name)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(theme.palette.textPrimary)
                .padding(.top, SlateSpacing.xl)

            Text(AppBrand.tagline)
                .font(SlateFont.body)
                .foregroundStyle(theme.palette.textSecondary)
                .padding(.top, SlateSpacing.xs)

            Text(AppBrand.shortDescription)
                .font(SlateFont.small)
                .foregroundStyle(theme.palette.textTertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
                .padding(.top, SlateSpacing.lg)

            Text("Version \(AppBrand.version) (\(AppBrand.build))")
                .font(SlateFont.caption)
                .foregroundStyle(theme.palette.textDisabled)
                .padding(.top, SlateSpacing.xl)

            SlateCard(padding: SlateSpacing.xl) {
                VStack(alignment: .leading, spacing: SlateSpacing.lg) {
                    aboutRow(icon: "swift", title: "Native SwiftUI", detail: "Adapted to macOS, not the web.")
                    aboutRow(icon: "externaldrive", title: "Local-first", detail: "Tasks, notes and files stay on this Mac.")
                    aboutRow(icon: "square.grid.2x2", title: "Plain Markdown", detail: "Your writing remains portable and readable.")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: 420)
            .padding(.top, SlateSpacing.xxxl)

            Spacer(minLength: SlateSpacing.xxxl)
        }
        .frame(maxWidth: .infinity)
    }

    private func aboutRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: SlateSpacing.lg) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(theme.accent)
                .frame(width: 18, height: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(SlateFont.smallMedium)
                    .foregroundStyle(theme.palette.textPrimary)
                Text(detail)
                    .font(SlateFont.small)
                    .foregroundStyle(theme.palette.textSecondary)
            }
        }
    }
}
