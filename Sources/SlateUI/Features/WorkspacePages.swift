import AppKit
import SwiftUI
import SlateCore

struct WorkspacePage<Content: View, Trailing: View>: View {
    let title: String
    let subtitle: String?
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let content: Content

    @Environment(\.slateTheme) private var theme
    @Environment(NavigationModel.self) private var navigation

    init(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() },
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle()
                .fill(theme.palette.border)
                .frame(height: 1)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(theme.palette.background)
    }

    private var header: some View {
        HStack(spacing: SlateSpacing.lg) {
            if navigation.isSidebarCollapsed {
                SlateIconButton(
                    systemImage: "sidebar.left",
                    help: "Show Sidebar (⌘B)",
                    size: 28
                ) {
                    navigation.setSidebarCollapsed(false)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(SlateFont.pageTitle)
                    .foregroundStyle(theme.palette.textPrimary)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(SlateFont.small)
                        .foregroundStyle(theme.palette.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: SlateSpacing.lg)

            trailing
        }
        .padding(.horizontal, SlateLayout.pageHorizontal)
        .padding(.top, SlateLayout.pageTopInset)
        .padding(.bottom, 16)
        .background(WindowDragArea())
    }
}

// MARK: - Inbox View

struct InboxView: View {
    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation
    @State private var showCompleted = false

    private var openTasks: [TaskItem] {
        workspace.inboxTasks.filter { !$0.isCompleted }
    }

    private var completedTasks: [TaskItem] {
        workspace.inboxTasks.filter(\.isCompleted)
    }

    private var hasAnyInboxContent: Bool {
        !workspace.inboxTasks.isEmpty || !workspace.inboxNotes.isEmpty || !workspace.inboxAttachments.isEmpty
    }

    var body: some View {
        WorkspacePage(
            title: "Inbox",
            subtitle: "Capture tasks, notes and files",
            trailing: {
                HStack(spacing: SlateSpacing.sm) {
                    SlateButton("New Note", systemImage: "note.text.badge.plus", kind: .secondary, isSmall: true) {
                        if let note = workspace.createNote(title: "", bodyMarkdown: "", isInbox: true) {
                            navigation.openNote(note.id)
                        }
                    }
                    SlateButton("Attach File", systemImage: "paperclip", kind: .secondary, isSmall: true) {
                        pickAttachmentFile { url in
                            workspace.importAttachment(from: url, isInbox: true)
                        }
                    }
                }
            }
        ) {
            VStack(spacing: 0) {
                QuickAddTaskBar(
                    placeholder: "Add task to Inbox",
                    defaultIsInbox: true
                )
                .padding(.horizontal, SlateLayout.pageHorizontal)
                .padding(.top, SlateSpacing.xl)
                .padding(.bottom, SlateSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)

                if !hasAnyInboxContent {
                    EmptyStateView(
                        systemImage: "tray",
                        title: "Inbox is clear",
                        message: "Captured tasks, notes and files collect here.",
                        usesSlateGlyph: true
                    )
                } else {
                    ScrollView(.vertical) {
                        VStack(alignment: .leading, spacing: SlateSpacing.xxl) {
                            if !openTasks.isEmpty {
                                taskSection(title: "Tasks", tasks: openTasks)
                            }

                            if !workspace.inboxNotes.isEmpty {
                                inboxNotesSection
                            }

                            if !workspace.inboxAttachments.isEmpty {
                                inboxAttachmentsSection
                            }

                            if !completedTasks.isEmpty {
                                completedSection
                            }
                        }
                        .padding(.horizontal, SlateLayout.pageHorizontal)
                        .padding(.top, SlateSpacing.sm)
                        .padding(.bottom, SlateSpacing.xxxl)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollIndicators(.hidden)
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func taskSection(title: String, tasks: [TaskItem]) -> some View {
        VStack(alignment: .leading, spacing: SlateSpacing.sm) {
            sectionHeader(title, count: tasks.count)
            ForEach(tasks) { task in
                TaskRowView(task: task, showProjectBadge: true)
            }
        }
    }

    private var inboxNotesSection: some View {
        VStack(alignment: .leading, spacing: SlateSpacing.sm) {
            sectionHeader("Notes", count: workspace.inboxNotes.count)
            ForEach(workspace.inboxNotes) { note in
                HStack(spacing: SlateSpacing.md) {
                    Image(systemName: "note.text")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(note.displayTitle)
                            .font(SlateFont.bodyMedium)
                            .foregroundStyle(theme.palette.textPrimary)
                        if !note.excerpt.isEmpty {
                            Text(note.excerpt)
                                .font(SlateFont.caption)
                                .foregroundStyle(theme.palette.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    Menu("File to") {
                        Button("Unfiled Notes") {
                            workspace.moveNote(note, toFolder: nil, projectID: note.projectID, isInbox: false)
                        }
                        if !workspace.folders.isEmpty {
                            Divider()
                            ForEach(workspace.folders) { folder in
                                Button(folder.displayName) {
                                    workspace.moveNote(note, toFolder: folder.id, projectID: note.projectID, isInbox: false)
                                }
                            }
                        }
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
                .padding(.horizontal, SlateSpacing.lg)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: SlateRadius.md).fill(theme.palette.surface))
                .overlay(RoundedRectangle(cornerRadius: SlateRadius.md).strokeBorder(theme.palette.border, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: SlateRadius.md))
                .onTapGesture { navigation.openNote(note.id) }
            }
        }
    }

    private var inboxAttachmentsSection: some View {
        VStack(alignment: .leading, spacing: SlateSpacing.sm) {
            sectionHeader("Files", count: workspace.inboxAttachments.count)
            ForEach(workspace.inboxAttachments) { attachment in
                AttachmentRowView(attachment: attachment)
            }
        }
    }

    private var completedSection: some View {
        VStack(alignment: .leading, spacing: SlateSpacing.sm) {
            Button {
                withAnimation(SlateMotion.content) { showCompleted.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .rotationEffect(.degrees(showCompleted ? 90 : 0))
                    Text("Completed (\(completedTasks.count))")
                        .font(SlateFont.micro)
                }
                .foregroundStyle(theme.palette.textTertiary)
            }
            .buttonStyle(.plain)

            if showCompleted {
                ForEach(completedTasks) { task in
                    TaskRowView(task: task, showProjectBadge: true)
                }
            }
        }
    }

    private func sectionHeader(_ title: String, count: Int) -> some View {
        HStack(spacing: SlateSpacing.sm) {
            Text(title)
                .font(SlateFont.micro)
                .foregroundStyle(theme.palette.textTertiary)
            Text("\(count)")
                .font(SlateFont.caption)
                .monospacedDigit()
                .foregroundStyle(theme.palette.textDisabled)
        }
    }
}

// MARK: - Today View

struct TodayView: View {
    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @State private var showCompletedToday = false

    private var subtitle: String {
        let dateText = workspace.currentDate.formatted(
            .dateTime
                .weekday(.wide)
                .month(.wide)
                .day()
                .locale(Locale(identifier: "en_US"))
        )
        let dueCount = workspace.overdueTasks.count + workspace.dueTodayTasks.count
        let doneCount = workspace.completedTodayTasks.count
        if dueCount == 0 && doneCount == 0 {
            return dateText
        }
        return "\(dateText) · \(dueCount) due · \(doneCount) completed"
    }

    private var hasAnyTodayItems: Bool {
        !workspace.overdueTasks.isEmpty || !workspace.dueTodayTasks.isEmpty || !workspace.completedTodayTasks.isEmpty
    }

    var body: some View {
        WorkspacePage(
            title: "Today",
            subtitle: subtitle,
            trailing: {
                if !workspace.overdueTasks.isEmpty {
                    SlateButton("Reschedule Overdue", systemImage: "calendar.badge.clock", kind: .secondary, isSmall: true) {
                        withAnimation(SlateMotion.content) {
                            workspace.rescheduleOverdueTasksToToday()
                        }
                    }
                }
            }
        ) {
            VStack(spacing: 0) {
                QuickAddTaskBar(
                    placeholder: "Add a task for Today…",
                    defaultDueToday: true
                )
                .padding(.horizontal, SlateLayout.pageHorizontal)
                .padding(.top, SlateSpacing.xl)
                .padding(.bottom, SlateSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)

                if !hasAnyTodayItems {
                    EmptyStateView(
                        systemImage: "sun.max",
                        title: "Nothing due today",
                        message: "Tasks due today and anything overdue will appear here, so the day stays focused."
                    )
                } else {
                    ScrollView(.vertical) {
                        VStack(alignment: .leading, spacing: SlateSpacing.xxl) {
                            if !workspace.overdueTasks.isEmpty {
                                VStack(alignment: .leading, spacing: SlateSpacing.sm) {
                                    HStack {
                                        Text("Overdue")
                                            .font(SlateFont.micro)
                                            .foregroundStyle(theme.palette.danger)
                                        Text("\(workspace.overdueTasks.count)")
                                            .font(SlateFont.caption)
                                            .monospacedDigit()
                                            .foregroundStyle(theme.palette.danger.opacity(0.8))
                                    }
                                    ForEach(workspace.overdueTasks) { task in
                                        TaskRowView(task: task, showProjectBadge: true)
                                    }
                                }
                            }

                            if !workspace.dueTodayTasks.isEmpty {
                                VStack(alignment: .leading, spacing: SlateSpacing.sm) {
                                    HStack {
                                        Text("Due today")
                                            .font(SlateFont.micro)
                                            .foregroundStyle(theme.palette.textTertiary)
                                        Text("\(workspace.dueTodayTasks.count)")
                                            .font(SlateFont.caption)
                                            .monospacedDigit()
                                            .foregroundStyle(theme.palette.textDisabled)
                                    }
                                    ForEach(workspace.dueTodayTasks) { task in
                                        TaskRowView(task: task, showProjectBadge: true)
                                    }
                                }
                            }

                            if !workspace.completedTodayTasks.isEmpty {
                                VStack(alignment: .leading, spacing: SlateSpacing.sm) {
                                    Button {
                                        withAnimation(SlateMotion.content) { showCompletedToday.toggle() }
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "chevron.right")
                                                .font(.system(size: 12, weight: .semibold))
                                                .rotationEffect(.degrees(showCompletedToday ? 90 : 0))
                                            Text("Completed today (\(workspace.completedTodayTasks.count))")
                                                .font(SlateFont.micro)
                                        }
                                        .foregroundStyle(theme.palette.textTertiary)
                                    }
                                    .buttonStyle(.plain)

                                    if showCompletedToday {
                                        ForEach(workspace.completedTodayTasks) { task in
                                            TaskRowView(task: task, showProjectBadge: true)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, SlateLayout.pageHorizontal)
                        .padding(.top, SlateSpacing.sm)
                        .padding(.bottom, SlateSpacing.xxxl)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollIndicators(.hidden)
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

// MARK: - All Tasks View

struct AllTasksView: View {
    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace

    @State private var searchText: String = ""
    @State private var statusFilter: StatusFilter = .open
    @State private var priorityFilter: TaskPriority? = nil
    @State private var selectedTagID: UUID? = nil
    @State private var sortOrder: SortMode = .smart
    @State private var selection = TaskBulkSelection()
    @State private var viewMode: ViewMode = .list

    enum ViewMode: String, CaseIterable, Identifiable {
        case list = "List"
        case kanban = "Kanban"
        var id: String { rawValue }
    }

    enum StatusFilter: String, CaseIterable, Identifiable {
        case open = "Open"
        case inProgress = "In Progress"
        case done = "Completed"
        case all = "All"
        var id: String { rawValue }
    }

    enum SortMode: String, CaseIterable, Identifiable {
        case smart = "Priority & Due"
        case dueDate = "Due Date"
        case updated = "Recently Updated"
        case created = "Created"
        var id: String { rawValue }
    }

    private var filteredTasks: [TaskItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = workspace.tasks.filter { task in
            switch statusFilter {
            case .open: if task.isCompleted { return false }
            case .inProgress: if task.status != .inProgress { return false }
            case .done: if !task.isCompleted { return false }
            case .all: break
            }

            if let priorityFilter, task.priority != priorityFilter {
                return false
            }

            if let selectedTagID, !task.tagIDs.contains(selectedTagID) {
                return false
            }

            if !query.isEmpty {
                let titleMatch = task.title.localizedCaseInsensitiveContains(query)
                let detailsMatch = task.details.localizedCaseInsensitiveContains(query)
                if !titleMatch && !detailsMatch { return false }
            }

            return true
        }

        return base.sorted { lhs, rhs in
            switch sortOrder {
            case .smart:
                if lhs.isCompleted != rhs.isCompleted { return !lhs.isCompleted }
                if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
                return (lhs.dueAt ?? .distantFuture) < (rhs.dueAt ?? .distantFuture)
            case .dueDate:
                return (lhs.dueAt ?? .distantFuture) < (rhs.dueAt ?? .distantFuture)
            case .updated:
                return lhs.updatedAt > rhs.updatedAt
            case .created:
                return lhs.createdAt > rhs.createdAt
            }
        }
    }

    var body: some View {
        WorkspacePage(
            title: "All Tasks",
            subtitle: "\(workspace.counts.openTasks) open · \(workspace.tasks.count) total",
            trailing: {
                Picker("View", selection: $viewMode) {
                    ForEach(ViewMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 150)
                .onChange(of: viewMode) { _, newMode in
                    if newMode == .kanban {
                        statusFilter = .all
                    }
                }
            }
        ) {
            VStack(spacing: 0) {
                VStack(spacing: SlateSpacing.md) {
                    QuickAddTaskBar(placeholder: "Add a task…")

                    if !workspace.tasks.isEmpty {
                        HStack(spacing: SlateSpacing.md) {
                            SlateSearchField("Filter tasks…", text: $searchText, showsShortcut: false)
                                .frame(maxWidth: 260)

                            Picker("Status", selection: $statusFilter) {
                                ForEach(StatusFilter.allCases) { item in
                                    Text(item.rawValue).tag(item)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .frame(width: 260)

                            Menu {
                                Button("All Priorities") { priorityFilter = nil }
                                Divider()
                                ForEach(TaskPriority.allCases.reversed(), id: \.self) { p in
                                    Button(p.displayName) { priorityFilter = p }
                                }
                            } label: {
                                filterMenuLabel(
                                    icon: "flag",
                                    title: priorityFilter?.displayName ?? "Priority",
                                    active: priorityFilter != nil
                                )
                            }
                            .menuStyle(.borderlessButton)
                            .fixedSize()

                            if !workspace.tags.isEmpty {
                                Menu {
                                    Button("All Tags") { selectedTagID = nil }
                                    Divider()
                                    ForEach(workspace.tags) { tag in
                                        Button(tag.displayName) { selectedTagID = tag.id }
                                    }
                                } label: {
                                    let name = selectedTagID.flatMap { id in workspace.tags.first(where: { $0.id == id })?.displayName }
                                    filterMenuLabel(icon: "tag", title: name ?? "Tag", active: selectedTagID != nil)
                                }
                                .menuStyle(.borderlessButton)
                                .fixedSize()
                            }

                            Spacer()

                            Picker("Sort", selection: $sortOrder) {
                                ForEach(SortMode.allCases) { mode in
                                    Text(mode.rawValue).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(width: 140)
                        }
                    }
                }
                .padding(.horizontal, SlateLayout.pageHorizontal)
                .padding(.top, SlateSpacing.xl)
                .padding(.bottom, SlateSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)

                if workspace.tasks.isEmpty {
                    EmptyStateView(
                        systemImage: "checklist",
                        title: "No tasks yet",
                        message: "Tasks from every project, list and the Inbox will be collected here."
                    )
                } else if filteredTasks.isEmpty {
                    EmptyStateView(
                        systemImage: "line.3.horizontal.decrease.circle",
                        title: "No matching tasks",
                        message: "Try adjusting your search or filter criteria.",
                        actionTitle: "Reset Filters"
                    ) {
                        searchText = ""
                        statusFilter = .open
                        priorityFilter = nil
                        selectedTagID = nil
                    }
                } else if viewMode == .kanban {
                    KanbanBoardView(tasks: filteredTasks, onMove: moveTask)
                } else {
                    VStack(spacing: 0) {
                        BulkActionBar(selection: $selection, visibleTasks: filteredTasks)
                            .padding(.horizontal, SlateLayout.pageHorizontal)
                            .padding(.bottom, SlateSpacing.sm)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        ScrollView(.vertical) {
                            LazyVStack(spacing: SlateSpacing.sm) {
                                ForEach(filteredTasks) { task in
                                    TaskRowView(
                                        task: task,
                                        showProjectBadge: true,
                                        isBulkSelecting: selection.isActive,
                                        isBulkSelected: selection.ids.contains(task.id),
                                        onToggleBulkSelection: { selection.toggle(task.id) },
                                        onDropBefore: { draggedID in
                                            workspace.reorderTask(draggedID, before: task.id, in: filteredTasks)
                                        }
                                    )
                                }
                            }
                            .padding(.horizontal, SlateLayout.pageHorizontal)
                            .padding(.top, SlateSpacing.sm)
                            .padding(.bottom, SlateSpacing.xxxl)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .scrollIndicators(.hidden)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private func moveTask(_ taskID: UUID, to status: TaskStatus, before targetTaskID: UUID?) {
        guard let task = workspace.findTask(id: taskID) else { return }
        if task.status != status {
            workspace.setTaskStatus(task, status: status)
        }
        workspace.reorderTask(taskID, before: targetTaskID, in: tasks(for: status))
    }

    private func tasks(for status: TaskStatus) -> [TaskItem] {
        filteredTasks.filter { $0.status == status }
    }

    private func filterMenuLabel(icon: String, title: String, active: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 12))
            Text(title)
                .font(SlateFont.captionMedium)
        }
        .foregroundStyle(active ? theme.accent : theme.palette.textSecondary)
        .padding(.horizontal, 9)
        .frame(height: 28)
        .background(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .fill(active ? theme.accentSoft : theme.palette.raised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .strokeBorder(active ? theme.selectionBorder : theme.palette.border, lineWidth: 1)
        )
    }
}
