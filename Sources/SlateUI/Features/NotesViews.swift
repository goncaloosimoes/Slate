import AppKit
import SwiftUI
import SlateCore

struct NotesView: View {
    enum NoteScope: Hashable {
        case all
        case favorites
        case inbox
        case unfiled
        case folder(UUID)
    }

    enum EditorMode: String, CaseIterable, Identifiable {
        case edit = "Edit"
        case split = "Split"
        case preview = "Preview"
        var id: String { rawValue }
    }

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation

    @State private var scope: NoteScope = .all
    @State private var searchText: String = ""
    @State private var editorMode: EditorMode = .split
    @State private var isCreatingFolder = false
    @State private var newFolderName = ""
    @State private var newFolderParentID: UUID? = nil

    private var filteredNotes: [Note] {
        let scoped: [Note] = switch scope {
        case .all:
            workspace.notes
        case .favorites:
            workspace.favoriteNotes
        case .inbox:
            workspace.inboxNotes
        case .unfiled:
            workspace.unfiledNotes
        case let .folder(folderID):
            workspace.notes(inFolder: folderID)
        }

        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return scoped }
        return scoped.filter {
            $0.displayTitle.localizedCaseInsensitiveContains(query)
                || $0.bodyMarkdown.localizedCaseInsensitiveContains(query)
        }
    }

    private var activeNote: Note? {
        if let selectedID = navigation.selectedNoteID,
           let found = workspace.findNote(id: selectedID) {
            return found
        }
        return filteredNotes.first
    }

    var body: some View {
        WorkspacePage(
            title: "Notes",
            subtitle: "Markdown notes, kept close to your work.",
            trailing: {
                HStack(spacing: SlateSpacing.sm) {
                    SlateButton("New Folder", systemImage: "folder.badge.plus", kind: .secondary, isSmall: true) {
                        newFolderParentID = nil
                        isCreatingFolder.toggle()
                    }
                    SlateButton("New Note", systemImage: "square.and.pencil", kind: .primary, isSmall: true) {
                        createNoteInCurrentScope()
                    }
                }
            }
        ) {
            if workspace.notes.isEmpty && workspace.folders.isEmpty && !isCreatingFolder {
                EmptyStateView(
                    systemImage: "note.text",
                    title: "No notes yet",
                    message: "Notes and folders will live here, with plain Markdown you can always read and edit.",
                    actionTitle: "Create First Note"
                ) {
                    createNoteInCurrentScope()
                }
            } else {
                HStack(spacing: 0) {
                    folderRail
                        .frame(width: 170)

                    Rectangle().fill(theme.palette.border).frame(width: 1)

                    noteListPane
                        .frame(width: 220)

                    Rectangle().fill(theme.palette.border).frame(width: 1)

                    editorPane
                        .frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .onAppear {
            if navigation.selectedNoteID == nil, let first = workspace.notes.first {
                navigation.selectedNoteID = first.id
            }
        }
        .onChange(of: scope) { _, _ in
            if let currentID = navigation.selectedNoteID,
               !filteredNotes.contains(where: { $0.id == currentID }) {
                navigation.selectedNoteID = filteredNotes.first?.id
            }
        }
    }

    // MARK: - Folder Rail

    private var folderRail: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 2) {
                    scopeRow(title: "All Notes", icon: "note.text", count: workspace.notes.count, target: .all)
                    scopeRow(title: "Favorites", icon: "star", count: workspace.favoriteNotes.count, target: .favorites)
                    scopeRow(title: "Inbox", icon: "tray", count: workspace.inboxNotes.count, target: .inbox)
                    scopeRow(title: "Unfiled", icon: "doc", count: workspace.unfiledNotes.count, target: .unfiled)

                    HStack {
                        Text("FOLDERS")
                            .font(SlateFont.micro)
                            .tracking(0.7)
                            .foregroundStyle(theme.palette.textTertiary)
                        Spacer()
                        SlateIconButton(systemImage: "plus", help: "New Folder", size: 18) {
                            newFolderParentID = nil
                            isCreatingFolder.toggle()
                        }
                    }
                    .padding(.horizontal, SlateSpacing.md)
                    .padding(.top, SlateSpacing.xl)
                    .padding(.bottom, SlateSpacing.xs)

                    if isCreatingFolder {
                        VStack(spacing: SlateSpacing.xs) {
                            SlateTextInput("Folder name…", text: $newFolderName) {
                                submitNewFolder()
                            }
                            HStack(spacing: SlateSpacing.xs) {
                                SlateButton("Add", kind: .primary, isSmall: true, action: submitNewFolder)
                                SlateButton("Cancel", kind: .quiet, isSmall: true) {
                                    isCreatingFolder = false
                                    newFolderName = ""
                                }
                            }
                        }
                        .padding(.horizontal, SlateSpacing.xs)
                        .padding(.bottom, SlateSpacing.sm)
                    }

                    if workspace.folderTrees.isEmpty && !isCreatingFolder {
                        Text("No folders yet")
                            .font(SlateFont.caption)
                            .foregroundStyle(theme.palette.textDisabled)
                            .padding(.horizontal, SlateSpacing.md)
                            .padding(.vertical, 4)
                    } else {
                        ForEach(workspace.folderTrees) { tree in
                            FolderTreeRow(
                                tree: tree,
                                depth: 0,
                                selectedScope: $scope,
                                onNewSubfolder: { parentID in
                                    newFolderParentID = parentID
                                    isCreatingFolder = true
                                }
                            )
                        }
                    }
                }
                .padding(SlateSpacing.md)
            }
            .scrollIndicators(.hidden)
        }
        .background(theme.palette.sidebar.opacity(0.6))
    }

    private func scopeRow(title: String, icon: String, count: Int, target: NoteScope) -> some View {
        let isSelected = scope == target
        return Button {
            scope = target
            if let first = filteredNotes.first {
                navigation.selectedNoteID = first.id
            }
        } label: {
            HStack(spacing: SlateSpacing.sm) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(isSelected ? theme.accent : theme.palette.textTertiary)
                    .frame(width: 15)
                Text(title)
                    .font(SlateFont.smallMedium)
                    .foregroundStyle(isSelected ? theme.palette.textPrimary : theme.palette.textSecondary)
                Spacer()
                if count > 0 {
                    Text("\(count)")
                        .font(SlateFont.caption)
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? theme.accent : theme.palette.textDisabled)
                }
            }
            .padding(.horizontal, SlateSpacing.md)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                    .fill(isSelected ? theme.accentSoft : .clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: SlateRadius.sm))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Note List Pane

    private var noteListPane: some View {
        VStack(spacing: 0) {
            SlateSearchField("Search notes…", text: $searchText)
                .padding(SlateSpacing.md)

            Rectangle().fill(theme.palette.border).frame(height: 1)

            if filteredNotes.isEmpty {
                VStack(spacing: SlateSpacing.md) {
                    Spacer()
                    Image(systemName: "note.text")
                        .font(.system(size: 20))
                        .foregroundStyle(theme.palette.textDisabled)
                    Text("No notes here")
                        .font(SlateFont.smallMedium)
                        .foregroundStyle(theme.palette.textSecondary)
                    SlateButton("New Note", kind: .secondary, isSmall: true) {
                        createNoteInCurrentScope()
                    }
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                ScrollView(.vertical) {
                    LazyVStack(spacing: 4) {
                        ForEach(filteredNotes) { note in
                            NoteListRow(
                                note: note,
                                isSelected: activeNote?.id == note.id
                            ) {
                                navigation.selectedNoteID = note.id
                            }
                        }
                    }
                    .padding(SlateSpacing.sm)
                }
                .scrollIndicators(.hidden)
            }
        }
        .background(theme.palette.background)
    }

    // MARK: - Editor Pane

    @ViewBuilder
    private var editorPane: some View {
        if let note = activeNote {
            NoteEditorView(note: note, editorMode: $editorMode)
        } else {
            EmptyStateView(
                systemImage: "square.and.pencil",
                title: "Select or create a note",
                message: "Pick a note from the list or start writing a new Markdown document.",
                actionTitle: "New Note"
            ) {
                createNoteInCurrentScope()
            }
        }
    }

    private func createNoteInCurrentScope() {
        let folderID: UUID? = if case let .folder(id) = scope { id } else { nil }
        let isInbox = scope == .inbox
        let isFavorite = scope == .favorites
        if let created = workspace.createNote(
            title: "",
            bodyMarkdown: "",
            folderID: folderID,
            isFavorite: isFavorite,
            isInbox: isInbox
        ) {
            navigation.selectedNoteID = created.id
        }
    }

    private func submitNewFolder() {
        let trimmed = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let folder = workspace.createFolder(name: trimmed, parentID: newFolderParentID) {
            scope = .folder(folder.id)
        }
        newFolderName = ""
        newFolderParentID = nil
        isCreatingFolder = false
    }
}

