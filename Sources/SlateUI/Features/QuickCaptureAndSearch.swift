import SwiftUI
import SlateCore

// MARK: - Quick Capture Sheet (⌘T / ⌘N)

struct QuickCaptureSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation

    @State private var mode: QuickCaptureMode = .task
    @State private var title: String = ""
    @State private var bodyText: String = ""
    @State private var priority: TaskPriority = .none
    @State private var selectedDueDate: Date? = nil
    @State private var showDueCalendarPopover = false
    @State private var selectedProjectID: UUID? = nil
    @State private var isInbox: Bool = true
    @State private var selectedFolderID: UUID? = nil
    @FocusState private var isTitleFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("Capture", selection: $mode) {
                    ForEach(QuickCaptureMode.allCases) { item in
                        Text(item.displayName).tag(item)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 150)

                Spacer()

                SlateIconButton(systemImage: "xmark", help: "Close (Esc)", size: 24) {
                    dismiss()
                }
            }
            .padding(.horizontal, SlateSpacing.xl)
            .padding(.vertical, SlateSpacing.lg)

            Rectangle().fill(theme.palette.border).frame(height: 1)

            VStack(alignment: .leading, spacing: SlateSpacing.lg) {
                TextField(mode == .task ? "Task title…" : "Note title…", text: $title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(theme.palette.textPrimary)
                    .focused($isTitleFocused)
                    .onSubmit {
                        if mode == .task { save() }
                    }

                ZStack(alignment: .topLeading) {
                    if bodyText.isEmpty {
                        Text(mode == .task ? "Details or notes (optional)…" : "Write a note…")
                            .font(SlateFont.body)
                            .foregroundStyle(theme.palette.textDisabled)
                            .padding(.top, 8)
                            .padding(.leading, 8)
                    }
                    TextEditor(text: $bodyText)
                        .font(SlateFont.body)
                        .foregroundStyle(theme.palette.textPrimary)
                        .scrollContentBackground(.hidden)
                        .padding(4)
                        .frame(height: mode == .task ? 84 : 150)
                }
                .background(RoundedRectangle(cornerRadius: SlateRadius.sm).fill(theme.palette.surface))
                .overlay(RoundedRectangle(cornerRadius: SlateRadius.sm).strokeBorder(theme.palette.border, lineWidth: 1))

                if mode == .task {
                    taskOptions
                } else {
                    noteOptions
                }
            }
            .padding(SlateSpacing.xl)

            Rectangle().fill(theme.palette.border).frame(height: 1)

            HStack {
                Text(mode == .task ? "Saves directly to your local library" : "Opens in Notes after saving")
                    .font(SlateFont.caption)
                    .foregroundStyle(theme.palette.textTertiary)
                Spacer()
                SlateButton("Cancel", kind: .quiet, isSmall: true) {
                    dismiss()
                }
                SlateButton(mode == .task ? "Create Task" : "Create Note", kind: .primary, isSmall: true, action: save)
                    .disabled(canSave == false)
                    .keyboardShortcut(.return, modifiers: [.command])
            }
            .padding(.horizontal, SlateSpacing.xl)
            .padding(.vertical, SlateSpacing.lg)
        }
        .frame(width: 500)
        .background(theme.palette.background)
        .onAppear {
            mode = navigation.quickCaptureMode
            if let presetDue = navigation.quickCaptureDueDate {
                selectedDueDate = presetDue
                isInbox = false
                navigation.quickCaptureDueDate = nil
            } else if case let .project(projID) = navigation.selection {
                selectedProjectID = projID
                isInbox = false
            } else if navigation.selection == .today {
                selectedDueDate = TaskDateHelper.todayDue(from: workspace.currentDate)
                isInbox = false
            } else {
                isInbox = true
            }
            isTitleFocused = true
            DispatchQueue.main.async {
                isTitleFocused = true
            }
        }
    }

    private var canSave: Bool {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if mode == .task {
            return !trimmedTitle.isEmpty
        }
        return !trimmedTitle.isEmpty || !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var taskOptions: some View {
        HStack(spacing: SlateSpacing.md) {
            Button {
                showDueCalendarPopover.toggle()
            } label: {
                let dueLabel: String = if let selectedDueDate {
                    TaskDateHelper.shortLabel(for: selectedDueDate, reference: workspace.currentDate)
                } else {
                    "Due Date"
                }
                pillLabel(
                    icon: "calendar",
                    text: dueLabel,
                    active: selectedDueDate != nil
                )
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showDueCalendarPopover, arrowEdge: .bottom) {
                TaskDueCalendarPopover(
                    selectedDate: $selectedDueDate,
                    referenceDate: workspace.currentDate
                )
            }

            Menu {
                ForEach(TaskPriority.allCases, id: \.self) { item in
                    Button(item.displayName) { priority = item }
                }
            } label: {
                pillLabel(
                    icon: "flag",
                    text: priority == .none ? "Priority" : priority.displayName,
                    active: priority != .none
                )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Menu {
                Button("Inbox") {
                    selectedProjectID = nil
                    isInbox = true
                }
                Button("No Project") {
                    selectedProjectID = nil
                    isInbox = false
                }
                if !workspace.projects.isEmpty {
                    Divider()
                    ForEach(workspace.projects) { proj in
                        Button(proj.displayName) {
                            selectedProjectID = proj.id
                            isInbox = false
                        }
                    }
                }
            } label: {
                let projectLabel = selectedProjectID.flatMap { workspace.findProject(id: $0)?.displayName }
                    ?? (isInbox ? "Inbox" : "General")
                pillLabel(icon: "tray", text: projectLabel, active: selectedProjectID != nil || isInbox)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Spacer()
        }
    }

    private var noteOptions: some View {
        HStack(spacing: SlateSpacing.md) {
            Menu {
                Button("Inbox") {
                    selectedFolderID = nil
                    isInbox = true
                }
                Button("Unfiled") {
                    selectedFolderID = nil
                    isInbox = false
                }
                if !workspace.folders.isEmpty {
                    Divider()
                    ForEach(workspace.folders) { folder in
                        Button(folder.displayName) {
                            selectedFolderID = folder.id
                            isInbox = false
                        }
                    }
                }
            } label: {
                let folderName = selectedFolderID.flatMap { workspace.findFolder(id: $0)?.displayName }
                    ?? (isInbox ? "Inbox" : "Unfiled")
                pillLabel(icon: "folder", text: folderName, active: selectedFolderID != nil || isInbox)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Menu {
                Button("No Project") { selectedProjectID = nil }
                if !workspace.projects.isEmpty {
                    Divider()
                    ForEach(workspace.projects) { proj in
                        Button(proj.displayName) { selectedProjectID = proj.id }
                    }
                }
            } label: {
                let projName = selectedProjectID.flatMap { workspace.findProject(id: $0)?.displayName } ?? "Project"
                pillLabel(icon: "square.stack.3d.up", text: projName, active: selectedProjectID != nil)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Spacer()
        }
    }

    private func pillLabel(icon: String, text: String, active: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
            Text(text)
                .font(SlateFont.captionMedium)
        }
        .foregroundStyle(active ? theme.accent : theme.palette.textSecondary)
        .padding(.horizontal, 9)
        .frame(height: 26)
        .background(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .fill(active ? theme.accentSoft : theme.palette.raised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .strokeBorder(active ? theme.selectionBorder : theme.palette.border, lineWidth: 1)
        )
    }

    private func save() {
        guard canSave else { return }
        if mode == .task {
            if let created = workspace.createTask(
                title: title,
                details: bodyText,
                priority: priority,
                dueAt: selectedDueDate,
                isInbox: isInbox && selectedProjectID == nil,
                projectID: selectedProjectID
            ) {
                navigation.openTask(created.id)
            }
        } else {
            if let created = workspace.createNote(
                title: title,
                bodyMarkdown: bodyText,
                folderID: selectedFolderID,
                projectID: selectedProjectID,
                isInbox: isInbox && selectedFolderID == nil && selectedProjectID == nil
            ) {
                navigation.openNote(created.id)
            }
        }
        dismiss()
    }
}

// MARK: - Quick Search Sheet (⌘K)

struct QuickSearchSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation

    @State private var query: String = ""
    @State private var criteria = SearchFilterCriteria(status: .all)
    @State private var selectedIndex: Int = 0
    @State private var scrollTrigger: Int = 0
    @State private var keyMonitor: Any?
    @FocusState private var isSearchFocused: Bool

    private struct SearchHit: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let icon: String
        let tint: Color
        let section: String
        let action: () -> Void
    }

    private var effectiveCriteria: SearchFilterCriteria {
        var value = criteria
        value.query = query
        return value
    }

    private var hits: [SearchHit] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasFilters = criteria.hasActiveFilters
        if trimmed.isEmpty && !hasFilters {
            return recentHits
        }

        let results = workspace.advancedSearch(effectiveCriteria)
        var hits: [SearchHit] = []

        for task in results.tasks {
            hits.append(SearchHit(
                id: "task.\(task.id.uuidString)",
                title: task.displayTitle,
                subtitle: taskSubtitle(task),
                icon: task.isCompleted ? "checkmark.circle.fill" : (task.status == .inProgress ? "circle.dotted" : "circle"),
                tint: task.isCompleted ? theme.palette.success : theme.accent,
                section: "Tasks",
                action: { [weak navigation] in
                    guard let navigation else { return }
                    if let projectID = task.projectID {
                        navigation.select(.project(projectID))
                    } else if task.isInbox {
                        navigation.select(.inbox)
                    } else {
                        navigation.select(.allTasks)
                    }
                    navigation.openTask(task.id)
                    workspace.recordRecentItem(
                        id: task.id,
                        kind: .task,
                        title: task.displayTitle,
                        subtitle: taskSubtitle(task)
                    )
                }
            ))
        }

        for note in results.notes {
            hits.append(SearchHit(
                id: "note.\(note.id.uuidString)",
                title: note.displayTitle,
                subtitle: note.excerpt.isEmpty ? "Empty note" : note.excerpt,
                icon: note.isFavorite ? "star.fill" : "note.text",
                tint: note.isFavorite ? theme.palette.warning : theme.accent,
                section: "Notes",
                action: { [weak navigation] in
                    navigation?.openNote(note.id)
                    workspace.recordRecentItem(
                        id: note.id,
                        kind: .note,
                        title: note.displayTitle,
                        subtitle: note.excerpt.isEmpty ? "Note" : note.excerpt
                    )
                }
            ))
        }

        for project in results.projects {
            hits.append(SearchHit(
                id: "project.\(project.id.uuidString)",
                title: project.displayName,
                subtitle: project.summary.isEmpty ? "Project" : project.summary,
                icon: project.iconName,
                tint: Color(hex: project.accentHex),
                section: "Projects",
                action: { [weak navigation] in
                    navigation?.select(.project(project.id))
                    workspace.recordRecentItem(
                        id: project.id,
                        kind: .project,
                        title: project.displayName,
                        subtitle: project.summary.isEmpty ? "Project" : project.summary
                    )
                }
            ))
        }

        for tag in results.tags where criteria.tagID == nil {
            hits.append(SearchHit(
                id: "tag.\(tag.id.uuidString)",
                title: tag.displayName,
                subtitle: "Filter tasks by this tag",
                icon: "tag",
                tint: Color(hex: tag.colorHex),
                section: "Tags",
                action: { criteria.tagID = tag.id; query = "" }
            ))
        }

        return hits
    }

    private var recentHits: [SearchHit] {
        workspace.recentItems.compactMap { recent -> SearchHit? in
            switch recent.kind {
            case .task:
                guard let task = workspace.findTask(id: recent.id) else { return nil }
                return SearchHit(
                    id: "recent.task.\(recent.id.uuidString)",
                    title: recent.title,
                    subtitle: recent.subtitle,
                    icon: task.isCompleted ? "checkmark.circle.fill" : "circle",
                    tint: task.isCompleted ? theme.palette.success : theme.accent,
                    section: "Recent",
                    action: { [weak navigation] in
                        navigation?.openTask(task.id)
                        workspace.recordRecentItem(id: task.id, kind: .task, title: task.displayTitle, subtitle: recent.subtitle)
                    }
                )
            case .note:
                guard workspace.findNote(id: recent.id) != nil else { return nil }
                return SearchHit(
                    id: "recent.note.\(recent.id.uuidString)",
                    title: recent.title,
                    subtitle: recent.subtitle,
                    icon: "note.text",
                    tint: theme.accent,
                    section: "Recent",
                    action: { [weak navigation] in
                        navigation?.openNote(recent.id)
                        workspace.recordRecentItem(id: recent.id, kind: .note, title: recent.title, subtitle: recent.subtitle)
                    }
                )
            case .project:
                guard workspace.findProject(id: recent.id) != nil else { return nil }
                return SearchHit(
                    id: "recent.project.\(recent.id.uuidString)",
                    title: recent.title,
                    subtitle: recent.subtitle,
                    icon: "square.stack.3d.up",
                    tint: theme.accent,
                    section: "Recent",
                    action: { [weak navigation] in
                        navigation?.select(.project(recent.id))
                        workspace.recordRecentItem(id: recent.id, kind: .project, title: recent.title, subtitle: recent.subtitle)
                    }
                )
            }
        }
    }

    private var isShowingRecents: Bool {
        query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !criteria.hasActiveFilters
    }

    private func taskSubtitle(_ task: TaskItem) -> String {
        if task.isCompleted { return "Completed" }
        if let projectID = task.projectID, let project = workspace.findProject(id: projectID) {
            return project.displayName
        }
        if task.isInbox { return "Inbox" }
        return "No project"
    }

    private var clampedIndex: Int {
        guard !hits.isEmpty else { return 0 }
        return min(max(selectedIndex, 0), hits.count - 1)
    }

    var body: some View {
        let visibleHits = hits
        let selected = visibleHits.isEmpty ? 0 : min(max(selectedIndex, 0), visibleHits.count - 1)

        return VStack(spacing: 0) {
            searchHeader
            filterBar
            Rectangle().fill(theme.palette.border).frame(height: 1)

            if visibleHits.isEmpty {
                emptyState
            } else {
                resultList(visibleHits, selected: selected)
            }

            Rectangle().fill(theme.palette.border).frame(height: 1)
            footer(resultCount: visibleHits.count)
        }
        .frame(width: 660)
        .background(theme.palette.background)
        .onChange(of: query) { _, _ in resetSelection() }
        .onChange(of: criteria) { _, _ in resetSelection() }
        .onAppear {
            DispatchQueue.main.async { isSearchFocused = true }
            installKeyMonitor()
        }
        .onDisappear(perform: removeKeyMonitor)
    }

    private var searchHeader: some View {
        HStack(spacing: SlateSpacing.lg) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.accent)
                .frame(width: 18)

            TextField("Search tasks, notes, projects, tags…", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(theme.palette.textPrimary)
                .focused($isSearchFocused)
                .accessibilityIdentifier("search-field")
                .onSubmit { activateSelected() }
                .onKeyPress(.downArrow) {
                    moveSelection(by: 1)
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    moveSelection(by: -1)
                    return .handled
                }
                .onKeyPress(.escape) {
                    dismiss()
                    return .handled
                }

            Text("⌘K")
                .font(SlateFont.micro)
                .foregroundStyle(theme.palette.textDisabled)
                .padding(.horizontal, 5)
                .frame(height: 18)
                .background(
                    RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                        .fill(theme.palette.raised)
                )

            SlateIconButton(systemImage: "xmark", help: "Close (Esc)", size: 24) {
                dismiss()
            }
        }
        .padding(.horizontal, SlateSpacing.xl)
        .padding(.top, SlateSpacing.lg)
        .padding(.bottom, SlateSpacing.md)
    }

    private var filterBar: some View {
        HStack(spacing: SlateSpacing.sm) {
            filterMenu("Status", icon: "circle.dashed", active: criteria.status != .all, value: criteria.status.displayName) {
                Button("All") { criteria.status = .all }
                ForEach(FilterStatusScope.allCases, id: \.self) { scope in
                    Button(scope.displayName) { criteria.status = scope }
                }
            }

            filterMenu("Priority", icon: "flag", active: criteria.priority != nil, value: criteria.priority?.displayName) {
                Button("Any priority") { criteria.priority = nil }
                ForEach(TaskPriority.allCases, id: \.self) { priority in
                    Button(priority.displayName) { criteria.priority = priority }
                }
            }

            if !workspace.tags.isEmpty {
                filterMenu("Tag", icon: "tag", active: criteria.tagID != nil, value: workspace.tags.first { $0.id == criteria.tagID }?.displayName) {
                    Button("Any tag") { criteria.tagID = nil }
                    ForEach(workspace.tags) { tag in
                        Button(tag.displayName) { criteria.tagID = tag.id }
                    }
                }
            }

            if !workspace.projects.isEmpty {
                filterMenu("Project", icon: "square.stack.3d.up", active: criteria.projectID != nil, value: workspace.projects.first { $0.id == criteria.projectID }?.displayName) {
                    Button("Any project") { criteria.projectID = nil }
                    ForEach(workspace.projects) { project in
                        Button(project.displayName) { criteria.projectID = project.id }
                    }
                }
            }

            filterMenu("Dates", icon: "calendar", active: criteria.dueScope != .any, value: criteria.dueScope == .any ? nil : criteria.dueScope.displayName) {
                ForEach(FilterDueScope.allCases, id: \.self) { scope in
                    Button(scope.displayName) { criteria.dueScope = scope }
                }
            }

            if criteria.hasActiveFilters {
                Button {
                    clearFilters()
                } label: {
                    Text("Clear")
                        .font(SlateFont.captionMedium)
                        .foregroundStyle(theme.palette.textSecondary)
                }
                .buttonStyle(.plain)
                .help("Clear all filters")
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, SlateSpacing.xl)
        .padding(.bottom, SlateSpacing.md)
        .frame(height: 32)
    }

    private func filterMenu(
        _ title: String,
        icon: String,
        active: Bool,
        value: String?,
        @ViewBuilder content: () -> some View
    ) -> some View {
        Menu(content: content) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .medium))
                Text(value ?? title)
                    .font(SlateFont.captionMedium)
                Image(systemName: "chevron.down")
                    .font(.system(size: 7, weight: .bold))
            }
            .foregroundStyle(active ? theme.accent : theme.palette.textSecondary)
            .padding(.horizontal, 7)
            .frame(height: 24)
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                    .fill(active ? theme.accentSoft : theme.palette.raised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                    .strokeBorder(active ? theme.selectionBorder : theme.palette.border, lineWidth: 1)
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel("Filter by \(title)")
    }

    @ViewBuilder
    private var emptyState: some View {
        VStack(spacing: SlateSpacing.sm) {
            Image(systemName: isShowingRecents ? "clock.arrow.circlepath" : "magnifyingglass")
                .font(.system(size: 20))
                .foregroundStyle(theme.palette.textDisabled)
            Text(isShowingRecents ? "Search everything, or filter below" : "No matches")
                .font(SlateFont.bodyMedium)
                .foregroundStyle(theme.palette.textSecondary)
            Text(isShowingRecents
                 ? "Try tag:urgent, project:orbit, priority:high, due:today or is:overdue."
                 : "Try adjusting the query or filters.")
                .font(SlateFont.small)
                .foregroundStyle(theme.palette.textTertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 220)
    }

    private func resultList(_ visibleHits: [SearchHit], selected: Int) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(visibleHits.enumerated()), id: \.element.id) { index, hit in
                        if index == 0 || visibleHits[index - 1].section != hit.section {
                            Text(hit.section)
                                .font(SlateFont.micro)
                                .foregroundStyle(theme.palette.textTertiary)
                                .padding(.horizontal, SlateSpacing.sm)
                                .padding(.top, index == 0 ? 0 : SlateSpacing.sm)
                        }
                        searchRow(hit, isSelected: index == selected)
                            .id(hit.id)
                            .onHover { hovering in
                                if hovering { selectedIndex = index }
                            }
                    }
                }
                .padding(SlateSpacing.sm)
            }
            .scrollIndicators(.hidden)
            .frame(height: 340)
            .onChange(of: scrollTrigger) { _, _ in
                guard visibleHits.indices.contains(selected) else { return }
                withAnimation(SlateMotion.selection) {
                    proxy.scrollTo(visibleHits[selected].id, anchor: .center)
                }
            }
        }
    }

    private func searchRow(_ hit: SearchHit, isSelected: Bool) -> some View {
        Button {
            activate(hit)
        } label: {
            HStack(spacing: SlateSpacing.md) {
                Image(systemName: hit.icon)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(hit.tint)
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 2) {
                    Text(hit.title)
                        .font(SlateFont.bodyMedium)
                        .foregroundStyle(theme.palette.textPrimary)
                        .lineLimit(1)
                    Text(hit.subtitle)
                        .font(SlateFont.caption)
                        .foregroundStyle(theme.palette.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: SlateSpacing.md)

                Image(systemName: "return")
                    .font(.system(size: 9))
                    .foregroundStyle(theme.palette.textDisabled)
                    .opacity(isSelected ? 1 : 0)
            }
            .padding(.horizontal, SlateSpacing.md)
            .frame(height: 42)
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                    .fill(isSelected ? theme.accentSoft : .clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                    .strokeBorder(isSelected ? theme.selectionBorder : .clear, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(hit.title), \(hit.subtitle)")
    }

    private func footer(resultCount: Int) -> some View {
        HStack(spacing: SlateSpacing.lg) {
            hint("↑↓", "Navigate")
            hint("↵", "Open")
            hint("esc", "Close")
            Spacer()
            if resultCount > 0 {
                Text("\(resultCount) \(resultCount == 1 ? "result" : "results")")
                    .font(SlateFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(theme.palette.textDisabled)
            }
        }
        .padding(.horizontal, SlateSpacing.xl)
        .padding(.vertical, SlateSpacing.md)
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: SlateSpacing.xs) {
            ShortcutKeyCap(text: key)
            Text(label)
                .font(SlateFont.caption)
                .foregroundStyle(theme.palette.textTertiary)
        }
    }

    private func resetSelection() {
        selectedIndex = 0
        scrollTrigger += 1
    }

    private func clearFilters() {
        criteria = SearchFilterCriteria(status: .all)
        resetSelection()
    }

    private func moveSelection(by delta: Int) {
        let count = hits.count
        guard count > 0 else { return }
        selectedIndex = (clampedIndex + delta + count) % count
        scrollTrigger += 1
    }

    private func activateSelected() {
        let visibleHits = hits
        guard !visibleHits.isEmpty else { return }
        activate(visibleHits[clampedIndex])
    }

    private func activate(_ hit: SearchHit) {
        hit.action()
        dismiss()
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if let textView = NSApp.keyWindow?.firstResponder as? NSTextView,
               textView.hasMarkedText() {
                return event
            }

            switch event.keyCode {
            case 125:
                moveSelection(by: 1)
                return nil
            case 126:
                moveSelection(by: -1)
                return nil
            case 36, 76:
                activateSelected()
                return nil
            case 53:
                dismiss()
                return nil
            default:
                return event
            }
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }
}

// MARK: - Project Create / Edit Sheet

struct ProjectEditorSheet: View {
    let existingProject: Project?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation

    @State private var name: String = ""
    @State private var summary: String = ""
    @State private var iconName: String = SlatePresetColors.projectIcons[0]
    @State private var accentHex: String = SlatePresetColors.projectHexes[0]
    @FocusState private var isNameFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: SlateSpacing.md) {
                ProjectGlyph(symbolName: iconName, color: Color(hex: accentHex), size: 28)
                Text(existingProject == nil ? "New Project" : "Edit Project")
                    .font(SlateFont.sectionTitle)
                    .foregroundStyle(theme.palette.textPrimary)
                Spacer()
                SlateIconButton(systemImage: "xmark", help: "Close", size: 24) {
                    dismiss()
                }
            }
            .padding(.horizontal, SlateSpacing.xl)
            .padding(.vertical, SlateSpacing.lg)

            Rectangle().fill(theme.palette.border).frame(height: 1)

            VStack(alignment: .leading, spacing: SlateSpacing.xl) {
                VStack(alignment: .leading, spacing: SlateSpacing.sm) {
                    Text("Name")
                        .font(SlateFont.smallMedium)
                        .foregroundStyle(theme.palette.textSecondary)
                    SlateTextInput("e.g. Launch 1.0", text: $name)
                        .focused($isNameFocused)
                }

                VStack(alignment: .leading, spacing: SlateSpacing.sm) {
                    Text("Description")
                        .font(SlateFont.smallMedium)
                        .foregroundStyle(theme.palette.textSecondary)
                    SlateTextInput("Optional short summary", text: $summary)
                }

                VStack(alignment: .leading, spacing: SlateSpacing.sm) {
                    Text("Color")
                        .font(SlateFont.smallMedium)
                        .foregroundStyle(theme.palette.textSecondary)
                    HStack(spacing: SlateSpacing.md) {
                        ForEach(SlatePresetColors.projectHexes, id: \.self) { hex in
                            Button {
                                accentHex = hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 22, height: 22)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(theme.palette.textPrimary, lineWidth: accentHex == hex ? 2 : 0)
                                            .padding(-3)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: SlateSpacing.sm) {
                    Text("Icon")
                        .font(SlateFont.smallMedium)
                        .foregroundStyle(theme.palette.textSecondary)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                        ForEach(SlatePresetColors.projectIcons, id: \.self) { symbol in
                            let selected = iconName == symbol
                            Button {
                                iconName = symbol
                            } label: {
                                Image(systemName: symbol)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(selected ? Color(hex: accentHex) : theme.palette.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 34)
                                    .background(
                                        RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                                            .fill(selected ? Color(hex: accentHex).opacity(0.16) : theme.palette.surface)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                                            .strokeBorder(selected ? Color(hex: accentHex).opacity(0.6) : theme.palette.border, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(SlateSpacing.xl)

            Rectangle().fill(theme.palette.border).frame(height: 1)

            HStack {
                Spacer()
                SlateButton("Cancel", kind: .quiet, isSmall: true) {
                    dismiss()
                }
                SlateButton(existingProject == nil ? "Create Project" : "Save Changes", kind: .primary, isSmall: true, action: save)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .keyboardShortcut(.return, modifiers: [.command])
            }
            .padding(.horizontal, SlateSpacing.xl)
            .padding(.vertical, SlateSpacing.lg)
        }
        .frame(width: 420)
        .background(theme.palette.background)
        .onAppear {
            if let existingProject {
                name = existingProject.name
                summary = existingProject.summary
                iconName = existingProject.iconName
                accentHex = existingProject.accentHex
            }
            isNameFocused = true
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if var updated = existingProject {
            updated.name = trimmed
            updated.summary = summary
            updated.iconName = iconName
            updated.accentHex = accentHex
            workspace.updateProject(updated)
        } else if let created = workspace.createProject(
            name: trimmed,
            summary: summary,
            iconName: iconName,
            accentHex: accentHex
        ) {
            navigation.isProjectsExpanded = true
            navigation.select(.project(created.id))
        }
        dismiss()
    }
}
