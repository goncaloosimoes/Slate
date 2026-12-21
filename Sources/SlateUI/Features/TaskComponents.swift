import AppKit
import SwiftUI
import SlateCore

enum TaskDateHelper {
    static func todayDue(from now: Date = .now, calendar: Calendar = .current) -> Date {
        calendar.date(bySettingHour: 18, minute: 0, second: 0, of: now) ?? now
    }

    static func tomorrowDue(from now: Date = .now, calendar: Calendar = .current) -> Date {
        let next = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        return calendar.date(bySettingHour: 18, minute: 0, second: 0, of: next) ?? next
    }

    static func nextWeekDue(from now: Date = .now, calendar: Calendar = .current) -> Date {
        let next = calendar.date(byAdding: .day, value: 7, to: now) ?? now
        return calendar.date(bySettingHour: 18, minute: 0, second: 0, of: next) ?? next
    }

    static func shortLabel(for date: Date, reference: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: reference) { return "Today" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: reference),
           calendar.isDate(date, inSameDayAs: tomorrow) {
            return "Tomorrow"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: reference),
           calendar.isDate(date, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        return date.formatted(.dateTime.month(.abbreviated).day().locale(Locale(identifier: "en_US")))
    }
}

enum SlatePresetColors {
    static let tagHexes: [String] = [
        "#8B8EFB", "#55B8EA", "#63CE92", "#E9B75D", "#F292A6", "#969CA7"
    ]

    static let projectHexes: [String] = [
        "#8B8EFB", "#55B8EA", "#63CE92", "#E9B75D", "#F292A6", "#65A9F3"
    ]

    static let projectIcons: [String] = [
        "square.stack.3d.up", "bolt", "book", "hammer",
        "sparkles", "leaf", "globe", "folder",
        "checklist", "star", "tray.full", "compass.drawing"
    ]
}

// MARK: - Quick Add Bar

struct QuickAddTaskBar: View {
    var placeholder: String = "Add a task…"
    var defaultIsInbox: Bool = false
    var defaultDueToday: Bool = false
    var defaultProjectID: UUID? = nil
    var defaultListID: UUID? = nil

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace

    @State private var title: String = ""
    @State private var priority: TaskPriority = .none
    @State private var scheduleToday: Bool = false
    @FocusState private var isFocused: Bool

    init(
        placeholder: String = "Add a task…",
        defaultIsInbox: Bool = false,
        defaultDueToday: Bool = false,
        defaultProjectID: UUID? = nil,
        defaultListID: UUID? = nil
    ) {
        self.placeholder = placeholder
        self.defaultIsInbox = defaultIsInbox
        self.defaultDueToday = defaultDueToday
        self.defaultProjectID = defaultProjectID
        self.defaultListID = defaultListID
        _scheduleToday = State(initialValue: defaultDueToday)
    }

    var body: some View {
        HStack(spacing: SlateSpacing.md) {
            Image(systemName: "plus")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isFocused ? theme.accent : theme.palette.textTertiary)

            TextField(placeholder, text: $title)
                .textFieldStyle(.plain)
                .font(SlateFont.body)
                .foregroundStyle(theme.palette.textPrimary)
                .focused($isFocused)
                .onSubmit(submit)
                .accessibilityIdentifier("quick-add-field")

            if !title.isEmpty || isFocused {
                HStack(spacing: SlateSpacing.xs) {
                    if !defaultDueToday {
                        Button {
                            scheduleToday.toggle()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "sun.max")
                                    .font(.system(size: 12, weight: .medium))
                                Text("Today")
                                    .font(SlateFont.captionMedium)
                            }
                            .foregroundStyle(scheduleToday ? theme.accent : theme.palette.textSecondary)
                            .padding(.horizontal, 7)
                            .frame(height: 22)
                            .background(
                                RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                                    .fill(scheduleToday ? theme.accentSoft : theme.palette.surface)
                            )
                        }
                        .buttonStyle(.plain)
                        .help("Schedule for Today")
                    }

                    Button {
                        cyclePriority()
                    } label: {
                        HStack(spacing: 4) {
                            PriorityIndicator(priority: priority)
                            if priority != .none {
                                Text(priority.displayName)
                                    .font(SlateFont.captionMedium)
                                    .foregroundStyle(theme.palette.textSecondary)
                            }
                        }
                        .padding(.horizontal, 7)
                        .frame(height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                                .fill(theme.palette.surface)
                        )
                    }
                    .buttonStyle(.plain)
                    .help("Cycle priority")

                    SlateButton("Add", kind: .primary, isSmall: true, action: submit)
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .padding(.horizontal, SlateSpacing.lg)
        .frame(height: 38)
        .background(
            RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous)
                .fill(theme.palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous)
                .strokeBorder(isFocused ? theme.accent.opacity(0.65) : theme.palette.border, lineWidth: 1)
        )
        .animation(SlateMotion.hover, value: isFocused)
    }

    private func cyclePriority() {
        switch priority {
        case .none: priority = .low
        case .low: priority = .medium
        case .medium: priority = .high
        case .high: priority = .none
        }
    }

    private func submit() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let dueAt: Date? = (defaultDueToday || scheduleToday)
            ? TaskDateHelper.todayDue(from: workspace.currentDate)
            : nil
        workspace.createTask(
            title: trimmed,
            priority: priority,
            dueAt: dueAt,
            isInbox: defaultIsInbox,
            projectID: defaultProjectID,
            listID: defaultListID
        )
        title = ""
        priority = .none
        scheduleToday = defaultDueToday
    }
}