// MARK: - Folder Tree Row

private struct FolderTreeRow: View {
    let tree: NoteFolderTree
    let depth: Int
    @Binding var selectedScope: NotesView.NoteScope
    let onNewSubfolder: (UUID) -> Void

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @AppStorage(PreferenceKeys.confirmDeletions) private var confirmDeletions: Bool = true
    @State private var isExpanded = true
    @State private var isRenaming = false
    @State private var renameDraft = ""
    @State private var showDeleteConfirm = false

    private var isSelected: Bool { selectedScope == .folder(tree.folder.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if isRenaming {
                HStack(spacing: 4) {
                    TextField("Folder name", text: $renameDraft)
                        .textFieldStyle(.plain)
                        .font(SlateFont.small)
                        .padding(.horizontal, 6)
                        .frame(height: 24)
                        .background(RoundedRectangle(cornerRadius: SlateRadius.xs).fill(theme.palette.surface))
                        .onSubmit { commitRename() }
                    Button("OK") { commitRename() }
                        .buttonStyle(.plain)
                        .font(SlateFont.captionMedium)
                        .foregroundStyle(theme.accent)
                }
                .padding(.leading, CGFloat(depth) * 12 + 8)
            } else {
                HStack(spacing: 4) {
                    if !tree.children.isEmpty {
                        Button {
                            withAnimation(SlateMotion.content) { isExpanded.toggle() }
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(theme.palette.textTertiary)
                                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                                .frame(width: 14, height: 24)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Spacer().frame(width: 14)
                    }

                    Button {
                        selectedScope = .folder(tree.folder.id)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "folder")
                                .font(.system(size: 11.5))
                                .foregroundStyle(isSelected ? theme.accent : theme.palette.textTertiary)
                            Text(tree.folder.displayName)
                                .font(SlateFont.small)
                                .foregroundStyle(isSelected ? theme.palette.textPrimary : theme.palette.textSecondary)
                                .lineLimit(1)
                            Spacer()
                            if tree.noteCount > 0 {
                                Text("\(tree.noteCount)")
                                    .font(SlateFont.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(isSelected ? theme.accent : theme.palette.textDisabled)
                            }
                        }
                        .frame(height: 26)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.leading, CGFloat(depth) * 12)
                .padding(.trailing, SlateSpacing.sm)
                .background(
                    RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                        .fill(isSelected ? theme.accentSoft : .clear)
                )
                .contextMenu {
                    Button("New Subfolder") { onNewSubfolder(tree.folder.id) }
                    Button("Rename") {
                        renameDraft = tree.folder.name
                        isRenaming = true
                    }
                    Divider()
                    Button("Delete Folder", role: .destructive) {
                        if confirmDeletions {
                            showDeleteConfirm = true
                        } else {
                            deleteSelf()
                        }
                    }
                }
            }

            if isExpanded {
                ForEach(tree.children) { child in
                    FolderTreeRow(
                        tree: child,
                        depth: depth + 1,
                        selectedScope: $selectedScope,
                        onNewSubfolder: onNewSubfolder
                    )
                }
            }
        }
        .confirmationDialog(
            "Delete folder \"\(tree.folder.displayName)\"?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete Folder", role: .destructive, action: deleteSelf)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Notes inside this folder will be preserved and moved to Unfiled.")
        }
    }

