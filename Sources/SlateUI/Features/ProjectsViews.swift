import SwiftUI
import SlateCore

struct ProjectsView: View {
    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation
    @State private var showArchived = false

    private var displayedProjects: [Project] {
        showArchived ? workspace.projects + workspace.archivedProjects : workspace.projects
    }

    var body: some View {
        WorkspacePage(
            title: "Projects",
            subtitle: "Focused spaces for related tasks, lists and notes.",
            trailing: {
                HStack(spacing: SlateSpacing.sm) {
                    if !workspace.archivedProjects.isEmpty {
                        SlateButton(
                            showArchived ? "Hide Archived" : "Archived (\(workspace.archivedProjects.count))",
                            systemImage: "archivebox",
                            kind: .quiet,
                            isSmall: true
                        ) {
                            withAnimation(SlateMotion.content) { showArchived.toggle() }
                        }
                    }

                    SlateButton("New Project", systemImage: "plus", kind: .primary, isSmall: true) {
                        navigation.presentNewProject()
                    }
                }
            }
        ) {
            if displayedProjects.isEmpty {
                EmptyStateView(
                    systemImage: "square.stack.3d.up",
                    title: "No projects yet",
                    message: "Projects group a body of work together. Yours will appear here with their tasks and notes.",
                    actionTitle: "Create Project"
                ) {
                    navigation.presentNewProject()
                }
            } else {
                ScrollView(.vertical) {
                    LazyVStack(spacing: SlateSpacing.md) {
                        ForEach(displayedProjects) { project in
                            ProjectSummaryRow(project: project) {
                                navigation.select(.project(project.id))
                            }
                        }
                    }
                    .padding(SlateLayout.pageHorizontal)
                    .frame(maxWidth: 820, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
            }
        }
    }
}

private struct ProjectSummaryRow: View {
    let project: Project
    let action: () -> Void

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation
    @AppStorage(PreferenceKeys.confirmDeletions) private var confirmDeletions: Bool = true
    @State private var isHovered = false
    @State private var showDeleteConfirm = false

    private var progress: ProjectProgress {
        workspace.projectProgress(for: project.id)
    }

    private var noteCount: Int {
        workspace.notes(inProject: project.id).count
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: SlateSpacing.md) {
                HStack(spacing: SlateSpacing.lg) {
                    ProjectGlyph(
                        symbolName: project.iconName,
                        color: Color(hex: project.accentHex),
                        size: 34
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: SlateSpacing.sm) {
                            Text(project.displayName)
                                .font(SlateFont.bodyMedium)
                                .foregroundStyle(theme.palette.textPrimary)

                            if project.isArchived {
                                Text("Archived")
                                    .font(SlateFont.micro)
                                    .foregroundStyle(theme.palette.textTertiary)
                                    .padding(.horizontal, 6)
                                    .frame(height: 16)
                                    .background(Capsule().fill(theme.palette.raised))
                            }
                        }

                        if !project.summary.isEmpty {
                            Text(project.summary)
                                .font(SlateFont.small)
                                .foregroundStyle(theme.palette.textSecondary)
                                .lineLimit(2)
                        } else {
                            Text("No description")
                                .font(SlateFont.small)
                                .foregroundStyle(theme.palette.textTertiary)
                        }
                    }

                    Spacer(minLength: SlateSpacing.lg)

                    HStack(spacing: SlateSpacing.lg) {
                        if progress.total > 0 {
                            Label("\(progress.completed)/\(progress.total)", systemImage: "checkmark.circle")
                                .font(SlateFont.caption)
                                .monospacedDigit()
                                .foregroundStyle(theme.palette.textSecondary)
                        }
                        if noteCount > 0 {
                            Label("\(noteCount)", systemImage: "note.text")
                                .font(SlateFont.caption)
                                .monospacedDigit()
                                .foregroundStyle(theme.palette.textSecondary)
                        }
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(theme.palette.textDisabled)
                    }
                }

                if progress.total > 0 {
                    ProjectProgressBar(progress: progress)
                }
            }
            .padding(.horizontal, SlateSpacing.xl)
            .padding(.vertical, SlateSpacing.lg)
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous)
                    .fill(isHovered ? theme.palette.raised : theme.palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous)
                    .strokeBorder(theme.palette.border, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(SlateMotion.hover) { isHovered = hovering }
        }
        .contextMenu {
            Button("Open Project", action: action)
            Button("Edit Project") { navigation.presentEditProject(project) }
            Button(project.isArchived ? "Unarchive Project" : "Archive Project") {
                workspace.setProjectArchived(project, archived: !project.isArchived)
            }
            Divider()
            Button("Delete Project", role: .destructive) {
                if confirmDeletions {
                    showDeleteConfirm = true
                } else {
                    workspace.deleteProject(project)
                }
            }
        }
        .confirmationDialog(
            "Delete \"\(project.displayName)\"?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete Project", role: .destructive) {
                workspace.deleteProject(project)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Tasks and notes in this project will be preserved, not deleted.")
        }
        .accessibilityLabel(project.displayName)
    }
}