// MARK: - Task Row

struct TaskRowView: View {
    let task: TaskItem
    var showProjectBadge: Bool = true
    var onDeleteRequest: ((TaskItem) -> Void)? = nil
    var isBulkSelecting: Bool = false
    var isBulkSelected: Bool = false
    var isDraggable: Bool = false
    var onToggleBulkSelection: (() -> Void)? = nil
    var onDropBefore: ((UUID) -> Void)? = nil

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation
    @State private var isHovered = false

    private var isSelected: Bool { navigation.selectedTaskID == task.id }
    private var isOverdue: Bool { task.isOverdue(on: workspace.currentDate) }
    private var project: Project? { task.projectID.flatMap { workspace.findProject(id: $0) } }
    private var taskTags: [Tag] { workspace.tags(for: task) }
    private var hasRecurrence: Bool { workspace.recurrences[task.id] != nil }
    private var hasReminder: Bool { workspace.reminders[task.id]?.isPending == true }
    private var attachmentCount: Int { workspace.attachments(forTask: task.id).count }

    var body: some View {
        HStack(alignment: .top, spacing: SlateSpacing.md) {
            if isBulkSelecting {
                Button {
                    onToggleBulkSelection?()
                } label: {
                    Image(systemName: isBulkSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(isBulkSelected ? theme.accent : theme.palette.textDisabled)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(isBulkSelected ? "Remove from selection" : "Add to selection")
                .accessibilityLabel(isBulkSelected ? "Deselect task" : "Select task")
                .padding(.top, 1)
            }

            Button {
                withAnimation(SlateMotion.selection) {
                    workspace.toggleTaskCompletion(task)
                }
            } label: {
                completionCircle
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(task.isCompleted ? "Mark incomplete" : "Complete task")
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: SlateSpacing.sm) {
                    Text(task.displayTitle)
                        .font(SlateFont.bodyMedium)
                        .foregroundStyle(task.isCompleted ? theme.palette.textTertiary : theme.palette.textPrimary)
                        .strikethrough(task.isCompleted, color: theme.palette.textTertiary)
                        .lineLimit(2)

                    if task.status == .inProgress {
                        Text("In Progress")
                            .font(SlateFont.micro)
                            .foregroundStyle(theme.palette.warning)
                            .padding(.horizontal, 6)
                            .frame(height: 16)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(theme.palette.warning.opacity(theme.isDark ? 0.14 : 0.12))
                            )
                    }

                    Spacer(minLength: 0)

                    if task.priority != .none {
                        PriorityIndicator(priority: task.priority)
                    }
                }

                if hasMetadataRow {
                    HStack(spacing: SlateSpacing.sm) {
                        if let dueAt = task.dueAt {
                            dueBadge(for: dueAt)
                        }

                        if !task.subtasks.isEmpty {
                            HStack(spacing: 3) {
                                Image(systemName: "checklist")
                                    .font(.system(size: 12))
                                Text("\(task.completedSubtaskCount)/\(task.subtasks.count)")
                                    .font(SlateFont.caption)
                                    .monospacedDigit()
                            }
                            .foregroundStyle(
                                task.completedSubtaskCount == task.subtasks.count
                                    ? theme.palette.success
                                    : theme.palette.textTertiary
                            )
                        }

                        if hasRecurrence {
                            Image(systemName: "repeat")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(theme.palette.textTertiary)
                        }

                        if hasReminder {
                            Image(systemName: "bell")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(theme.accent)
                        }

                        if attachmentCount > 0 {
                            HStack(spacing: 2) {
                                Image(systemName: "paperclip")
                                    .font(.system(size: 12))
                                Text("\(attachmentCount)")
                                    .font(SlateFont.caption)
                                    .monospacedDigit()
                            }
                            .foregroundStyle(theme.palette.textTertiary)
                        }

                        if showProjectBadge, let project {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(Color(hex: project.accentHex))
                                    .frame(width: 6, height: 6)
                                Text(project.displayName)
                                    .font(SlateFont.caption)
                                    .foregroundStyle(theme.palette.textSecondary)
                                    .lineLimit(1)
                            }
                        }

                        ForEach(taskTags.prefix(3)) { tag in
                            TagChip(name: tag.displayName, color: Color(hex: tag.colorHex))
                        }

                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .padding(.horizontal, SlateSpacing.lg)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous)
                .fill(backgroundColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous)
                .strokeBorder(
                    isBulkSelected ? theme.selectionBorder : (isSelected ? theme.selectionBorder : theme.palette.border),
                    lineWidth: isBulkSelected ? 1.5 : 1
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous))
        .onTapGesture {
            if isBulkSelecting {
                onToggleBulkSelection?()
            } else {
                navigation.openTask(task.id)
            }
        }
        .modifier(TaskDragModifier(
            taskID: task.id,
            onDropBefore: onDropBefore,
            isDraggable: isDraggable,
            theme: theme
        ))
        .onHover { hovering in
            withAnimation(SlateMotion.hover) { isHovered = hovering }
        }
        .contextMenu {
            contextMenuItems
        }
        .accessibilityIdentifier("task-row.\(task.id.uuidString)")
        .accessibilityLabel("\(task.displayTitle). \(task.isCompleted ? "Completed" : "Open").")
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var hasMetadataRow: Bool {
        task.dueAt != nil
            || !task.subtasks.isEmpty
            || hasRecurrence
            || hasReminder
            || attachmentCount > 0
            || (showProjectBadge && project != nil)
            || !taskTags.isEmpty
    }

    private var completionCircle: some View {
        ZStack {
            Circle()
                .strokeBorder(circleColor, lineWidth: 1.5)
                .frame(width: 15, height: 15)

            if task.isCompleted {
                Circle()
                    .fill(theme.palette.success)
                    .frame(width: 15, height: 15)
                Image(systemName: "checkmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(theme.isDark ? theme.palette.background : .white)
            } else if task.status == .inProgress {
                Circle()
                    .fill(theme.palette.warning)
                    .frame(width: 7, height: 7)
            }
        }
    }

    private var circleColor: Color {
        if task.isCompleted { return theme.palette.success }
        if task.status == .inProgress { return theme.palette.warning }
        switch task.priority {
        case .high: return theme.palette.danger
        case .medium: return theme.palette.warning
        case .low: return theme.palette.info
        case .none: return isHovered ? theme.accent : theme.palette.textDisabled
        }
    }

    private func dueBadge(for date: Date) -> some View {
        let isToday = Calendar.current.isDate(date, inSameDayAs: workspace.currentDate)
        let color: Color = if task.isCompleted {
            theme.palette.textTertiary
        } else if isOverdue {
            theme.palette.danger
        } else if isToday {
            theme.accent
        } else {
            theme.palette.textSecondary
        }

        return HStack(spacing: 3) {
            Image(systemName: isOverdue ? "exclamationmark.circle" : "calendar")
                .font(.system(size: 12))
            Text(TaskDateHelper.shortLabel(for: date, reference: workspace.currentDate))
                .font(SlateFont.captionMedium)
        }
        .foregroundStyle(color)
    }

    private var backgroundColor: Color {
        if isBulkSelected { return theme.accentSoft.opacity(0.7) }
        if isSelected { return theme.accentSoft }
        if isHovered { return theme.palette.raised }
        return theme.palette.surface
    }

    @ViewBuilder
    private var contextMenuItems: some View {
        Button(task.isCompleted ? "Reopen Task" : "Complete Task") {
            workspace.toggleTaskCompletion(task)
        }

        Menu("Status") {
            ForEach(TaskStatus.allCases, id: \.self) { status in
                Button(status.displayName) {
                    workspace.setTaskStatus(task, status: status)
                }
            }
        }

        Menu("Priority") {
            ForEach(TaskPriority.allCases, id: \.self) { priority in
                Button(priority.displayName) {
                    var updated = task
                    updated.priority = priority
                    workspace.updateTask(updated)
                }
            }
        }

        Menu("Due Date") {
            Button("Today") {
                var updated = task
                updated.dueAt = TaskDateHelper.todayDue(from: workspace.currentDate)
                workspace.updateTask(updated)
            }
            Button("Tomorrow") {
                var updated = task
                updated.dueAt = TaskDateHelper.tomorrowDue(from: workspace.currentDate)
                workspace.updateTask(updated)
            }
            Button("Next Week") {
                var updated = task
                updated.dueAt = TaskDateHelper.nextWeekDue(from: workspace.currentDate)
                workspace.updateTask(updated)
            }
            Divider()
            Button("Clear Due Date") {
                var updated = task
                updated.dueAt = nil
                workspace.updateTask(updated)
            }
        }

        Menu("Move to") {
            Button("Inbox") {
                workspace.moveTask(task, toProject: nil, listID: nil, isInbox: true)
            }
            if !workspace.projects.isEmpty {
                Divider()
                ForEach(workspace.projects) { proj in
                    Button(proj.displayName) {
                        workspace.moveTask(task, toProject: proj.id, listID: nil, isInbox: false)
                    }
                }
            }
        }

        Divider()

        Button("Delete", role: .destructive) {
            deleteSelf()
        }
    }

    private func deleteSelf() {
        if navigation.selectedTaskID == task.id {
            navigation.closeTaskInspector()
        }
        if let onDeleteRequest {
            onDeleteRequest(task)
        } else {
            workspace.deleteTask(task)
        }
    }
}

// MARK: - Task Inspector Panel

struct TaskInspectorView: View {
    let taskID: UUID

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation
    @AppStorage(PreferenceKeys.confirmDeletions) private var confirmDeletions: Bool = true

    @State private var titleDraft: String = ""
    @State private var detailsDraft: String = ""
    @State private var newSubtaskTitle: String = ""
    @State private var newTagName: String = ""
    @State private var newTagColorHex: String = SlatePresetColors.tagHexes[0]
    @State private var showTagCreator = false
    @State private var showDeleteConfirm = false
    @State private var showDueCalendarPopover = false
    @State private var dueDateDraft: Date = .now
    @State private var reminderDateDraft: Date = .now.addingTimeInterval(3600)
    @State private var autosaveTask: Task<Void, Never>?
    @State private var isSyncingDrafts = false
    @FocusState private var isTitleFocused: Bool

    private var task: TaskItem? { workspace.findTask(id: taskID) }

    var body: some View {
        Group {
            if let task {
                inspectorContent(task)
            } else {
                VStack {
                    Spacer()
                    Text("Task no longer exists")
                        .font(SlateFont.small)
                        .foregroundStyle(theme.palette.textTertiary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(theme.palette.sidebar)
        .onAppear { syncDrafts() }
        .onDisappear { flushPendingSave(for: taskID) }
        .onChange(of: taskID) { oldID, _ in
            flushPendingSave(for: oldID)
            syncDrafts()
        }
    }

    private func syncDrafts() {
        autosaveTask?.cancel()
        autosaveTask = nil
        guard let task else { return }
        isSyncingDrafts = true
        titleDraft = task.title
        detailsDraft = task.details
        dueDateDraft = task.dueAt ?? TaskDateHelper.todayDue(from: workspace.currentDate)
        reminderDateDraft = workspace.reminders[task.id]?.remindAt ?? workspace.currentDate.addingTimeInterval(3600)
        newSubtaskTitle = ""
        showTagCreator = false
        isSyncingDrafts = false
    }

    private func scheduleAutosave(for id: UUID) {
        guard !isSyncingDrafts else { return }
        autosaveTask?.cancel()
        autosaveTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            commitTitleAndDetails(forID: id)
        }
    }

    private func flushPendingSave(for id: UUID) {
        autosaveTask?.cancel()
        autosaveTask = nil
        commitTitleAndDetails(forID: id)
    }

    @ViewBuilder
    private func inspectorContent(_ task: TaskItem) -> some View {
        VStack(spacing: 0) {
            inspectorHeader(task)
            Rectangle().fill(theme.palette.border).frame(height: 1)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: SlateSpacing.xl) {
                    titleAndDetailsSection(task)
                    propertiesSection(task)
                    subtasksSection(task)
                    tagsSection(task)
                    linksAndAttachmentsSection(task)
                }
                .padding(SlateSpacing.xl)
            }
            .scrollIndicators(.hidden)

            Rectangle().fill(theme.palette.border).frame(height: 1)
            inspectorFooter(task)
        }
        .confirmationDialog(
            "Delete \"\(task.displayTitle)\"?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete Task", role: .destructive) {
                autosaveTask?.cancel()
                autosaveTask = nil
                navigation.closeTaskInspector()
                workspace.deleteTask(task)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can undo this immediately with ⌘Z.")
        }
    }

    private func inspectorHeader(_ task: TaskItem) -> some View {
        HStack(spacing: SlateSpacing.md) {
            Button {
                workspace.toggleTaskCompletion(task)
            } label: {
                HStack(spacing: 6) {
                    StatusIndicator(status: task.status, showsLabel: false)
                    Text(task.isCompleted ? "Completed" : "Mark Complete")
                        .font(SlateFont.smallMedium)
                        .foregroundStyle(task.isCompleted ? theme.palette.success : theme.palette.textPrimary)
                }
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(
                    RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                        .fill(task.isCompleted ? theme.palette.success.opacity(0.14) : theme.palette.raised)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                        .strokeBorder(theme.palette.border, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)

            Spacer()

            SlateIconButton(systemImage: "xmark", help: "Close Inspector", size: 24) {
                flushPendingSave(for: task.id)
                navigation.closeTaskInspector()
            }
        }
        .padding(.horizontal, SlateSpacing.xl)
        .padding(.top, 20)
        .padding(.bottom, 12)
        .background(WindowDragArea())
    }

    private func titleAndDetailsSection(_ task: TaskItem) -> some View {
        VStack(alignment: .leading, spacing: SlateSpacing.md) {
            TextField("Task title", text: $titleDraft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(theme.palette.textPrimary)
                .focused($isTitleFocused)
                .onAppear {
                    guard navigation.taskTitleSelectionID == task.id else { return }
                    isTitleFocused = true
                    DispatchQueue.main.async {
                        if let text = NSApp.keyWindow?.firstResponder as? NSText {
                            text.selectAll(nil)
                        }
                        navigation.clearTaskTitleSelection()
                    }
                }
                .onSubmit { flushPendingSave(for: task.id) }
                .onChange(of: titleDraft) { _, _ in
                    scheduleAutosave(for: task.id)
                }

            ZStack(alignment: .topLeading) {
                if detailsDraft.isEmpty {
                    Text("Add notes, links, or context…")
                        .font(SlateFont.small)
                        .foregroundStyle(theme.palette.textDisabled)
                        .padding(.top, 7)
                        .padding(.leading, 8)
                }
                TextEditor(text: $detailsDraft)
                    .font(SlateFont.small)
                    .foregroundStyle(theme.palette.textPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(4)
                    .frame(minHeight: 72, maxHeight: 140)
                    .onChange(of: detailsDraft) { _, _ in
                        scheduleAutosave(for: task.id)
                    }
            }
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                    .fill(theme.palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                    .strokeBorder(theme.palette.border, lineWidth: 1)
            )
        }
    }

    private func propertiesSection(_ task: TaskItem) -> some View {
        SlateCard(padding: SlateSpacing.lg) {
            VStack(spacing: SlateSpacing.md) {
                // Status
                inspectorRow(label: "Status") {
                    Picker("Status", selection: Binding(
                        get: { task.status },
                        set: { workspace.setTaskStatus(task, status: $0) }
                    )) {
                        ForEach(TaskStatus.allCases, id: \.self) { status in
                            Text(status.displayName).tag(status)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }

                Divider().overlay(theme.palette.border)

                // Priority
                inspectorRow(label: "Priority") {
                    Picker("Priority", selection: Binding(
                        get: { task.priority },
                        set: {
                            var updated = task
                            updated.priority = $0
                            workspace.updateTask(updated)
                        }
                    )) {
                        ForEach(TaskPriority.allCases, id: \.self) { priority in
                            Text(priority.displayName).tag(priority)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }

                Divider().overlay(theme.palette.border)

                // Location: Inbox or Project
                inspectorRow(label: "Project") {
                    Picker("Project", selection: Binding(
                        get: { task.projectID },
                        set: { newProjectID in
                            workspace.moveTask(
                                task,
                                toProject: newProjectID,
                                listID: nil,
                                isInbox: newProjectID == nil ? task.isInbox : false
                            )
                        }
                    )) {
                        Text(task.isInbox ? "Inbox" : "No Project").tag(UUID?.none)
                        ForEach(workspace.projects) { project in
                            Text(project.displayName).tag(Optional(project.id))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }

                if let projectID = task.projectID {
                    let projectLists = workspace.lists(inProject: projectID)
                    if !projectLists.isEmpty {
                        Divider().overlay(theme.palette.border)
                        inspectorRow(label: "List") {
                            Picker("List", selection: Binding(
                                get: { task.listID },
                                set: { newListID in
                                    workspace.moveTask(task, toProject: projectID, listID: newListID, isInbox: false)
                                }
                            )) {
                                Text("General").tag(UUID?.none)
                                ForEach(projectLists) { list in
                                    Text(list.displayName).tag(Optional(list.id))
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                        }
                    }
                } else {
                    Divider().overlay(theme.palette.border)
                    inspectorRow(label: "Inbox") {
                        Toggle("", isOn: Binding(
                            get: { task.isInbox },
                            set: { workspace.moveTask(task, toProject: nil, listID: nil, isInbox: $0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    }
                }

                Divider().overlay(theme.palette.border)

                // Due Date
                VStack(alignment: .leading, spacing: SlateSpacing.sm) {
                    HStack {
                        Text("Due")
                            .font(SlateFont.small)
                            .foregroundStyle(theme.palette.textSecondary)
                        Spacer()
                        if task.dueAt != nil {
                            Button("Clear") {
                                var updated = task
                                updated.dueAt = nil
                                workspace.updateTask(updated)
                            }
                            .buttonStyle(.plain)
                            .font(SlateFont.caption)
                            .foregroundStyle(theme.palette.textTertiary)
                        }
                    }

                    HStack(spacing: SlateSpacing.xs) {
                        quickDateChip("Today", target: TaskDateHelper.todayDue(from: workspace.currentDate), task: task)
                        quickDateChip("Tomorrow", target: TaskDateHelper.tomorrowDue(from: workspace.currentDate), task: task)
                        quickDateChip("Next Week", target: TaskDateHelper.nextWeekDue(from: workspace.currentDate), task: task)

                        Button {
                            showDueCalendarPopover.toggle()
                        } label: {
                            Image(systemName: "calendar")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(task.dueAt != nil ? theme.accent : theme.palette.textSecondary)
                                .frame(width: 24, height: 22)
                                .background(
                                    RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                                        .fill(task.dueAt != nil ? theme.accentSoft : theme.palette.raised)
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Pick date from calendar")
                        .popover(isPresented: $showDueCalendarPopover, arrowEdge: .leading) {
                            TaskDueCalendarPopover(
                                selectedDate: Binding(
                                    get: { task.dueAt },
                                    set: { newDate in
                                        var updated = task
                                        updated.dueAt = newDate
                                        if let newDate { dueDateDraft = newDate }
                                        workspace.updateTask(updated)
                                    }
                                ),
                                referenceDate: workspace.currentDate
                            )
                        }
                    }

                    if task.dueAt != nil {
                        DatePicker(
                            "Due Date",
                            selection: Binding(
                                get: { task.dueAt ?? dueDateDraft },
                                set: { newDate in
                                    dueDateDraft = newDate
                                    var updated = task
                                    updated.dueAt = newDate
                                    workspace.updateTask(updated)
                                }
                            ),
                            displayedComponents: [.date, .hourAndMinute]
                        )
                        .labelsHidden()
                        .controlSize(.small)
                    }
                }

                Divider().overlay(theme.palette.border)

                // Recurrence
                RecurrenceEditorView(task: task)

                Divider().overlay(theme.palette.border)

                // Reminder
                VStack(alignment: .leading, spacing: SlateSpacing.sm) {
                    inspectorRow(label: "Reminder") {
                        Toggle("", isOn: Binding(
                            get: { workspace.reminders[task.id] != nil },
                            set: { enabled in
                                if enabled {
                                    let defaultTime = task.dueAt ?? workspace.currentDate.addingTimeInterval(3600)
                                    reminderDateDraft = defaultTime
                                    workspace.setReminder(for: task.id, remindAt: defaultTime)
                                } else {
                                    workspace.setReminder(for: task.id, remindAt: nil)
                                }
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    }

                    if let reminder = workspace.reminders[task.id] {
                        DatePicker(
                            "Remind At",
                            selection: Binding(
                                get: { reminder.remindAt },
                                set: { newDate in
                                    reminderDateDraft = newDate
                                    workspace.setReminder(for: task.id, remindAt: newDate)
                                }
                            ),
                            displayedComponents: [.date, .hourAndMinute]
                        )
                        .labelsHidden()
                        .controlSize(.small)

                        if reminder.remindAt > workspace.currentDate {
                            Text("Reminder set for \(reminder.remindAt.formatted(.relative(presentation: .named))).")
                                .font(SlateFont.caption)
                                .foregroundStyle(theme.palette.textTertiary)
                        } else {
                            Text("This reminder is in the past and will be reported as missed.")
                                .font(SlateFont.caption)
                                .foregroundStyle(theme.palette.warning)
                        }

                        ReminderPermissionNotice()
                    }
                }
            }
        }
    }

    private func inspectorRow<Control: View>(label: String, @ViewBuilder control: () -> Control) -> some View {
        HStack {
            Text(label)
                .font(SlateFont.small)
                .foregroundStyle(theme.palette.textSecondary)
            Spacer()
            control()
        }
    }

    private func quickDateChip(_ label: String, target: Date, task: TaskItem) -> some View {
        let isMatch = task.dueAt.map { Calendar.current.isDate($0, inSameDayAs: target) } ?? false
        return Button {
            var updated = task
            updated.dueAt = target
            dueDateDraft = target
            workspace.updateTask(updated)
        } label: {
            Text(label)
                .font(SlateFont.captionMedium)
                .foregroundStyle(isMatch ? theme.accent : theme.palette.textSecondary)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(
                    RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                        .fill(isMatch ? theme.accentSoft : theme.palette.raised)
                )
        }
        .buttonStyle(.plain)
    }

    private func subtasksSection(_ task: TaskItem) -> some View {
        VStack(alignment: .leading, spacing: SlateSpacing.sm) {
            HStack {
                Text("Subtasks")
                    .font(SlateFont.micro)
                    .foregroundStyle(theme.palette.textTertiary)
                Spacer()
                if !task.subtasks.isEmpty {
                    Text("\(task.completedSubtaskCount)/\(task.subtasks.count)")
                        .font(SlateFont.caption)
                        .monospacedDigit()
                        .foregroundStyle(theme.palette.textTertiary)
                }
            }

            VStack(spacing: 4) {
                ForEach(task.subtasks) { subtask in
                    HStack(spacing: SlateSpacing.sm) {
                        Button {
                            workspace.toggleSubtask(taskID: task.id, subtaskID: subtask.id)
                        } label: {
                            Image(systemName: subtask.isDone ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 12))
                                .foregroundStyle(subtask.isDone ? theme.palette.success : theme.palette.textDisabled)
                        }
                        .buttonStyle(.plain)

                        Text(subtask.displayTitle)
                            .font(SlateFont.small)
                            .foregroundStyle(subtask.isDone ? theme.palette.textTertiary : theme.palette.textPrimary)
                            .strikethrough(subtask.isDone)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Button {
                            workspace.deleteSubtask(taskID: task.id, subtaskID: subtask.id)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(theme.palette.textDisabled)
                        }
                        .buttonStyle(.plain)
                        .help("Remove subtask")
                    }
                    .padding(.horizontal, SlateSpacing.md)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                            .fill(theme.palette.surface)
                    )
                }

                HStack(spacing: SlateSpacing.sm) {
                    Image(systemName: "plus")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.palette.textTertiary)
                    TextField("Add subtask…", text: $newSubtaskTitle)
                        .textFieldStyle(.plain)
                        .font(SlateFont.small)
                        .foregroundStyle(theme.palette.textPrimary)
                        .onSubmit {
                            let trimmed = newSubtaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            workspace.addSubtask(to: task.id, title: trimmed)
                            newSubtaskTitle = ""
                        }
                }
                .padding(.horizontal, SlateSpacing.md)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                        .fill(theme.palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                        .strokeBorder(theme.palette.border, lineWidth: 1)
                )
            }
        }
    }

    private func tagsSection(_ task: TaskItem) -> some View {
        VStack(alignment: .leading, spacing: SlateSpacing.sm) {
            HStack {
                Text("Tags")
                    .font(SlateFont.micro)
                    .foregroundStyle(theme.palette.textTertiary)
                Spacer()
                Button {
                    withAnimation(SlateMotion.content) { showTagCreator.toggle() }
                } label: {
                    Text(showTagCreator ? "Done" : "+ New Tag")
                        .font(SlateFont.captionMedium)
                        .foregroundStyle(theme.accent)
                }
                .buttonStyle(.plain)
            }

            if !workspace.tags.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(workspace.tags) { tag in
                        let assigned = task.tagIDs.contains(tag.id)
                        Button {
                            workspace.toggleTag(tag, onTask: task.id)
                        } label: {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(Color(hex: tag.colorHex))
                                    .frame(width: 6, height: 6)
                                Text(tag.displayName)
                                    .font(SlateFont.captionMedium)
                            }
                            .foregroundStyle(assigned ? theme.palette.textPrimary : theme.palette.textSecondary)
                            .padding(.horizontal, 8)
                            .frame(height: 22)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(assigned ? Color(hex: tag.colorHex).opacity(0.22) : theme.palette.surface)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(assigned ? Color(hex: tag.colorHex).opacity(0.6) : theme.palette.border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else if !showTagCreator {
                Text("No tags yet.")
                    .font(SlateFont.caption)
                    .foregroundStyle(theme.palette.textDisabled)
            }

            if showTagCreator {
                VStack(alignment: .leading, spacing: SlateSpacing.sm) {
                    HStack(spacing: SlateSpacing.sm) {
                        TextField("Tag name", text: $newTagName)
                            .textFieldStyle(.plain)
                            .font(SlateFont.small)
                            .padding(.horizontal, 8)
                            .frame(height: 26)
                            .background(RoundedRectangle(cornerRadius: SlateRadius.xs).fill(theme.palette.surface))
                            .overlay(RoundedRectangle(cornerRadius: SlateRadius.xs).strokeBorder(theme.palette.border, lineWidth: 1))
                            .onSubmit { addTag(to: task) }

                        SlateButton("Add", kind: .secondary, isSmall: true) {
                            addTag(to: task)
                        }
                    }

                    HStack(spacing: 6) {
                        ForEach(SlatePresetColors.tagHexes, id: \.self) { hex in
                            Button {
                                newTagColorHex = hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 14, height: 14)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(theme.palette.textPrimary, lineWidth: newTagColorHex == hex ? 1.5 : 0)
                                            .padding(-2)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(SlateSpacing.md)
                .background(RoundedRectangle(cornerRadius: SlateRadius.sm).fill(theme.palette.raised))
            }
        }
    }

    private func addTag(to task: TaskItem) {
        let trimmed = newTagName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let tag = workspace.createTag(name: trimmed, colorHex: newTagColorHex) {
            if !task.tagIDs.contains(tag.id) {
                workspace.toggleTag(tag, onTask: task.id)
            }
        }
        newTagName = ""
    }

    private func linksAndAttachmentsSection(_ task: TaskItem) -> some View {
        VStack(alignment: .leading, spacing: SlateSpacing.lg) {
            // Linked Notes
            VStack(alignment: .leading, spacing: SlateSpacing.sm) {
                HStack {
                    Text("Linked notes")
                        .font(SlateFont.micro)
                        .foregroundStyle(theme.palette.textTertiary)
                    Spacer()
                    Menu {
                        Button("New Linked Note") {
                            if let note = workspace.createNote(
                                title: task.displayTitle,
                                bodyMarkdown: task.displayTitle,
                                projectID: task.projectID
                            ) {
                                workspace.linkNote(note.id, toTask: task.id)
                                navigation.openNote(note.id)
                            }
                        }
                        if !workspace.notes.isEmpty {
                            Divider()
                            ForEach(workspace.notes) { note in
                                let linked = note.taskIDs.contains(task.id)
                                Button(linked ? "✓ \(note.displayTitle)" : note.displayTitle) {
                                    if linked {
                                        workspace.unlinkNote(note.id, fromTask: task.id)
                                    } else {
                                        workspace.linkNote(note.id, toTask: task.id)
                                    }
                                }
                            }
                        }
                    } label: {
                        Text("+ Link Note")
                            .font(SlateFont.captionMedium)
                            .foregroundStyle(theme.accent)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }

                let linkedNotes = workspace.linkedNotes(for: task)
                if !linkedNotes.isEmpty {
                    ForEach(linkedNotes) { note in
                        HStack(spacing: SlateSpacing.sm) {
                            Image(systemName: "note.text")
                                .font(.system(size: 12))
                                .foregroundStyle(theme.accent)
                            Text(note.displayTitle)
                                .font(SlateFont.small)
                                .foregroundStyle(theme.palette.textPrimary)
                                .lineLimit(1)
                            Spacer()
                            Button {
                                workspace.unlinkNote(note.id, fromTask: task.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(theme.palette.textDisabled)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, SlateSpacing.md)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: SlateRadius.sm).fill(theme.palette.surface))
                        .onTapGesture { navigation.openNote(note.id) }
                    }
                }
            }

            // Attachments
            VStack(alignment: .leading, spacing: SlateSpacing.sm) {
                HStack {
                    Text("Attachments")
                        .font(SlateFont.micro)
                        .foregroundStyle(theme.palette.textTertiary)
                    Spacer()
                    Button {
                        pickAttachmentFile { url in
                            workspace.importAttachment(from: url, taskID: task.id)
                        }
                    } label: {
                        Text("+ Attach File")
                            .font(SlateFont.captionMedium)
                            .foregroundStyle(theme.accent)
                    }
                    .buttonStyle(.plain)
                }

                let taskAttachments = workspace.attachments(forTask: task.id)
                ForEach(taskAttachments) { attachment in
                    AttachmentRowView(attachment: attachment)
                }
            }
        }
    }

    private func inspectorFooter(_ task: TaskItem) -> some View {
        HStack {
            Text("Updated \(task.updatedAt.formatted(.relative(presentation: .named)))")
                .font(SlateFont.caption)
                .foregroundStyle(theme.palette.textDisabled)

            Spacer()

            SlateButton("Delete", systemImage: "trash", kind: .destructive, isSmall: true) {
                if confirmDeletions {
                    showDeleteConfirm = true
                } else {
                    autosaveTask?.cancel()
                    autosaveTask = nil
                    navigation.closeTaskInspector()
                    workspace.deleteTask(task)
                }
            }
        }
        .padding(.horizontal, SlateSpacing.xl)
        .padding(.vertical, SlateSpacing.md)
    }

    private func commitTitleAndDetails(forID id: UUID) {
        guard var current = workspace.findTask(id: id) else { return }
        let trimmed = titleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if trimmed != current.title || detailsDraft != current.details {
            current.title = trimmed
            current.details = detailsDraft
            workspace.updateTask(current)
        }
    }
}

// MARK: - Calendar Date Picker Popover

struct TaskDueCalendarPopover: View {
    @Binding var selectedDate: Date?
    let referenceDate: Date

    @Environment(\.dismiss) private var dismiss
    @Environment(\.slateTheme) private var theme

    private var calendarBinding: Binding<Date> {
        Binding(
            get: { selectedDate ?? TaskDateHelper.todayDue(from: referenceDate) },
            set: { picked in
                let calendar = Calendar.current
                let timeSource = selectedDate ?? TaskDateHelper.todayDue(from: referenceDate, calendar: calendar)
                let hour = calendar.component(.hour, from: timeSource)
                let minute = calendar.component(.minute, from: timeSource)
                selectedDate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: picked) ?? picked
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SlateSpacing.md) {
            HStack(spacing: SlateSpacing.xs) {
                presetButton("Today", date: TaskDateHelper.todayDue(from: referenceDate))
                presetButton("Tomorrow", date: TaskDateHelper.tomorrowDue(from: referenceDate))
                presetButton("Next Week", date: TaskDateHelper.nextWeekDue(from: referenceDate))
                Spacer(minLength: 0)
                if selectedDate != nil {
                    Button("Clear") {
                        selectedDate = nil
                        dismiss()
                    }
                    .buttonStyle(.plain)
                    .font(SlateFont.captionMedium)
                    .foregroundStyle(theme.palette.textTertiary)
                }
            }

            DatePicker(
                "Due Date",
                selection: calendarBinding,
                displayedComponents: [.date]
            )
            .datePickerStyle(.graphical)
            .labelsHidden()
        }
        .padding(SlateSpacing.lg)
        .frame(width: 280)
        .background(theme.palette.surface)
    }

    private func presetButton(_ title: String, date: Date) -> some View {
        let isMatch = selectedDate.map { Calendar.current.isDate($0, inSameDayAs: date) } ?? false
        return Button {
            selectedDate = date
            dismiss()
        } label: {
            Text(title)
                .font(SlateFont.captionMedium)
                .foregroundStyle(isMatch ? theme.accent : theme.palette.textSecondary)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(
                    RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                        .fill(isMatch ? theme.accentSoft : theme.palette.raised)
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Attachments & File Picker

func pickAttachmentFile(completion: @escaping (URL) -> Void) {
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = false
    panel.canChooseFiles = true
    panel.prompt = "Attach"
    if panel.runModal() == .OK, let url = panel.url {
        completion(url)
    }
}

struct AttachmentRowView: View {
    let attachment: Attachment

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace

    var body: some View {
        HStack(spacing: SlateSpacing.sm) {
            Image(systemName: iconName)
                .font(.system(size: 12))
                .foregroundStyle(theme.accent)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 1) {
                Text(attachment.displayName)
                    .font(SlateFont.small)
                    .foregroundStyle(theme.palette.textPrimary)
                    .lineLimit(1)
                Text(ByteCountFormatter.string(fromByteCount: attachment.byteSize, countStyle: .file))
                    .font(SlateFont.caption)
                    .foregroundStyle(theme.palette.textTertiary)
            }

            Spacer(minLength: 0)

            SlateIconButton(systemImage: "arrow.up.forward.square", help: "Open File", size: 22) {
                if let url = workspace.attachmentURL(for: attachment) {
                    NSWorkspace.shared.open(url)
                }
            }

            SlateIconButton(systemImage: "trash", help: "Remove Attachment", size: 22) {
                workspace.deleteAttachment(attachment)
            }
        }
        .padding(.horizontal, SlateSpacing.md)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .fill(theme.palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .strokeBorder(theme.palette.border, lineWidth: 1)
        )
    }

    private var iconName: String {
        switch attachment.kind {
        case .image: "photo"
        case .pdf: "doc.richtext"
        case .document: "doc.text"
        case .archive: "archivebox"
        case .audio: "waveform"
        case .video: "film"
        case .other: "paperclip"
        }
    }
}

// MARK: - Simple Flow Layout for Tag Chips

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += lineHeight + spacing
                lineHeight = 0
            }
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
        }
        return CGSize(width: proposal.width ?? currentX, height: currentY + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += lineHeight + spacing
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: currentX, y: currentY), proposal: ProposedViewSize(size))
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
        }
    }
}