    private func commitRename() {
        let trimmed = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            workspace.renameFolder(tree.folder, name: trimmed)
        }
        isRenaming = false
    }

    private func deleteSelf() {
        if isSelected { selectedScope = .all }
        workspace.deleteFolder(tree.folder)
    }
}

// MARK: - Note List Row

private struct NoteListRow: View {
    let note: Note
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.slateTheme) private var theme
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: SlateSpacing.xs) {
                    if note.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(theme.palette.warning)
                    }
                    Text(note.displayTitle)
                        .font(SlateFont.bodyMedium)
                        .foregroundStyle(theme.palette.textPrimary)
                        .lineLimit(1)
                    Spacer()
                }

                if !note.excerpt.isEmpty {
                    Text(note.excerpt)
                        .font(SlateFont.caption)
                        .foregroundStyle(theme.palette.textSecondary)
                        .lineLimit(2)
                }

                HStack(spacing: SlateSpacing.sm) {
                    Text(note.updatedAt.formatted(.relative(presentation: .named)))
                        .font(SlateFont.micro)
                        .foregroundStyle(theme.palette.textDisabled)

                    if !note.taskIDs.isEmpty {
                        Label("\(note.taskIDs.count)", systemImage: "checklist")
                            .font(SlateFont.micro)
                            .foregroundStyle(theme.palette.textTertiary)
                    }

                    if !note.attachmentIDs.isEmpty {
                        Label("\(note.attachmentIDs.count)", systemImage: "paperclip")
                            .font(SlateFont.micro)
                            .foregroundStyle(theme.palette.textTertiary)
                    }
                }
            }
            .padding(.horizontal, SlateSpacing.md)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                    .fill(isSelected ? theme.accentSoft : (isHovered ? theme.palette.hover : .clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                    .strokeBorder(isSelected ? theme.selectionBorder : .clear, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: SlateRadius.sm))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(SlateMotion.hover) { isHovered = hovering }
        }
    }
}

