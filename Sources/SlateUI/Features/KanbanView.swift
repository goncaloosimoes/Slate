import SwiftUI
import SlateCore

struct KanbanBoardView: View {
    let tasks: [TaskItem]
    let onMove: (UUID, TaskStatus, UUID?) -> Void

    var body: some View {
        GeometryReader { proxy in
            let boardWidth = proxy.size.width - (SlateLayout.pageHorizontal * 2)
            let columnWidth = max(260, (boardWidth - (SlateSpacing.lg * 2)) / 3)

            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: SlateSpacing.lg) {
                    ForEach(TaskStatus.allCases, id: \.self) { status in
                        KanbanColumn(
                            status: status,
                            tasks: tasksFor(status),
                            onMove: onMove
                        )
                        .frame(width: columnWidth)
                    }
                }
                .padding(.horizontal, SlateLayout.pageHorizontal)
                .padding(.top, SlateSpacing.sm)
                .padding(.bottom, SlateSpacing.xxxl)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func tasksFor(_ status: TaskStatus) -> [TaskItem] {
        tasks
            .filter { $0.status == status }
            .sorted { lhs, rhs in
                if lhs.sortOrder != rhs.sortOrder {
                    return lhs.sortOrder < rhs.sortOrder
                }
                if lhs.priority != rhs.priority {
                    return lhs.priority > rhs.priority
                }
                return lhs.updatedAt > rhs.updatedAt
            }
    }

}

private struct KanbanColumn: View {
    let status: TaskStatus
    let tasks: [TaskItem]
    let onMove: (UUID, TaskStatus, UUID?) -> Void

    @Environment(\.slateTheme) private var theme
    @State private var isDropTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: SlateSpacing.md) {
            HStack(spacing: SlateSpacing.sm) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)
                Text(status.displayName)
                    .font(SlateFont.bodyMedium)
                    .foregroundStyle(theme.palette.textPrimary)
                Spacer()
                Text("\(tasks.count)")
                    .font(SlateFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(theme.palette.textTertiary)
            }
            .padding(.horizontal, SlateSpacing.sm)

            ScrollView(.vertical) {
                LazyVStack(spacing: SlateSpacing.sm) {
                    if tasks.isEmpty {
                        VStack(spacing: SlateSpacing.xs) {
                            Text("Drop tasks here")
                                .font(SlateFont.caption)
                                .foregroundStyle(theme.palette.textDisabled)
                        }
                        .frame(maxWidth: .infinity, minHeight: 88)
                    } else {
                        ForEach(tasks) { task in
                            KanbanTaskCard(
                                task: task,
                                onDropBefore: { draggedID in
                                    onMove(draggedID, status, task.id)
                                }
                            )
                        }
                    }
                }
                .padding(SlateSpacing.sm)
            }
            .scrollIndicators(.hidden)
            .frame(maxHeight: .infinity)
        }
        .padding(SlateSpacing.sm)
        .frame(maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: SlateRadius.lg, style: .continuous)
                .fill(isDropTargeted ? theme.palette.hover : theme.palette.sidebar.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: SlateRadius.lg, style: .continuous)
                .strokeBorder(isDropTargeted ? theme.selectionBorder : theme.palette.border, lineWidth: 1)
        )
        .dropDestination(for: String.self) { items, _ in
            guard let raw = items.first,
                  let draggedID = UUID(uuidString: raw) else { return false }
            onMove(draggedID, status, nil)
            return true
        } isTargeted: { targeted in
            withAnimation(SlateMotion.hover) { isDropTargeted = targeted }
        }
    }

    private var statusColor: Color {
        switch status {
        case .todo: theme.palette.textTertiary
        case .inProgress: theme.palette.warning
        case .done: theme.palette.success
        }
    }
}

private struct KanbanTaskCard: View {
    let task: TaskItem
    let onDropBefore: (UUID) -> Void

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation
    @State private var isHovered = false
    @State private var isDropTargeted = false

    private var project: Project? {
        task.projectID.flatMap { workspace.findProject(id: $0) }
    }

    private var taskTags: [Tag] {
        workspace.tags(for: task)
    }

