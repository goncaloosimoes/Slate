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
    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation

    @State private var scope: NoteScope = .all
    @State private var searchText: String = ""
    @State private var isCreatingFolder = false
    @State private var newFolderName = ""
    @State private var newFolderParentID: UUID? = nil
    @AppStorage(PreferenceKeys.notesFolderWidth) private var folderWidth: Double = 170
    @AppStorage(PreferenceKeys.notesListWidth) private var listWidth: Double = 220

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
            subtitle: "Plain text notes, kept close to your work.",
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
                    message: "Notes and folders will live here, with plain text you can always read and edit.",
                    actionTitle: "Create First Note"
                ) {
                    createNoteInCurrentScope()
                }
            } else {
                HStack(spacing: 0) {
                    folderRail
                        .frame(width: CGFloat(folderWidth))

                    SlatePanelResizer(
                        width: Binding(
                            get: { CGFloat(folderWidth) },
                            set: { folderWidth = Double($0) }
                        ),
                        range: 140...280,
                        direction: .trailing
                    )

                    noteListPane
                        .frame(width: CGFloat(listWidth))

                    SlatePanelResizer(
                        width: Binding(
                            get: { CGFloat(listWidth) },
                            set: { listWidth = Double($0) }
                        ),
                        range: 180...360,
                        direction: .trailing
                    )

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
                        Text("Folders")
                            .font(SlateFont.micro)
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
                    .font(.system(size: 12, weight: .medium))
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
            SlateSearchField("Search notes…", text: $searchText, showsShortcut: false)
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
            NoteEditorView(note: note)
        } else {
            EmptyStateView(
                systemImage: "square.and.pencil",
                title: "Select or create a note",
                message: "Pick a note from the list or start writing a new plain text note.",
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
                                .font(.system(size: 12))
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
                            .font(.system(size: 12))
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

// MARK: - Plain Text Editor

private struct NoteEditorView: View {
    let note: Note

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation
    @AppStorage(PreferenceKeys.confirmDeletions) private var confirmDeletions: Bool = true
    @AppStorage(PreferenceKeys.noteFontFamily) private var noteFontFamilyRaw: String = NoteFontFamily.system.rawValue
    @AppStorage(PreferenceKeys.noteFontSize) private var noteFontSize: Double = 13
    @AppStorage(PreferenceKeys.noteLineSpacing) private var noteLineSpacingRaw: String = NoteLineSpacing.comfortable.rawValue

    @State private var titleDraft: String = ""
    @State private var bodyDraft: String = ""
    @State private var showDeleteConfirm = false
    @State private var autosaveTask: Task<Void, Never>?
    @State private var isSyncingDrafts = false
    @State private var codeInsertion: CodeInsertionRequest?

    private var noteFontFamily: NoteFontFamily {
        NoteFontFamily(rawValue: noteFontFamilyRaw) ?? .system
    }

    private var noteLineSpacing: NoteLineSpacing {
        NoteLineSpacing(rawValue: noteLineSpacingRaw) ?? .comfortable
    }

    /// Shared leading/trailing margin for the toolbar, title, body and metadata
    /// so every line in the editor starts on the same vertical edge.
    private let contentInset = SlateSpacing.xxl

    var body: some View {
        VStack(spacing: 0) {
            editorToolbar
            Rectangle().fill(theme.palette.border).frame(height: 1)

            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .leading) {
                    if titleDraft.isEmpty {
                        Text("Untitled Note")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(theme.palette.textPrimary)
                    }

                    TextField("", text: $titleDraft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(theme.palette.textPrimary)
                        .onSubmit {
                            flushPendingSave(for: note.id)
                        }
                }
                    .padding(.horizontal, contentInset)
                    .padding(.top, SlateSpacing.xl)
                    .padding(.bottom, SlateSpacing.md)
                    .onChange(of: titleDraft) { _, _ in
                        scheduleAutosave(for: note.id)
                    }

                plainTextEditor
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            bottomMetadataBar
        }
        .onAppear { syncDrafts() }
        .onDisappear { flushPendingSave(for: note.id) }
        .onChange(of: note.id) { oldID, _ in
            flushPendingSave(for: oldID)
            syncDrafts()
        }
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
            Text("You can undo this immediately with ⌘Z.")
        }
    }

    private func syncDrafts() {
        autosaveTask?.cancel()
        autosaveTask = nil
        isSyncingDrafts = true
        titleDraft = note.title
        bodyDraft = note.bodyMarkdown
        isSyncingDrafts = false
    }

    private func scheduleAutosave(for noteID: UUID) {
        guard !isSyncingDrafts else { return }
        autosaveTask?.cancel()
        autosaveTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            commitDrafts(for: noteID)
        }
    }

    private func flushPendingSave(for noteID: UUID) {
        autosaveTask?.cancel()
        autosaveTask = nil
        commitDrafts(for: noteID)
    }

    private func commitDrafts(for noteID: UUID) {
        guard var current = workspace.findNote(id: noteID) else { return }
        if titleDraft != current.title || bodyDraft != current.bodyMarkdown {
            current.title = titleDraft
            current.bodyMarkdown = bodyDraft
            workspace.updateNote(current)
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

            Menu {
                ForEach(CodeLanguage.allCases) { language in
                    Button(language.displayName) {
                        insertCodeBlock(language.fenceTag)
                    }
                }
            } label: {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.palette.textSecondary)
                    .frame(width: 26, height: 26)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Insert Code Block")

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
                    .font(.system(size: 12, weight: .medium))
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
        .padding(.horizontal, contentInset - 6)
        .padding(.vertical, SlateSpacing.sm)
    }

    private func toolbarPill(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 12))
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

    private var plainTextEditor: some View {
        ZStack(alignment: .topLeading) {
            NoteTextEditor(
                text: $bodyDraft,
                fontFamily: noteFontFamily,
                fontSize: CGFloat(noteFontSize),
                lineSpacing: noteLineSpacing,
                theme: theme,
                insertionRequest: codeInsertion
            )
            .padding(.horizontal, contentInset)
            .padding(.top, 1)
            .padding(.bottom, SlateSpacing.lg)
            .onChange(of: bodyDraft) { _, _ in
                scheduleAutosave(for: note.id)
            }

            if bodyDraft.isEmpty {
                Text("Start writing a note…")
                    .font(Font(noteFontFamily.nsFont(size: CGFloat(noteFontSize))))
                    .foregroundStyle(theme.palette.textDisabled)
                    .padding(.horizontal, contentInset)
                    .allowsHitTesting(false)
            }
        }
    }

    private func insertCodeBlock(_ language: String) {
        codeInsertion = CodeInsertionRequest(language: language)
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
                    .padding(.horizontal, contentInset)
                    .padding(.vertical, SlateSpacing.sm)
                }
                .scrollIndicators(.hidden)
            }

            Rectangle().fill(theme.palette.border).frame(height: 1)
            HStack {
                let liveWords = bodyDraft.split { $0.isWhitespace || $0.isNewline }.count
                Text("\(liveWords) words · \(bodyDraft.count) characters")
                    .font(SlateFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(theme.palette.textTertiary)
                Spacer()
                Text("Saved \(note.updatedAt.formatted(.relative(presentation: .named)))")
                    .font(SlateFont.caption)
                    .foregroundStyle(theme.palette.textDisabled)
            }
            .padding(.horizontal, contentInset)
            .padding(.vertical, 8)
            .background(theme.palette.sidebar.opacity(0.4))
        }
    }

    private func deleteSelf() {
        autosaveTask?.cancel()
        autosaveTask = nil
        navigation.selectedNoteID = nil
        workspace.deleteNote(note)
    }
}