// MARK: - Note Markdown Editor & Preview

private struct NoteEditorView: View {
    let note: Note
    @Binding var editorMode: NotesView.EditorMode

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation
    @AppStorage(PreferenceKeys.confirmDeletions) private var confirmDeletions: Bool = true

    @State private var titleDraft: String = ""
    @State private var bodyDraft: String = ""
    @State private var showDeleteConfirm = false

    var body: some View {
        VStack(spacing: 0) {
            editorToolbar
            Rectangle().fill(theme.palette.border).frame(height: 1)

            VStack(alignment: .leading, spacing: 0) {
                TextField("Untitled Note", text: $titleDraft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(theme.palette.textPrimary)
                    .padding(.horizontal, SlateSpacing.xxl)
                    .padding(.top, SlateSpacing.xl)
                    .padding(.bottom, SlateSpacing.md)
                    .onChange(of: titleDraft) { _, newValue in
                        if newValue != note.title {
                            var updated = note
                            updated.title = newValue
                            workspace.updateNote(updated)
                        }
                    }

                Group {
                    switch editorMode {
                    case .edit:
                        markdownTextEditor
                    case .preview:
                        MarkdownPreviewView(markdown: bodyDraft) { updatedMarkdown in
                            bodyDraft = updatedMarkdown
                            saveBody(updatedMarkdown)
                        }
                    case .split:
                        HSplitView {
                            markdownTextEditor
                                .frame(minWidth: 160, maxWidth: .infinity, maxHeight: .infinity)
                            MarkdownPreviewView(markdown: bodyDraft) { updatedMarkdown in
                                bodyDraft = updatedMarkdown
                                saveBody(updatedMarkdown)
                            }
                            .frame(minWidth: 160, maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            bottomMetadataBar
        }
        .onAppear { syncDrafts() }
        .onChange(of: note.id) { _, _ in syncDrafts() }
        .confirmationDialog(
            "Delete \"\(note.displayTitle)\"?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete Note", role: .destructive) {
                deleteSelf()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This note and its attachments will be permanently removed.")
        }
    }

    private func syncDrafts() {
        titleDraft = note.title
        bodyDraft = note.bodyMarkdown
    }

    private func saveBody(_ text: String) {
        if text != note.bodyMarkdown {
            var updated = note
            updated.bodyMarkdown = text
            workspace.updateNote(updated)
        }
    }

    private var editorToolbar: some View {
        HStack(spacing: SlateSpacing.sm) {
            SlateIconButton(
                systemImage: note.isFavorite ? "star.fill" : "star",
                help: note.isFavorite ? "Remove from Favorites" : "Favorite Note",
                size: 26,
                isActive: note.isFavorite
            ) {
                workspace.toggleNoteFavorite(note)
            }

            Menu {
                Button("Unfiled") {
                    workspace.moveNote(note, toFolder: nil, projectID: note.projectID, isInbox: false)
                }
                Button("Inbox") {
                    workspace.moveNote(note, toFolder: nil, projectID: note.projectID, isInbox: true)
                }
                if !workspace.folders.isEmpty {
                    Divider()
                    ForEach(workspace.folders) { folder in
                        Button(folder.displayName) {
                            workspace.moveNote(note, toFolder: folder.id, projectID: note.projectID, isInbox: false)
                        }
                    }
                }
            } label: {
                let folderTitle = note.folderID.flatMap { workspace.findFolder(id: $0)?.displayName }
                    ?? (note.isInbox ? "Inbox" : "Unfiled")
                toolbarPill(icon: "folder", text: folderTitle)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Menu {
                Button("No Project") {
                    workspace.moveNote(note, toFolder: note.folderID, projectID: nil, isInbox: note.isInbox)
                }
                if !workspace.projects.isEmpty {
                    Divider()
                    ForEach(workspace.projects) { project in
                        Button(project.displayName) {
                            workspace.moveNote(note, toFolder: note.folderID, projectID: project.id, isInbox: false)
                        }
                    }
                }
            } label: {
                let projectTitle = note.projectID.flatMap { workspace.findProject(id: $0)?.displayName } ?? "Project"
                toolbarPill(icon: "square.stack.3d.up", text: projectTitle)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Spacer(minLength: SlateSpacing.xs)

            Picker("Mode", selection: $editorMode) {
                ForEach(NotesView.EditorMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 156)

            Menu {
                Button("Create Linked Task") {
                    if let task = workspace.createTask(
                        title: note.displayTitle,
                        projectID: note.projectID
                    ) {
                        workspace.linkNote(note.id, toTask: task.id)
                    }
                }
                if !workspace.tasks.isEmpty {
                    Divider()
                    ForEach(workspace.tasks.prefix(20)) { task in
                        let linked = note.taskIDs.contains(task.id)
                        Button(linked ? "✓ \(task.displayTitle)" : task.displayTitle) {
                            if linked {
                                workspace.unlinkNote(note.id, fromTask: task.id)
                            } else {
                                workspace.linkNote(note.id, toTask: task.id)
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: "checklist")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(theme.palette.textSecondary)
                    .frame(width: 26, height: 26)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Link Task")

            SlateIconButton(systemImage: "paperclip", help: "Attach File", size: 26) {
                pickAttachmentFile { url in
                    workspace.importAttachment(from: url, noteID: note.id)
                }
            }

            SlateIconButton(systemImage: "trash", help: "Delete Note", size: 26) {
                if confirmDeletions {
                    showDeleteConfirm = true
                } else {
                    deleteSelf()
                }
            }
        }
        .padding(.horizontal, SlateSpacing.lg)
        .padding(.vertical, SlateSpacing.sm)
    }

    private func toolbarPill(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 11))
            Text(text)
                .font(SlateFont.captionMedium)
                .lineLimit(1)
        }
        .foregroundStyle(theme.palette.textSecondary)
        .padding(.horizontal, 8)
        .frame(height: 24)
        .background(RoundedRectangle(cornerRadius: SlateRadius.xs).fill(theme.palette.raised))
        .overlay(RoundedRectangle(cornerRadius: SlateRadius.xs).strokeBorder(theme.palette.border, lineWidth: 1))
    }

    private var markdownTextEditor: some View {
        ZStack(alignment: .topLeading) {
            if bodyDraft.isEmpty {
                Text("Start writing in Markdown…\n\nTip: Use # for headings, - [ ] for checklists, and **bold** for emphasis.")
                    .font(SlateFont.mono)
                    .foregroundStyle(theme.palette.textDisabled)
                    .padding(.horizontal, SlateSpacing.xxl + 5)
                    .padding(.top, 8)
            }
            TextEditor(text: $bodyDraft)
                .font(SlateFont.mono)
                .foregroundStyle(theme.palette.textPrimary)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, SlateSpacing.xxl)
                .padding(.bottom, SlateSpacing.lg)
                .onChange(of: bodyDraft) { _, newValue in
                    saveBody(newValue)
                }
        }
    }

    @ViewBuilder
    private var bottomMetadataBar: some View {
        let linkedTasks = workspace.linkedTasks(for: note)
        let noteAttachments = workspace.attachments(forNote: note.id)

        VStack(spacing: 0) {
            if !linkedTasks.isEmpty || !noteAttachments.isEmpty {
                Rectangle().fill(theme.palette.border).frame(height: 1)
                ScrollView(.horizontal) {
                    HStack(spacing: SlateSpacing.sm) {
                        ForEach(linkedTasks) { task in
                            Button {
                                if let projectID = task.projectID {
                                    navigation.select(.project(projectID))
                                } else if task.isInbox {
                                    navigation.select(.inbox)
                                } else {
                                    navigation.select(.allTasks)
                                }
                                navigation.openTask(task.id)
                            } label: {
                                HStack(spacing: 4) {
                                    StatusIndicator(status: task.status)
                                    Text(task.displayTitle)
                                        .font(SlateFont.captionMedium)
                                        .foregroundStyle(theme.palette.textPrimary)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 8)
                                .frame(height: 24)
                                .background(RoundedRectangle(cornerRadius: SlateRadius.xs).fill(theme.palette.surface))
                                .overlay(RoundedRectangle(cornerRadius: SlateRadius.xs).strokeBorder(theme.palette.border, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }

                        ForEach(noteAttachments) { attachment in
                            HStack(spacing: 4) {
                                Image(systemName: "paperclip")
                                    .font(.system(size: 10))
                                    .foregroundStyle(theme.accent)
                                Text(attachment.displayName)
                                    .font(SlateFont.captionMedium)
                                    .foregroundStyle(theme.palette.textPrimary)
                                    .lineLimit(1)
                                Button {
                                    workspace.deleteAttachment(attachment)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundStyle(theme.palette.textTertiary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8)
                            .frame(height: 24)
                            .background(RoundedRectangle(cornerRadius: SlateRadius.xs).fill(theme.palette.surface))
                            .overlay(RoundedRectangle(cornerRadius: SlateRadius.xs).strokeBorder(theme.palette.border, lineWidth: 1))
                            .onTapGesture {
                                if let url = workspace.attachmentURL(for: attachment) {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, SlateSpacing.xl)
                    .padding(.vertical, SlateSpacing.sm)
                }
                .scrollIndicators(.hidden)
            }

            Rectangle().fill(theme.palette.border).frame(height: 1)
            HStack {
                Text("\(note.wordCount) words · \(bodyDraft.count) characters")
                    .font(SlateFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(theme.palette.textTertiary)
                Spacer()
                Text("Saved \(note.updatedAt.formatted(.relative(presentation: .named)))")
                    .font(SlateFont.caption)
                    .foregroundStyle(theme.palette.textDisabled)
            }
            .padding(.horizontal, SlateSpacing.xl)
            .padding(.vertical, 8)
            .background(theme.palette.sidebar.opacity(0.4))
        }
    }

    private func deleteSelf() {
        navigation.selectedNoteID = nil
        workspace.deleteNote(note)
    }
}

// MARK: - Markdown Preview

private struct MarkdownPreviewView: View {
    let markdown: String
    let onUpdateMarkdown: (String) -> Void

    @Environment(\.slateTheme) private var theme

    private struct LineItem: Identifiable {
        let id: Int
        let raw: String
    }

    private var lines: [LineItem] {
        markdown.components(separatedBy: .newlines).enumerated().map { LineItem(id: $0.offset, raw: $0.element) }
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 6) {
                if markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("Nothing to preview yet.")
                        .font(SlateFont.small)
                        .foregroundStyle(theme.palette.textDisabled)
                } else {
                    ForEach(lines) { item in
                        renderLine(item.raw, index: item.id)
                    }
                }
            }
            .padding(.horizontal, SlateSpacing.xxl)
            .padding(.bottom, SlateSpacing.xxl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private func renderLine(_ line: String, index: Int) -> some View {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            Spacer().frame(height: 6)
        } else if trimmed.hasPrefix("### ") {
            inlineMarkdown(String(trimmed.dropFirst(4)))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(theme.palette.textPrimary)
                .padding(.top, 6)
        } else if trimmed.hasPrefix("## ") {
            inlineMarkdown(String(trimmed.dropFirst(3)))
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(theme.palette.textPrimary)
                .padding(.top, 8)
        } else if trimmed.hasPrefix("# ") {
            inlineMarkdown(String(trimmed.dropFirst(2)))
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(theme.palette.textPrimary)
                .padding(.top, 10)
        } else if trimmed.hasPrefix("- [ ] ") || trimmed.hasPrefix("- [x] ") || trimmed.hasPrefix("- [X] ") {
            let isChecked = trimmed.hasPrefix("- [x] ") || trimmed.hasPrefix("- [X] ")
            let text = String(trimmed.dropFirst(6))
            Button {
                toggleChecklistLine(at: index, currentlyChecked: isChecked)
            } label: {
                HStack(alignment: .top, spacing: SlateSpacing.sm) {
                    Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                        .font(.system(size: 13))
                        .foregroundStyle(isChecked ? theme.palette.success : theme.palette.textTertiary)
                        .padding(.top, 2)
                    inlineMarkdown(text)
                        .font(SlateFont.body)
                        .foregroundStyle(isChecked ? theme.palette.textTertiary : theme.palette.textPrimary)
                        .strikethrough(isChecked)
                }
            }
            .buttonStyle(.plain)
        } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
            HStack(alignment: .top, spacing: SlateSpacing.sm) {
                Text("•")
                    .font(SlateFont.body)
                    .foregroundStyle(theme.accent)
                inlineMarkdown(String(trimmed.dropFirst(2)))
                    .font(SlateFont.body)
                    .foregroundStyle(theme.palette.textPrimary)
            }
        } else if trimmed.hasPrefix("> ") {
            HStack(spacing: SlateSpacing.md) {
                Rectangle()
                    .fill(theme.accent.opacity(0.6))
                    .frame(width: 3)
                inlineMarkdown(String(trimmed.dropFirst(2)))
                    .font(SlateFont.body)
                    .foregroundStyle(theme.palette.textSecondary)
            }
            .padding(.vertical, 2)
        } else if trimmed.hasPrefix("---") || trimmed.hasPrefix("***") {
            Rectangle()
                .fill(theme.palette.border)
                .frame(height: 1)
                .padding(.vertical, 6)
        } else if trimmed.hasPrefix("```") {
            EmptyView()
        } else {
            inlineMarkdown(line)
                .font(SlateFont.body)
                .foregroundStyle(theme.palette.textPrimary)
                .lineSpacing(3)
        }
    }

    private func inlineMarkdown(_ text: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: text,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attributed)
        }
        return Text(text)
    }

    private func toggleChecklistLine(at index: Int, currentlyChecked: Bool) {
        var allLines = markdown.components(separatedBy: .newlines)
        guard allLines.indices.contains(index) else { return }
        if currentlyChecked {
            allLines[index] = allLines[index]
                .replacingOccurrences(of: "- [x] ", with: "- [ ] ")
                .replacingOccurrences(of: "- [X] ", with: "- [ ] ")
        } else {
            allLines[index] = allLines[index]
                .replacingOccurrences(of: "- [ ] ", with: "- [x] ")
        }
        onUpdateMarkdown(allLines.joined(separator: "\n"))
    }
}