    private var isSelected: Bool {
        navigation.selectedTaskID == task.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SlateSpacing.md) {
            HStack(alignment: .top, spacing: SlateSpacing.sm) {
                Button {
                    withAnimation(SlateMotion.selection) {
                        workspace.toggleTaskCompletion(task)
                    }
                } label: {
                    StatusIndicator(status: task.status)
                        .frame(width: 16, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(task.isCompleted ? "Mark incomplete" : "Complete task")

                Text(task.displayTitle)
                    .font(SlateFont.bodyMedium)
                    .foregroundStyle(task.isCompleted ? theme.palette.textTertiary : theme.palette.textPrimary)
                    .strikethrough(task.isCompleted)
                    .lineLimit(2)

                Spacer(minLength: 0)

                if isHovered {
                    Menu {
                        ForEach(TaskStatus.allCases, id: \.self) { status in
                            Button(status.displayName) {
                                workspace.setTaskStatus(task, status: status)
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(theme.palette.textTertiary)
                            .frame(width: 22, height: 22)
                            .background(
                                RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                                    .fill(theme.palette.raised)
                            )
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .transition(.opacity)
                }
            }

            if !task.details.isEmpty {
                Text(task.details)
                    .font(SlateFont.caption)
                    .foregroundStyle(theme.palette.textSecondary)
                    .lineLimit(2)
            }

            metadata
        }
        .padding(SlateSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous)
                .fill(isSelected ? theme.accentSoft : (isHovered ? theme.palette.raised : theme.palette.surface))
        )
        .overlay(
            RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous)
                .strokeBorder(
                    (isDropTargeted || isSelected) ? theme.selectionBorder : theme.palette.border,
                    lineWidth: 1
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous))
        .onTapGesture {
            navigation.openTask(task.id)
        }
        .onHover { hovering in
            withAnimation(SlateMotion.hover) { isHovered = hovering }
        }
        .contextMenu {
            ForEach(TaskStatus.allCases, id: \.self) { status in
                Button(status.displayName) {
                    workspace.setTaskStatus(task, status: status)
                }
            }
        }
        .draggable(task.id.uuidString) {
            Text(task.displayTitle)
                .font(SlateFont.smallMedium)
                .foregroundStyle(theme.palette.textPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                        .fill(theme.palette.raised)
                )
        }
        .dropDestination(for: String.self) { items, _ in
            guard let raw = items.first,
                  let draggedID = UUID(uuidString: raw),
                  draggedID != task.id else { return false }
            onDropBefore(draggedID)
            return true
        } isTargeted: { targeted in
            withAnimation(SlateMotion.hover) { isDropTargeted = targeted }
        }
    }

    private var metadata: some View {
        VStack(alignment: .leading, spacing: SlateSpacing.sm) {
            HStack(spacing: SlateSpacing.sm) {
                if let dueAt = task.dueAt {
                    HStack(spacing: 4) {
                        Image(systemName: "calendar")
                            .font(.system(size: 12))
                        Text(TaskDateHelper.shortLabel(for: dueAt, reference: workspace.currentDate))
                            .font(SlateFont.captionMedium)
                    }
                    .foregroundStyle(task.isOverdue(on: workspace.currentDate) ? theme.palette.danger : theme.palette.textTertiary)
                }

                if task.priority != .none {
                    PriorityIndicator(priority: task.priority)
                }

                Spacer(minLength: 0)

                if !task.subtasks.isEmpty {
                    HStack(spacing: 3) {
                        Image(systemName: "checklist")
                            .font(.system(size: 12))
                        Text("\(task.completedSubtaskCount)/\(task.subtasks.count)")
                            .font(SlateFont.caption)
                            .monospacedDigit()
                    }
                    .foregroundStyle(theme.palette.textTertiary)
                }
            }

            if let project {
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

            if !taskTags.isEmpty {
                HStack(spacing: 4) {
                    ForEach(taskTags.prefix(3)) { tag in
                        TagChip(name: tag.displayName, color: Color(hex: tag.colorHex))
                    }
                }
            }
        }
    }
}
