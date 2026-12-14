import SwiftUI
import SlateCore

struct SidebarView: View {
    @Environment(\.slateTheme) private var theme
    @Environment(NavigationModel.self) private var navigation
    @Environment(WorkspaceModel.self) private var workspace
    @State private var isSettingsHovered = false

    var body: some View {
        VStack(spacing: 0) {
            header

            quickActionsRow
                .padding(.horizontal, 10)
                .padding(.bottom, SlateSpacing.md)

            ScrollView(.vertical) {
                VStack(spacing: 1) {
                    SidebarRow(
                        title: "Inbox",
                        systemImage: "tray",
                        count: workspace.counts.inbox,
                        isSelected: navigation.selection == .inbox
                    ) {
                        navigation.select(.inbox)
                    }

                    SidebarRow(
                        title: "Today",
                        systemImage: "sun.max",
                        count: workspace.counts.today,
                        isSelected: navigation.selection == .today
                    ) {
                        navigation.select(.today)
                    }

                    SidebarRow(
                        title: "Upcoming",
                        systemImage: "calendar",
                        count: workspace.upcomingTasks.count,
                        isSelected: navigation.selection == .upcoming
                    ) {
                        navigation.select(.upcoming)
                    }

                    SidebarSectionLabel(
                        "Workspace",
                        trailingSymbol: "plus",
                        trailingHelp: "New Project (⌥⌘N)"
                    ) {
                        navigation.presentNewProject()
                    }

                    ProjectsDisclosureRow(
                        isSelected: navigation.selection == .projects,
                        isExpanded: navigation.isProjectsExpanded,
                        hasProjects: !workspace.projects.isEmpty,
                        onSelect: { navigation.select(.projects) },
                        onToggle: {
                            withAnimation(SlateMotion.content) {
                                navigation.isProjectsExpanded.toggle()
                            }
                        }
                    )

                    if navigation.isProjectsExpanded {
                        ForEach(workspace.projects) { project in
                            let openCount = workspace.tasks(inProject: project.id).filter { !$0.isCompleted }.count
                            ProjectSidebarRow(
                                project: project,
                                openTaskCount: openCount,
                                isSelected: navigation.selection == .project(project.id),
                                onDropBefore: { draggedID in
                                    withAnimation(SlateMotion.content) {
                                        workspace.reorderProject(draggedID, before: project.id)
                                    }
                                }
                            ) {
                                navigation.select(.project(project.id))
                            }
                        }
                    }

                    SidebarRow(
                        title: "All Tasks",
                        systemImage: "checklist",
                        count: workspace.counts.openTasks,
                        isSelected: navigation.selection == .allTasks
                    ) {
                        navigation.select(.allTasks)
                    }

                    SidebarRow(
                        title: "Statistics",
                        systemImage: "chart.bar.xaxis",
                        isSelected: navigation.selection == .statistics
                    ) {
                        navigation.select(.statistics)
                    }

                    SidebarSectionLabel(
                        "Smart Views",
                        trailingSymbol: "plus",
                        trailingHelp: "New Smart View"
                    ) {
                        navigation.presentNewSavedFilter()
                    }

                    if workspace.savedFilters.isEmpty {
                        HStack(spacing: SlateSpacing.sm) {
                            Image(systemName: "line.3.horizontal.decrease.circle")
                                .font(.system(size: 10))
                            Text("Save filters as smart views")
                                .font(SlateFont.micro)
                            Spacer()
                        }
                        .foregroundStyle(theme.palette.textDisabled)
                        .padding(.leading, 30)
                        .frame(height: 24)
                    } else {
                        ForEach(workspace.savedFilters) { filter in
                            SavedFilterSidebarRow(
                                filter: filter,
                                isSelected: navigation.selection == .savedFilter(filter.id),
                                onDropBefore: { draggedID in
                                    withAnimation(SlateMotion.content) {
                                        workspace.reorderSavedFilter(draggedID, before: filter.id)
                                    }
                                }
                            ) {
                                navigation.select(.savedFilter(filter.id))
                            }
                        }
                    }

                    SidebarSectionLabel("Notes")

                    SidebarRow(
                        title: "Notes",
                        systemImage: "note.text",
                        count: workspace.counts.notes,
                        isSelected: navigation.selection == .notes
                    ) {
                        navigation.select(.notes)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, SlateSpacing.lg)
            }
            .scrollIndicators(.hidden)

            settingsFooter
        }
        .background(theme.palette.sidebar)
    }

    private var header: some View {
        HStack(spacing: SlateSpacing.md) {
            BrandMark(size: 23)

            Text(AppBrand.name)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(theme.palette.textPrimary)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: SlateSpacing.xs)

            SlateIconButton(
                systemImage: "plus",
                help: "Quick Capture (⌘N)",
                size: 24
            ) {
                navigation.presentQuickCapture(mode: .task)
            }

            SlateIconButton(
                systemImage: "sidebar.left",
                help: "Hide Sidebar (⌘B)",
                size: 24
            ) {
                navigation.setSidebarCollapsed(true)
            }
        }
        .padding(.horizontal, 13)
        .padding(.top, 36)
        .padding(.bottom, 14)
        .background(WindowDragArea())
    }