// MARK: - Project Detail View

struct ProjectDetailView: View {
    let project: Project

    enum ProjectTab: String, CaseIterable, Identifiable {
        case tasks = "Tasks"
        case notes = "Notes"
        var id: String { rawValue }
    }

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation
    @AppStorage(PreferenceKeys.confirmDeletions) private var confirmDeletions: Bool = true

    @State private var tab: ProjectTab = .tasks
    @State private var showCompleted = false
    @State private var newListName = ""
    @State private var isAddingList = false
    @State private var showDeleteConfirm = false

    private var lists: [TaskList] { workspace.lists(inProject: project.id) }
    private var allProjectTasks: [TaskItem] { workspace.tasks(inProject: project.id) }
    private var visibleTasks: [TaskItem] {
        showCompleted ? allProjectTasks : allProjectTasks.filter { !$0.isCompleted }
    }
    private var generalTasks: [TaskItem] {
        visibleTasks.filter { $0.listID == nil }
    }
    private var completedCount: Int {
        allProjectTasks.filter(\.isCompleted).count
    }
    private var progress: ProjectProgress {
        workspace.projectProgress(for: project.id)
    }
    private var projectNotes: [Note] {
        workspace.notes(inProject: project.id)
    }

    var body: some View {
        WorkspacePage(
            title: project.displayName,
            subtitle: project.summary.isEmpty ? "No description" : project.summary,
            trailing: {
                HStack(spacing: SlateSpacing.sm) {
                    Picker("Section", selection: $tab) {
                        ForEach(ProjectTab.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 140)

                    SlateButton("Edit", systemImage: "pencil", kind: .secondary, isSmall: true) {
                        navigation.presentEditProject(project)
                    }

                    Menu {
                        Button(project.isArchived ? "Unarchive Project" : "Archive Project") {
                            workspace.setProjectArchived(project, archived: !project.isArchived)
                        }
                        Divider()
                        Button("Delete Project", role: .destructive) {
                            if confirmDeletions {
                                showDeleteConfirm = true
                            } else {
                                deleteProject()
                            }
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
        ) {
            VStack(spacing: 0) {
                progressStrip
                Rectangle().fill(theme.palette.border).frame(height: 1)

                if tab == .tasks {
                    tasksTabContent
                } else {
                    notesTabContent
                }
            }
        }
        .confirmationDialog(
            "Delete \"\(project.displayName)\"?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete Project", role: .destructive, action: deleteProject)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Tasks and notes in this project will be preserved, not deleted.")
        }
    }

    private var progressStrip: some View {
        HStack(spacing: SlateSpacing.lg) {
            ProjectGlyph(symbolName: project.iconName, color: Color(hex: project.accentHex), size: 22)

            if progress.total > 0 {
                ProjectProgressBar(progress: progress)
                    .frame(maxWidth: 180)
                Text("\(progress.completed) of \(progress.total) complete")
                    .font(SlateFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(theme.palette.textSecondary)
            } else {
                Text("No tasks yet")
                    .font(SlateFont.caption)
                    .foregroundStyle(theme.palette.textTertiary)
            }

            Spacer()

            if tab == .tasks {
                if completedCount > 0 {
                    Button {
                        withAnimation(SlateMotion.content) { showCompleted.toggle() }
                    } label: {
                        Text(showCompleted ? "Hide Completed" : "Show Completed (\(completedCount))")
                            .font(SlateFont.captionMedium)
                            .foregroundStyle(theme.palette.textSecondary)
                    }
                    .buttonStyle(.plain)
                }

                SlateButton("Add List", systemImage: "text.badge.plus", kind: .quiet, isSmall: true) {
                    withAnimation(SlateMotion.content) { isAddingList.toggle() }
                }
            } else {
                SlateButton("New Note", systemImage: "note.text.badge.plus", kind: .secondary, isSmall: true) {
                    if let note = workspace.createNote(title: "", bodyMarkdown: "", projectID: project.id) {
                        navigation.openNote(note.id)
                    }
                }
            }
        }
        .padding(.horizontal, SlateLayout.pageHorizontal)
        .padding(.vertical, 10)
        .background(theme.palette.surface.opacity(0.6))
    }

    private var tasksTabContent: some View {
        VStack(spacing: 0) {
            VStack(spacing: SlateSpacing.sm) {
                QuickAddTaskBar(
                    placeholder: "Add a task to \(project.displayName)…",
                    defaultProjectID: project.id
                )

                if isAddingList {
                    HStack(spacing: SlateSpacing.sm) {
                        SlateTextInput("New list name…", text: $newListName, systemImage: "list.bullet") {
                            createList()
                        }
                        SlateButton("Create List", kind: .primary, isSmall: true, action: createList)
                        SlateButton("Cancel", kind: .quiet, isSmall: true) {
                            isAddingList = false
                            newListName = ""
                        }
                    }
                }
            }
            .padding(.horizontal, SlateLayout.pageHorizontal)
            .padding(.top, SlateSpacing.xl)
            .padding(.bottom, SlateSpacing.md)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)

            if allProjectTasks.isEmpty && lists.isEmpty {
                EmptyStateView(
                    systemImage: project.iconName,
                    title: "This project is ready",
                    message: "Add tasks above or organize work into lists for \(project.displayName)."
                )
            } else {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: SlateSpacing.xxl) {
                        if !generalTasks.isEmpty {
                            VStack(alignment: .leading, spacing: SlateSpacing.sm) {
                                if !lists.isEmpty {
                                    Text("GENERAL")
                                        .font(SlateFont.micro)
                                        .tracking(0.7)
                                        .foregroundStyle(theme.palette.textTertiary)
                                }
                                ForEach(generalTasks) { task in
                                    TaskRowView(
                                        task: task,
                                        showProjectBadge: false,
                                        onDropBefore: { draggedID in
                                            workspace.reorderTask(draggedID, before: task.id, in: generalTasks)
                                        }
                                    )
                                }
                            }
                        }

                        ForEach(lists) { list in
                            ProjectTaskListSection(
                                project: project,
                                list: list,
                                tasks: visibleTasks.filter { $0.listID == list.id },
                                onDropListBefore: { draggedID in
                                    withAnimation(SlateMotion.content) {
                                        workspace.reorderTaskList(draggedID, before: list.id, in: project.id)
                                    }
                                }
                            )
                        }
                    }
                    .padding(.horizontal, SlateLayout.pageHorizontal)
                    .padding(.top, SlateSpacing.sm)
                    .padding(.bottom, SlateSpacing.xxxl)
                    .frame(maxWidth: 860, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private var notesTabContent: some View {
        Group {
            if projectNotes.isEmpty {
                EmptyStateView(
                    systemImage: "note.text",
                    title: "No project notes yet",
                    message: "Keep specs, meeting notes and ideas linked directly to \(project.displayName).",
                    actionTitle: "Create Note"
                ) {
                    if let note = workspace.createNote(title: "", bodyMarkdown: "", projectID: project.id) {
                        navigation.openNote(note.id)
                    }
                }
            } else {
                ScrollView(.vertical) {
                    LazyVStack(spacing: SlateSpacing.sm) {
                        ForEach(projectNotes) { note in
                            Button {
                                navigation.openNote(note.id)
                            } label: {
                                HStack(spacing: SlateSpacing.md) {
                                    Image(systemName: note.isFavorite ? "star.fill" : "note.text")
                                        .font(.system(size: 13))
                                        .foregroundStyle(note.isFavorite ? theme.palette.warning : theme.accent)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(note.displayTitle)
                                            .font(SlateFont.bodyMedium)
                                            .foregroundStyle(theme.palette.textPrimary)
                                        if !note.excerpt.isEmpty {
                                            Text(note.excerpt)
                                                .font(SlateFont.small)
                                                .foregroundStyle(theme.palette.textSecondary)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer()
                                    Text(note.updatedAt.formatted(.relative(presentation: .named)))
                                        .font(SlateFont.caption)
                                        .foregroundStyle(theme.palette.textTertiary)
                                }
                                .padding(.horizontal, SlateSpacing.lg)
                                .padding(.vertical, 10)
                                .background(RoundedRectangle(cornerRadius: SlateRadius.md).fill(theme.palette.surface))
                                .overlay(RoundedRectangle(cornerRadius: SlateRadius.md).strokeBorder(theme.palette.border, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(SlateLayout.pageHorizontal)
                    .frame(maxWidth: 860, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private func createList() {
        let trimmed = newListName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        workspace.createTaskList(projectID: project.id, name: trimmed)
        newListName = ""
        isAddingList = false
    }

    private func deleteProject() {
        navigation.select(.projects)
        workspace.deleteProject(project)
    }
}

private struct ProjectTaskListSection: View {
    let project: Project
    let list: TaskList
    let tasks: [TaskItem]
    var onDropListBefore: ((UUID) -> Void)? = nil

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @State private var isAddingTask = false
    @State private var draftTitle = ""
    @State private var isDropTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: SlateSpacing.sm) {
            HStack(spacing: SlateSpacing.sm) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(theme.palette.textDisabled)
                    .help("Drag to reorder list")

                Text(list.displayName.uppercased())
                    .font(SlateFont.micro)
                    .tracking(0.7)
                    .foregroundStyle(theme.palette.textTertiary)

                Text("\(tasks.count)")
                    .font(SlateFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(theme.palette.textDisabled)

                Spacer()

                SlateIconButton(systemImage: "plus", help: "Add task to \(list.displayName)", size: 20) {
                    isAddingTask.toggle()
                }

                Menu {
                    Button("Delete List", role: .destructive) {
                        workspace.deleteTaskList(list)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.palette.textTertiary)
                        .frame(width: 20, height: 20)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            .contentShape(Rectangle())
            .modifier(ListReorderModifier(list: list, onDropBefore: onDropListBefore, isTargeted: $isDropTargeted))

            if isAddingTask {
                HStack(spacing: SlateSpacing.sm) {
                    SlateTextInput("Add task to \(list.displayName)…", text: $draftTitle) {
                        submitListTask()
                    }
                    SlateButton("Add", kind: .primary, isSmall: true, action: submitListTask)
                }
            }

            if tasks.isEmpty && !isAddingTask {
                Text("Empty list")
                    .font(SlateFont.caption)
                    .foregroundStyle(theme.palette.textDisabled)
                    .padding(.vertical, 4)
            } else {
                ForEach(tasks) { task in
                    TaskRowView(
                        task: task,
                        showProjectBadge: false,
                        onDropBefore: { draggedID in
                            workspace.reorderTask(draggedID, before: task.id, in: tasks)
                        }
                    )
                }
            }
        }
    }

    private func submitListTask() {
        let trimmed = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        workspace.createTask(title: trimmed, projectID: project.id, listID: list.id)
        draftTitle = ""
        isAddingTask = false
    }
}

private struct ListReorderModifier: ViewModifier {
    let list: TaskList
    let onDropBefore: ((UUID) -> Void)?
    @Binding var isTargeted: Bool

    @Environment(\.slateTheme) private var theme

    @ViewBuilder
    func body(content: Content) -> some View {
        if let onDropBefore {
            content
                .draggable(list.id.uuidString) {
                    Text("Move \(list.displayName)")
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
                          draggedID != list.id else { return false }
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
                    }
                }
        } else {
            content
        }
    }
}
