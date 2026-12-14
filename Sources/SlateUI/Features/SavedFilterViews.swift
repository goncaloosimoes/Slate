import SwiftUI
import SlateCore

// MARK: - Smart view page

struct SavedFilterView: View {
    let filterID: UUID

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation
    @State private var selection = TaskBulkSelection()
    @State private var showDeleteConfirm = false

    private var filter: SavedFilter? { workspace.savedFilter(id: filterID) }

    private var results: [TaskItem] {
        guard let filter else { return [] }
        return workspace.tasks(matching: filter)
    }

    var body: some View {
        WorkspacePage(
            title: filter?.displayName ?? "Smart View",
            subtitle: filter?.summaryDescription ?? "This smart view no longer exists.",
            trailing: {
                if let filter {
                    HStack(spacing: SlateSpacing.sm) {
                        SlateButton("Edit", systemImage: "slider.horizontal.3", kind: .secondary, isSmall: true) {
                            navigation.presentEditSavedFilter(filter)
                        }
                        Menu {
                            Button("Edit Smart View") { navigation.presentEditSavedFilter(filter) }
                            Divider()
                            Button("Delete Smart View", role: .destructive) {
                                showDeleteConfirm = true
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(theme.palette.textSecondary)
                                .frame(width: 28, height: 26)
                                .background(RoundedRectangle(cornerRadius: SlateRadius.sm).fill(theme.palette.raised))
                                .overlay(RoundedRectangle(cornerRadius: SlateRadius.sm).strokeBorder(theme.palette.border, lineWidth: 1))
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                }
            }
        ) {
            if let filter {
                VStack(spacing: 0) {
                    HStack(spacing: SlateSpacing.md) {
                        SlateSearchField("Filter these results…", text: searchBinding(for: filter))
                            .frame(maxWidth: 280)
                        Text("\(results.count) \(results.count == 1 ? "task" : "tasks")")
                            .font(SlateFont.caption)
                            .monospacedDigit()
                            .foregroundStyle(theme.palette.textTertiary)
                        Spacer()
                    }
                    .padding(.horizontal, SlateLayout.pageHorizontal)
                    .padding(.top, SlateSpacing.xl)
                    .padding(.bottom, SlateSpacing.md)

                    if results.isEmpty {
                        EmptyStateView(
                            systemImage: "line.3.horizontal.decrease.circle",
                            title: "Nothing matches this smart view",
                            message: "Tasks matching “\(filter.displayName)” will appear here. Adjust its filters or add a matching task.",
                            actionTitle: "Edit Smart View"
                        ) {
                            navigation.presentEditSavedFilter(filter)
                        }
                    } else {
                        VStack(spacing: 0) {
                            BulkActionBar(selection: $selection, visibleTasks: results)
                                .padding(.horizontal, SlateLayout.pageHorizontal)
                                .padding(.bottom, SlateSpacing.sm)

                            ScrollView(.vertical) {
                                LazyVStack(spacing: SlateSpacing.sm) {
                                    ForEach(results) { task in
                                        TaskRowView(
                                            task: task,
                                            showProjectBadge: true,
                                            isBulkSelecting: selection.isActive,
                                            isBulkSelected: selection.ids.contains(task.id),
                                            onToggleBulkSelection: { selection.toggle(task.id) }
                                        )
                                    }
                                }
                                .padding(.horizontal, SlateLayout.pageHorizontal)
                                .padding(.top, SlateSpacing.xs)
                                .padding(.bottom, SlateSpacing.xxxl)
                                .frame(maxWidth: 860, alignment: .leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .scrollIndicators(.hidden)
                        }
                    }
                }
            } else {
                EmptyStateView(
                    systemImage: "questionmark.folder",
                    title: "Smart view not found",
                    message: "It may have been deleted. Pick another view from the sidebar.",
                    actionTitle: "Go to All Tasks"
                ) {
                    navigation.select(.allTasks)
                }
            }
        }
        .confirmationDialog(
            "Delete “\(filter?.displayName ?? "smart view")”?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete Smart View", role: .destructive) {
                guard let filter else { return }
                navigation.select(.allTasks)
                workspace.deleteSavedFilter(filter)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The tasks themselves are not affected.")
        }
    }

    private func searchBinding(for filter: SavedFilter) -> Binding<String> {
        Binding(
            get: { workspace.savedFilter(id: filter.id)?.searchQuery ?? "" },
            set: { newValue in
                guard var updated = workspace.savedFilter(id: filter.id) else { return }
                updated.searchQuery = newValue
                workspace.updateSavedFilter(updated)
            }
        )
    }
}

// MARK: - Upcoming smart view

struct UpcomingView: View {
    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @State private var selection = TaskBulkSelection()

    private struct DayGroup: Identifiable {
        let day: Date
        let tasks: [TaskItem]
        var id: Date { day }
    }

    private var groups: [DayGroup] {
        let calendar = workspace.calendar
        var buckets: [Date: [TaskItem]] = [:]
        for task in workspace.upcomingTasks {
            let day = calendar.startOfDay(for: task.dueAt ?? workspace.currentDate)
            buckets[day, default: []].append(task)
        }
        return buckets
            .map { key, value in
                DayGroup(
                    day: key,
                    tasks: value.sorted { ($0.dueAt ?? Date.distantFuture) < ($1.dueAt ?? Date.distantFuture) }
                )
            }
            .sorted { $0.day < $1.day }
    }

    var body: some View {
        WorkspacePage(
            title: "Upcoming",
            subtitle: "Everything with a future due date, in chronological order."
        ) {
            if workspace.upcomingTasks.isEmpty {
                EmptyStateView(
                    systemImage: "calendar",
                    title: "Nothing scheduled ahead",
                    message: "Tasks with a future due date will collect here so you can see what is next."
                )
            } else {
                VStack(spacing: 0) {
                    BulkActionBar(selection: $selection, visibleTasks: workspace.upcomingTasks)
                        .padding(.horizontal, SlateLayout.pageHorizontal)
                        .padding(.top, SlateSpacing.xl)
                        .padding(.bottom, SlateSpacing.sm)

                    ScrollView(.vertical) {
                        LazyVStack(alignment: .leading, spacing: SlateSpacing.xl) {
                            ForEach(groups) { group in
                                VStack(alignment: .leading, spacing: SlateSpacing.sm) {
                                    Text(dayLabel(group.day))
                                        .font(SlateFont.micro)
                                        .tracking(0.7)
                                        .foregroundStyle(theme.palette.textTertiary)
                                    ForEach(group.tasks) { task in
                                        TaskRowView(
                                            task: task,
                                            showProjectBadge: true,
                                            isBulkSelecting: selection.isActive,
                                            isBulkSelected: selection.ids.contains(task.id),
                                            onToggleBulkSelection: { selection.toggle(task.id) }
                                        )
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, SlateLayout.pageHorizontal)
                        .padding(.top, SlateSpacing.xs)
                        .padding(.bottom, SlateSpacing.xxxl)
                        .frame(maxWidth: 860, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollIndicators(.hidden)
                }
            }
        }
    }

    private func dayLabel(_ date: Date) -> String {
        let label = date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().locale(Locale(identifier: "en_US")))
        if Calendar.current.isDateInToday(date) { return "TODAY" }
        if Calendar.current.isDateInTomorrow(date) { return "TOMORROW" }
        return label.uppercased()
    }
}

// MARK: - Saved filter editor

struct SavedFilterEditorSheet: View {
    let existingFilter: SavedFilter?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation

    @State private var name = ""
    @State private var iconName = "line.3.horizontal.decrease.circle"
    @State private var colorHex = "#8B8EFB"
    @State private var statusScope: FilterStatusScope = .open
    @State private var priority: TaskPriority? = nil
    @State private var tagID: UUID? = nil
    @State private var projectID: UUID? = nil
    @State private var dueScope: FilterDueScope = .any
    @State private var searchQuery = ""
    @FocusState private var isNameFocused: Bool

    private let icons = [
        "line.3.horizontal.decrease.circle", "flame", "bolt", "star",
        "clock", "calendar", "tag", "flag", "tray.full", "scope"
    ]
    private let colors = SlatePresetColors.projectHexes

    private var draftFilter: SavedFilter {
        SavedFilter(
            id: existingFilter?.id ?? UUID(),
            name: name,
            iconName: iconName,
            colorHex: colorHex,
            statusScope: statusScope,
            priority: priority,
            tagID: tagID,
            projectID: projectID,
            dueScope: dueScope,
            searchQuery: searchQuery,
            sortOrder: existingFilter?.sortOrder ?? 0,
            createdAt: existingFilter?.createdAt ?? .now,
            updatedAt: .now
        )
    }

    private var matchCount: Int {
        workspace.tasks(matching: draftFilter).count
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: SlateSpacing.md) {
                ProjectGlyph(symbolName: iconName, color: Color(hex: colorHex), size: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(existingFilter == nil ? "New Smart View" : "Edit Smart View")
                        .font(SlateFont.sectionTitle)
                        .foregroundStyle(theme.palette.textPrimary)
                    Text("A saved filter over tasks, projects, tags and dates.")
                        .font(SlateFont.caption)
                        .foregroundStyle(theme.palette.textTertiary)
                }
                Spacer()
                SlateIconButton(systemImage: "xmark", help: "Close", size: 24) {
                    dismiss()
                }
            }
            .padding(.horizontal, SlateSpacing.xl)
            .padding(.vertical, SlateSpacing.lg)

            Rectangle().fill(theme.palette.border).frame(height: 1)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: SlateSpacing.xl) {
                    field("Name") {
                        SlateTextInput("e.g. Urgent this week", text: $name)
                            .focused($isNameFocused)
                    }

                    HStack(alignment: .top, spacing: SlateSpacing.xl) {
                        field("Icon") {
                            LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 8), count: 5), spacing: 8) {
                                ForEach(icons, id: \.self) { icon in
                                    swatch(isSelected: iconName == icon) {
                                        Image(systemName: icon)
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(iconName == icon ? Color(hex: colorHex) : theme.palette.textSecondary)
                                    } action: {
                                        iconName = icon
                                    }
                                }
                            }
                        }

                        field("Color") {
                            LazyVGrid(columns: Array(repeating: GridItem(.fixed(22), spacing: 8), count: 6), spacing: 8) {
                                ForEach(colors, id: \.self) { hex in
                                    Button {
                                        colorHex = hex
                                    } label: {
                                        Circle()
                                            .fill(Color(hex: hex))
                                            .frame(width: 18, height: 18)
                                            .overlay(
                                                Circle()
                                                    .strokeBorder(theme.palette.textPrimary, lineWidth: colorHex == hex ? 2 : 0)
                                                    .padding(-3)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Accent \(hex)")
                                }
                            }
                        }
                    }

                    field("Status") {
                        Picker("Status", selection: $statusScope) {
                            ForEach(FilterStatusScope.allCases, id: \.self) { scope in
                                Text(scope.displayName).tag(scope)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                    }

                    field("Dates") {
                        Picker("Dates", selection: $dueScope) {
                            ForEach(FilterDueScope.allCases, id: \.self) { scope in
                                Text(scope.displayName).tag(scope)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(maxWidth: 220, alignment: .leading)
                    }

                    HStack(alignment: .top, spacing: SlateSpacing.lg) {
                        field("Priority") {
                            Picker("Priority", selection: $priority) {
                                Text("Any priority").tag(TaskPriority?.none)
                                ForEach(TaskPriority.allCases, id: \.self) { value in
                                    Text(value.displayName).tag(Optional(value))
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                        }

                        field("Tag") {
                            Picker("Tag", selection: $tagID) {
                                Text("Any tag").tag(UUID?.none)
                                ForEach(workspace.tags) { tag in
                                    Text(tag.displayName).tag(Optional(tag.id))
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                        }

                        field("Project") {
                            Picker("Project", selection: $projectID) {
                                Text("Any project").tag(UUID?.none)
                                ForEach(workspace.projects) { project in
                                    Text(project.displayName).tag(Optional(project.id))
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                        }
                    }

                    field("Text contains") {
                        SlateTextInput("Optional words to match", text: $searchQuery)
                    }

                    HStack(spacing: SlateSpacing.sm) {
                        Image(systemName: "sparkle.magnifyingglass")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.accent)
                        Text("\(matchCount) \(matchCount == 1 ? "task matches" : "tasks match") this smart view now.")
                            .font(SlateFont.caption)
                            .foregroundStyle(theme.palette.textSecondary)
                        Spacer()
                    }
                    .padding(SlateSpacing.md)
                    .background(
                        RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                            .fill(theme.accentSoft)
                    )
                }
                .padding(SlateSpacing.xl)
            }
            .scrollIndicators(.hidden)
            .frame(maxHeight: 480)

            Rectangle().fill(theme.palette.border).frame(height: 1)

            HStack {
                if existingFilter != nil {
                    SlateButton("Delete", systemImage: "trash", kind: .destructive, isSmall: true) {
                        guard let existingFilter else { return }
                        navigation.select(.allTasks)
                        workspace.deleteSavedFilter(existingFilter)
                        dismiss()
                    }
                }
                Spacer()
                SlateButton("Cancel", kind: .quiet, isSmall: true) {
                    dismiss()
                }
                SlateButton(existingFilter == nil ? "Create Smart View" : "Save Changes", kind: .primary, isSmall: true, action: save)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .keyboardShortcut(.return, modifiers: [.command])
            }
            .padding(.horizontal, SlateSpacing.xl)
            .padding(.vertical, SlateSpacing.lg)
        }
        .frame(width: 540)
        .background(theme.palette.background)
        .onAppear(perform: populate)
    }

    private func populate() {
        if let existingFilter {
            name = existingFilter.name
            iconName = existingFilter.iconName
            colorHex = existingFilter.colorHex
            statusScope = existingFilter.statusScope
            priority = existingFilter.priority
            tagID = existingFilter.tagID
            projectID = existingFilter.projectID
            dueScope = existingFilter.dueScope
            searchQuery = existingFilter.searchQuery
        }
        isNameFocused = true
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if var updated = existingFilter {
            updated.name = trimmed
            updated.iconName = iconName
            updated.colorHex = colorHex
            updated.statusScope = statusScope
            updated.priority = priority
            updated.tagID = tagID
            updated.projectID = projectID
            updated.dueScope = dueScope
            updated.searchQuery = searchQuery
            workspace.updateSavedFilter(updated)
            navigation.select(.savedFilter(updated.id))
        } else if let created = workspace.createSavedFilter(
            name: trimmed,
            iconName: iconName,
            colorHex: colorHex,
            statusScope: statusScope,
            priority: priority,
            tagID: tagID,
            projectID: projectID,
            dueScope: dueScope,
            searchQuery: searchQuery
        ) {
            navigation.select(.savedFilter(created.id))
        }
        dismiss()
    }

    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: SlateSpacing.sm) {
            Text(label)
                .font(SlateFont.smallMedium)
                .foregroundStyle(theme.palette.textSecondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func swatch<Content: View>(
        isSelected: Bool,
        @ViewBuilder content: () -> Content,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            content()
                .frame(width: 30, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                        .fill(isSelected ? Color(hex: colorHex).opacity(0.16) : theme.palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                        .strokeBorder(isSelected ? Color(hex: colorHex).opacity(0.65) : theme.palette.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}