    private var quickActionsRow: some View {
        VStack(spacing: 4) {
            SidebarQuickAction(
                title: "Search",
                systemImage: "magnifyingglass",
                shortcut: SlateShortcut.search.display,
                help: "Search Workspace (⌘K)"
            ) {
                navigation.presentSearch()
            }

            SidebarQuickAction(
                title: "Commands",
                systemImage: "command",
                shortcut: SlateShortcut.commandPalette.display,
                help: "Command Palette (\(SlateShortcut.commandPalette.display))"
            ) {
                navigation.presentCommandPalette(.commands)
            }
        }
    }

    private var settingsFooter: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(theme.palette.border)
                .frame(height: 1)

            Button {
                navigation.presentSettings()
            } label: {
                HStack(spacing: SlateSpacing.md) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(theme.palette.textTertiary)
                        .frame(width: 16, height: 16)

                    Text("Settings")
                        .font(SlateFont.nav)
                        .foregroundStyle(theme.palette.textSecondary)

                    Spacer(minLength: 0)

                    Text("⌘,")
                        .font(SlateFont.caption)
                        .foregroundStyle(theme.palette.textDisabled)
                }
                .padding(.horizontal, SlateSpacing.md)
                .frame(height: 30)
                .background(
                    RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                        .fill(isSettingsHovered ? theme.palette.hover : .clear)
                )
                .contentShape(RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous))
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                withAnimation(SlateMotion.hover) { isSettingsHovered = hovering }
            }
            .help("Settings (⌘,)")
            .padding(.horizontal, 10)
            .padding(.vertical, SlateSpacing.md)
        }
    }
}

private struct SidebarQuickAction: View {
    let title: String
    let systemImage: String
    let shortcut: String
    let help: String
    let action: () -> Void

    @Environment(\.slateTheme) private var theme
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: SlateSpacing.sm) {
                Image(systemName: systemImage)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.palette.textTertiary)
                Text(title)
                    .font(SlateFont.small)
                    .foregroundStyle(theme.palette.textTertiary)
                Spacer()
                Text(shortcut)
                    .font(SlateFont.micro)
                    .foregroundStyle(theme.palette.textDisabled)
            }
            .padding(.horizontal, SlateSpacing.md)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                    .fill(isHovered ? theme.palette.hover : theme.palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                    .strokeBorder(theme.palette.border, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(SlateMotion.hover) { isHovered = hovering }
        }
        .help(help)
    }
}

private struct ProjectsDisclosureRow: View {
    let isSelected: Bool
    let isExpanded: Bool
    let hasProjects: Bool
    let onSelect: () -> Void
    let onToggle: () -> Void

    @Environment(\.slateTheme) private var theme
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onSelect) {
                HStack(spacing: SlateSpacing.md) {
                    Image(systemName: "square.stack.3d.up")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(isSelected ? theme.accent : theme.palette.textTertiary)
                        .frame(width: 16, height: 16)

                    Text("Projects")
                        .font(SlateFont.nav)
                        .foregroundStyle(isSelected ? theme.palette.textPrimary : theme.palette.textSecondary)

                    Spacer(minLength: SlateSpacing.xs)
                }
                .padding(.leading, SlateSpacing.md)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if hasProjects {
                Button(action: onToggle) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(theme.palette.textTertiary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 26, height: SlateLayout.rowHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(isExpanded ? "Collapse Projects" : "Expand Projects")
            } else {
                Spacer()
                    .frame(width: SlateSpacing.md)
            }
        }
        .frame(height: SlateLayout.rowHeight)
        .background(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .fill(backgroundColor)
        )
        .onHover { hovering in
            withAnimation(SlateMotion.hover) { isHovered = hovering }
        }
    }

    private var backgroundColor: Color {
        if isSelected { return theme.accentSoft }
        if isHovered { return theme.palette.hover }
        return .clear
    }
}

