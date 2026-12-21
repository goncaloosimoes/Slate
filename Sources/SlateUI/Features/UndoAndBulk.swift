import SwiftUI
import UniformTypeIdentifiers
import SlateCore

// MARK: - Undo Toast

/// A quiet, non-blocking confirmation that a destructive action happened and
/// can still be reversed. It auto-dismisses, but never steals focus or blocks
/// the next task.
struct UndoToastView: View {
    let toast: UndoToast
    let onUndo: () -> Void
    let onDismiss: () -> Void

    @Environment(\.slateTheme) private var theme
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: SlateSpacing.md) {
            Image(systemName: "arrow.uturn.backward.circle.fill")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(theme.accent)

            Text(toast.title)
                .font(SlateFont.smallMedium)
                .foregroundStyle(theme.palette.textPrimary)
                .lineLimit(1)

            Spacer(minLength: SlateSpacing.lg)

            Button("Undo") {
                onUndo()
            }
            .buttonStyle(.plain)
            .font(SlateFont.captionMedium)
            .foregroundStyle(theme.accent)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                    .fill(theme.accentSoft)
            )
            .keyboardShortcut("z", modifiers: .command)
            .help("Undo Delete (⌘Z)")

            SlateIconButton(systemImage: "xmark", help: "Dismiss", size: 20) {
                onDismiss()
            }
        }
        .padding(.horizontal, SlateSpacing.lg)
        .frame(height: 46)
        .background(
            RoundedRectangle(cornerRadius: SlateRadius.lg, style: .continuous)
                .fill(theme.palette.raised)
                .shadow(color: .black.opacity(theme.isDark ? 0.45 : 0.12), radius: 16, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: SlateRadius.lg, style: .continuous)
                .strokeBorder(theme.palette.border, lineWidth: 1)
        )
        .frame(maxWidth: 430)
        .onHover { hovering in
            withAnimation(SlateMotion.hover) { isHovered = hovering }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(toast.title). Undo available.")
        .accessibilityAction(named: "Undo") { onUndo() }
    }
}

