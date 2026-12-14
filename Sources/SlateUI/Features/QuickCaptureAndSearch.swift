import SwiftUI
import SlateCore

// MARK: - Quick Capture Sheet (⌘N / ⇧⌘N)

struct QuickCaptureSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation

    @State private var mode: QuickCaptureMode = .task
    @State private var title: String = ""
    @State private var bodyText: String = ""
    @State private var priority: TaskPriority = .none
    @State private var dueOption: DueOption = .none
    @State private var selectedProjectID: UUID? = nil
    @State private var isInbox: Bool = true
    @State private var selectedFolderID: UUID? = nil
    @FocusState private var isTitleFocused: Bool

    enum DueOption: String, CaseIterable, Identifiable {
        case none = "No date"
        case today = "Today"
        case tomorrow = "Tomorrow"
        case nextWeek = "Next Week"
        var id: String { rawValue }
    }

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
                        Text(mode == .task ? "Details or notes (optional)…" : "Write in Markdown…")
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
            if case let .project(projID) = navigation.selection {
                selectedProjectID = projID
                isInbox = false
            } else if navigation.selection == .today {
                dueOption = .today
                isInbox = false
            } else {
                isInbox = true
            }
            isTitleFocused = true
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
            Menu {
                ForEach(DueOption.allCases) { opt in
                    Button(opt.rawValue) { dueOption = opt }
                }
            } label: {
                pillLabel(
                    icon: "calendar",
                    text: dueOption == .none ? "Due Date" : dueOption.rawValue,
                    active: dueOption != .none
                )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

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
            let dueAt: Date? = switch dueOption {
            case .none: nil
            case .today: TaskDateHelper.todayDue(from: workspace.currentDate)
            case .tomorrow: TaskDateHelper.tomorrowDue(from: workspace.currentDate)
            case .nextWeek: TaskDateHelper.nextWeekDue(from: workspace.currentDate)
            }
            if let created = workspace.createTask(
                title: title,
                details: bodyText,
                priority: priority,
                dueAt: dueAt,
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

    private var results: WorkspaceSearchResults {
        workspace.search(query: query)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: SlateSpacing.md) {
                SlateSearchField("Search tasks, notes, projects…", text: $query)
                SlateIconButton(systemImage: "xmark", help: "Close", size: 24) {
                    dismiss()
                }
            }
            .padding(SlateSpacing.lg)

            Rectangle().fill(theme.palette.border).frame(height: 1)

            if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack(spacing: SlateSpacing.sm) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 20))
                        .foregroundStyle(theme.palette.textDisabled)
                    Text("Jump to anything in Slate")
                        .font(SlateFont.bodyMedium)
                        .foregroundStyle(theme.palette.textSecondary)
                    Text("Search across tasks, Markdown notes, projects and tags.")
                        .font(SlateFont.small)
                        .foregroundStyle(theme.palette.textTertiary)
                }
                .frame(maxWidth: .infinity, minHeight: 220)
            } else if results.isEmpty {
                VStack(spacing: SlateSpacing.sm) {
                    Text("No matches for \"\(query)\"")
                        .font(SlateFont.bodyMedium)
                        .foregroundStyle(theme.palette.textSecondary)
                }
                .frame(maxWidth: .infinity, minHeight: 220)
            } else {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: SlateSpacing.lg) {
                        if !results.projects.isEmpty {
                            searchGroup("Projects") {
                                ForEach(results.projects) { project in
                                    searchRow(
                                        title: project.displayName,
                                        subtitle: project.summary.isEmpty ? "Project" : project.summary,
                                        icon: project.iconName,
                                        tint: Color(hex: project.accentHex)
                                    ) {
                                        navigation.select(.project(project.id))
                                        dismiss()
                                    }
                                }
                            }
                        }

                        if !results.tasks.isEmpty {
                            searchGroup("Tasks") {
                                ForEach(results.tasks.prefix(12)) { task in
                                    searchRow(
                                        title: task.displayTitle,
                                        subtitle: task.isCompleted ? "Completed" : (task.projectID.flatMap { workspace.findProject(id: $0)?.displayName } ?? (task.isInbox ? "Inbox" : "Task")),
                                        icon: task.isCompleted ? "checkmark.circle.fill" : "circle",
                                        tint: task.isCompleted ? theme.palette.success : theme.accent
                                    ) {
                                        if let projectID = task.projectID {
                                            navigation.select(.project(projectID))
                                        } else if task.isInbox {
                                            navigation.select(.inbox)
                                        } else {
                                            navigation.select(.allTasks)
                                        }
                                        navigation.openTask(task.id)
                                        dismiss()
                                    }
                                }
                            }
                        }

                        if !results.notes.isEmpty {
                            searchGroup("Notes") {
                                ForEach(results.notes.prefix(12)) { note in
                                    searchRow(
                                        title: note.displayTitle,
                                        subtitle: note.excerpt.isEmpty ? "Empty note" : note.excerpt,
                                        icon: "note.text",
                                        tint: theme.accent
                                    ) {
                                        navigation.openNote(note.id)
                                        dismiss()
                                    }
                                }
                            }
                        }
                    }
                    .padding(SlateSpacing.lg)
                }
                .frame(maxHeight: 360)
            }
        }
        .frame(width: 540)
        .background(theme.palette.background)
    }

    private func searchGroup<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: SlateSpacing.xs) {
            Text(title.uppercased())
                .font(SlateFont.micro)
                .tracking(0.7)
                .foregroundStyle(theme.palette.textTertiary)
                .padding(.horizontal, SlateSpacing.sm)
            content()
        }
    }

    private func searchRow(
        title: String,
        subtitle: String,
        icon: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: SlateSpacing.md) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(tint)
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(SlateFont.bodyMedium)
                        .foregroundStyle(theme.palette.textPrimary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(SlateFont.caption)
                        .foregroundStyle(theme.palette.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "return")
                    .font(.system(size: 10))
                    .foregroundStyle(theme.palette.textDisabled)
            }
            .padding(.horizontal, SlateSpacing.md)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: SlateRadius.sm).fill(theme.palette.surface))
            .overlay(RoundedRectangle(cornerRadius: SlateRadius.sm).strokeBorder(theme.palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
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