private struct ProjectSidebarRow: View {
    let project: Project
    let openTaskCount: Int
    let isSelected: Bool
    let onDropBefore: ((UUID) -> Void)?
    let action: () -> Void

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: SlateSpacing.md) {
                ProjectGlyph(
                    symbolName: project.iconName,
                    color: Color(hex: project.accentHex),
                    size: 17
                )

                Text(project.displayName)
                    .font(SlateFont.small)
                    .foregroundStyle(isSelected ? theme.palette.textPrimary : theme.palette.textSecondary)
                    .lineLimit(1)

                Spacer(minLength: 0)

                if openTaskCount > 0 {
                    Text("\(openTaskCount)")
                        .font(SlateFont.caption)
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? theme.accent : theme.palette.textDisabled)
                }
            }
            .padding(.leading, 28)
            .padding(.trailing, SlateSpacing.md)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                    .fill(backgroundColor)
            )
            .contentShape(RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(SlateMotion.hover) { isHovered = hovering }
        }
        .modifier(SidebarReorderModifier(
            id: project.id,
            label: "Move \(project.displayName)",
            onDropBefore: onDropBefore
        ))
        .contextMenu {
            Button("Open", action: action)
            Button("Edit Project") { navigation.presentEditProject(project) }
            Button("Archive Project") {
                workspace.setProjectArchived(project, archived: true)
            }
        }
        .help(project.displayName)
    }

    private var backgroundColor: Color {
        if isSelected { return theme.accentSoft }
        if isHovered { return theme.palette.hover }
        return .clear
    }
}

private struct SavedFilterSidebarRow: View {
    let filter: SavedFilter
    let isSelected: Bool
    let onDropBefore: ((UUID) -> Void)?
    let action: () -> Void

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation
    @State private var isHovered = false

    private var matchCount: Int {
        workspace.tasks(matching: filter).count
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: SlateSpacing.md) {
                Image(systemName: filter.iconName)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color(hex: filter.colorHex))
                    .frame(width: 16, height: 16)

                Text(filter.displayName)
                    .font(SlateFont.small)
                    .foregroundStyle(isSelected ? theme.palette.textPrimary : theme.palette.textSecondary)
                    .lineLimit(1)

                Spacer(minLength: 0)

                if matchCount > 0 {
                    Text("\(matchCount)")
                        .font(SlateFont.caption)
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? theme.accent : theme.palette.textDisabled)
                }
            }
            .padding(.leading, 28)
            .padding(.trailing, SlateSpacing.md)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                    .fill(backgroundColor)
            )
            .contentShape(RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(SlateMotion.hover) { isHovered = hovering }
        }
        .modifier(SidebarReorderModifier(
            id: filter.id,
            label: "Move \(filter.displayName)",
            onDropBefore: onDropBefore
        ))
        .contextMenu {
            Button("Open", action: action)
            Button("Edit Smart View") { navigation.presentEditSavedFilter(filter) }
            Divider()
            Button("Delete Smart View", role: .destructive) {
                if navigation.selection == .savedFilter(filter.id) {
                    navigation.select(.allTasks)
                }
                workspace.deleteSavedFilter(filter)
            }
        }
        .help(filter.summaryDescription)
    }

    private var backgroundColor: Color {
        if isSelected { return theme.accentSoft }
        if isHovered { return theme.palette.hover }
        return .clear
    }
}

/// Adds drag-to-reorder to a sidebar row without making the whole row a drop
/// target for arbitrary content. Only rows with an `onDropBefore` handler are
/// draggable, so static destinations keep their simple behaviour.
private struct SidebarReorderModifier: ViewModifier {
    let id: UUID
    let label: String
    let onDropBefore: ((UUID) -> Void)?

    @Environment(\.slateTheme) private var theme
    @State private var isTargeted = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if let onDropBefore {
            content
                .draggable(id.uuidString) {
                    Text(label)
                        .font(SlateFont.smallMedium)
                        .foregroundStyle(theme.palette.textPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: SlateRadius.sm)
                                .fill(theme.palette.raised)
                        )
                }
                .dropDestination(for: String.self) { items, _ in
                    guard let raw = items.first,
                          let draggedID = UUID(uuidString: raw),
                          draggedID != id else { return false }
                    onDropBefore(draggedID)
                    return true
                } isTargeted: { targeted in
                    withAnimation(SlateMotion.hover) { isTargeted = targeted }
                }
                .overlay(alignment: .top) {
                    if isTargeted {
                        Rectangle()
                            .fill(theme.accent)
                            .frame(height: 2)
                            .padding(.horizontal, 4)
                    }
                }
        } else {
            content
        }
    }
}