extension View {
    /// Attaches the shared undo toast to the bottom of the workspace. The
    /// caller owns the timer so the toast does not disappear while hovered.
    func undoToast(
        toast: UndoToast?,
        onUndo: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        overlay(alignment: .bottom) {
            if let toast {
                UndoToastView(toast: toast, onUndo: onUndo, onDismiss: onDismiss)
                    .padding(.bottom, SlateSpacing.xxl)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
}

// MARK: - Bulk Actions

/// Selection state shared by list screens that support bulk actions.
struct TaskBulkSelection {
    var ids: Set<UUID> = []
    var isActive: Bool = false

    var isEmpty: Bool { ids.isEmpty }

    mutating func toggle(_ id: UUID) {
        if ids.contains(id) {
            ids.remove(id)
        } else {
            ids.insert(id)
        }
    }

    mutating func clear() {
        ids.removeAll()
        isActive = false
    }
}

struct BulkActionBar: View {
    @Binding var selection: TaskBulkSelection
    let visibleTasks: [TaskItem]

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace

    private var selectedTasks: [TaskItem] {
        visibleTasks.filter { selection.ids.contains($0.id) }
    }

    private var allSelected: Bool {
        !visibleTasks.isEmpty && visibleTasks.allSatisfy { selection.ids.contains($0.id) }
    }

    var body: some View {
        HStack(spacing: SlateSpacing.sm) {
            Button {
                if allSelected {
                    selection.ids.removeAll()
                } else {
                    selection.ids = Set(visibleTasks.map(\.id))
                }
            } label: {
                Image(systemName: allSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 13))
                    .foregroundStyle(allSelected ? theme.accent : theme.palette.textTertiary)
            }
            .buttonStyle(.plain)
            .help(allSelected ? "Deselect all" : "Select all")
            .accessibilityLabel(allSelected ? "Deselect all tasks" : "Select all tasks")

            Text(selection.ids.isEmpty ? "Select tasks" : "\(selection.ids.count) selected")
                .font(SlateFont.captionMedium)
                .foregroundStyle(selection.ids.isEmpty ? theme.palette.textTertiary : theme.palette.textPrimary)
                .monospacedDigit()

            if !selection.ids.isEmpty {
                Divider()
                    .frame(height: 16)
                    .overlay(theme.palette.border)

                bulkButton("Complete", icon: "checkmark.circle") {
                    workspace.bulkCompleteTasks(ids: selection.ids)
                    selection.ids.removeAll()
                }

                bulkButton("Reopen", icon: "arrow.uturn.backward.circle") {
                    workspace.bulkReopenTasks(ids: selection.ids)
                    selection.ids.removeAll()
                }

                Menu {
                    Button("Inbox") {
                        workspace.bulkMoveTasks(ids: selection.ids, toProject: nil, listID: nil, isInbox: true)
                        selection.ids.removeAll()
                    }
                    if !workspace.projects.isEmpty {
                        Divider()
                        ForEach(workspace.projects) { project in
                            Button(project.displayName) {
                                workspace.bulkMoveTasks(ids: selection.ids, toProject: project.id, listID: nil, isInbox: false)
                                selection.ids.removeAll()
                            }
                        }
                    }
                } label: {
                    bulkMenuLabel("Move", icon: "arrow.right.square")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Menu {
                    ForEach(TaskPriority.allCases, id: \.self) { priority in
                        Button(priority.displayName) {
                            workspace.bulkSetPriority(ids: selection.ids, priority: priority)
                            selection.ids.removeAll()
                        }
                    }
                } label: {
                    bulkMenuLabel("Priority", icon: "flag")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Menu {
                    if workspace.tags.isEmpty {
                        Text("No tags yet")
                    } else {
                        ForEach(workspace.tags) { tag in
                            Button("Add \(tag.displayName)") {
                                workspace.bulkAddTag(ids: selection.ids, tag: tag)
                                selection.ids.removeAll()
                            }
                        }
                        if selectedTasks.contains(where: { !$0.tagIDs.isEmpty }) {
                            Divider()
                            ForEach(workspace.tags) { tag in
                                Button("Remove \(tag.displayName)") {
                                    workspace.bulkRemoveTag(ids: selection.ids, tagID: tag.id)
                                    selection.ids.removeAll()
                                }
                            }
                        }
                    }
                } label: {
                    bulkMenuLabel("Tags", icon: "tag")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                bulkButton("Delete", icon: "trash", role: .destructive) {
                    workspace.bulkDeleteTasks(ids: selection.ids)
                    selection.ids.removeAll()
                }
            }

            Spacer(minLength: 0)

            Button {
                selection.clear()
            } label: {
                Text(selection.isActive ? "Done" : "Select")
                    .font(SlateFont.captionMedium)
                    .foregroundStyle(selection.isActive ? theme.accent : theme.palette.textSecondary)
            }
            .buttonStyle(.plain)
            .help(selection.isActive ? "Finish selecting" : "Select multiple tasks")
        }
        .padding(.horizontal, SlateSpacing.md)
        .frame(height: 34)
        .background(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .fill(theme.palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .strokeBorder(selection.ids.isEmpty ? theme.palette.border : theme.selectionBorder, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }

    private func bulkButton(
        _ title: String,
        icon: String,
        role: ButtonRole? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(role: role, action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .medium))
                Text(title)
                    .font(SlateFont.captionMedium)
            }
            .foregroundStyle(role == .destructive ? theme.palette.danger : theme.palette.textSecondary)
            .padding(.horizontal, 7)
            .frame(height: 24)
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                    .fill(theme.palette.raised)
            )
        }
        .buttonStyle(.plain)
    }

    private func bulkMenuLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .medium))
            Text(title)
                .font(SlateFont.captionMedium)
        }
        .foregroundStyle(theme.palette.textSecondary)
        .padding(.horizontal, 7)
        .frame(height: 24)
        .background(
            RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                .fill(theme.palette.raised)
        )
    }
}

// MARK: - Drag & Drop

/// A drop target at the end of an ordered task list.
struct TaskDropTail: View {
    let onDrop: (UUID) -> Void
    @Environment(\.slateTheme) private var theme
    @State private var isTargeted = false

    var body: some View {
        RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
            .fill(isTargeted ? theme.accentSoft : .clear)
            .frame(height: 14)
            .overlay(
                RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                    .strokeBorder(isTargeted ? theme.selectionBorder : .clear, lineWidth: 1)
            )
            .dropDestination(for: String.self) { items, _ in
                guard let raw = items.first, let id = UUID(uuidString: raw) else { return false }
                onDrop(id)
                return true
            } isTargeted: { targeted in
                withAnimation(SlateMotion.hover) { isTargeted = targeted }
            }
            .accessibilityHidden(true)
    }
}

/// Applies task drag and drop to a row without making the row itself a button.
struct TaskDragModifier: ViewModifier {
    let taskID: UUID
    let onDropBefore: ((UUID) -> Void)?
    let isDraggable: Bool
    let theme: SlateTheme
    @State private var isTargeted = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if let onDropBefore {
            content
                .draggable(taskID.uuidString) {
                    Text("Move task")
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
                          draggedID != taskID else { return false }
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
        } else if isDraggable {
            content
                .draggable(taskID.uuidString) {
                    Text("Move task")
                        .font(SlateFont.smallMedium)
                        .foregroundStyle(theme.palette.textPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: SlateRadius.sm)
                                .fill(theme.palette.raised)
                        )
                }
        } else {
            content
        }
    }
}
