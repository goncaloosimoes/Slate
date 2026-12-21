import SwiftUI
import SlateCore

struct CalendarView: View {
    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation

    @State private var displayedMonth: Date = .now
    @State private var selectedDate: Date = .now
    @State private var searchText = ""
    @State private var taskFilter: CalendarTaskFilter = .all

    private var calendar: Calendar { workspace.calendar }
    private let displayLocale = Locale(identifier: "en_US")

    private var tasksByDay: [Date: [TaskItem]] {
        TaskCalendar.tasksByDay(workspace.tasks, calendar: calendar)
    }

    private var filteredTasksByDay: [Date: [TaskItem]] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return tasksByDay.mapValues { tasks in
            tasks.filter { task in
                let matchesFilter = switch taskFilter {
                case .all: true
                case .open: !task.isCompleted
                case .completed: task.isCompleted
                }
                guard matchesFilter else { return false }
                guard !query.isEmpty else { return true }

                let projectName = task.projectID.flatMap {
                    workspace.findProject(id: $0)?.displayName
                } ?? ""
                let tagNames = workspace.tags(for: task).map(\.displayName).joined(separator: " ")
                return task.displayTitle.localizedCaseInsensitiveContains(query)
                    || task.details.localizedCaseInsensitiveContains(query)
                    || projectName.localizedCaseInsensitiveContains(query)
                    || tagNames.localizedCaseInsensitiveContains(query)
            }
        }
    }

    private var visibleDays: [Date] {
        let components = calendar.dateComponents([.year, .month], from: displayedMonth)
        guard let monthStart = calendar.date(from: components),
              let gridStart = calendar.date(
                  byAdding: .day,
                  value: -gridOffset(for: monthStart),
                  to: monthStart
              ) else {
            return []
        }

        return (0..<42).compactMap {
            calendar.date(byAdding: .day, value: $0, to: gridStart)
        }
    }

    private var weekdaySymbols: [String] {
        var localizedCalendar = calendar
        localizedCalendar.locale = displayLocale
        let symbols = localizedCalendar.shortWeekdaySymbols
        let offset = (localizedCalendar.firstWeekday - 1) % symbols.count
        return Array(symbols[offset...]) + Array(symbols[..<offset])
    }

    private var selectedDayTasks: [TaskItem] {
        tasks(for: selectedDate)
    }

    var body: some View {
        WorkspacePage(
            title: "Calendar",
            subtitle: "Plan and edit tasks by date",
            trailing: {
                SlateButton("New Task", systemImage: "plus", kind: .primary, isSmall: true) {
                    createTask(on: selectedDate)
                }
            }
        ) {
            VStack(spacing: 0) {
                monthHeader
                Rectangle().fill(theme.palette.border).frame(height: 1)

                HStack(spacing: 0) {
                    calendarPanel
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if navigation.selectedTaskID == nil {
                        Rectangle().fill(theme.palette.border).frame(width: 1)
                        dayAgendaRail
                            .frame(width: 268)
                    }
                }
            }
        }
    }

    private var monthHeader: some View {
        HStack(spacing: SlateSpacing.lg) {
            HStack(alignment: .firstTextBaseline, spacing: SlateSpacing.sm) {
                Text(displayedMonth.formatted(.dateTime.month(.wide).locale(displayLocale)))
                    .font(SlateFont.sectionTitle)
                    .foregroundStyle(theme.palette.textPrimary)
                Text(displayedMonth.formatted(.dateTime.year().locale(displayLocale)))
                    .font(SlateFont.small)
                    .foregroundStyle(theme.palette.textTertiary)
                    .monospacedDigit()
            }

            HStack(spacing: SlateSpacing.xs) {
                SlateIconButton(systemImage: "chevron.left", help: "Previous Month", size: 26) {
                    changeMonth(by: -1)
                }
                SlateButton("Today", kind: .secondary, isSmall: true) {
                    goToToday()
                }
                SlateIconButton(systemImage: "chevron.right", help: "Next Month", size: 26) {
                    changeMonth(by: 1)
                }
            }

            Spacer(minLength: SlateSpacing.md)

            Picker("Task status", selection: $taskFilter) {
                ForEach(CalendarTaskFilter.allCases) { filter in
                    Text(filter.displayName).tag(filter)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 210)

            SlateSearchField("Search tasks…", text: $searchText, showsShortcut: false)
                .frame(width: 170)

            CalendarNoDateDropZone(onDrop: clearTaskDate)
        }
        .padding(.horizontal, SlateLayout.pageHorizontal)
        .padding(.vertical, SlateSpacing.md)
        .background(theme.palette.surface.opacity(0.35))
    }

    private var calendarPanel: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(weekdaySymbols, id: \.self) { symbol in
                    Text(symbol.uppercased())
                        .font(SlateFont.micro)
                        .tracking(0.6)
                        .foregroundStyle(theme.palette.textTertiary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, SlateSpacing.sm)
                }
            }
            .background(theme.palette.surface.opacity(0.25))

            Rectangle().fill(theme.palette.border).frame(height: 1)

            ScrollView(.vertical) {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7),
                    spacing: 0
                ) {
                    ForEach(visibleDays, id: \.self) { day in
                        CalendarDayCell(
                            day: day,
                            tasks: tasks(for: day),
                            isSelected: calendar.isDate(day, inSameDayAs: selectedDate),
                            isOutsideMonth: !calendar.isDate(day, equalTo: displayedMonth, toGranularity: .month),
                            isToday: calendar.isDate(day, inSameDayAs: workspace.currentDate),
                            onSelect: selectDay,
                            onCreate: createTask,
                            onOpenTask: { navigation.openTask($0) },
                            onToggleTask: { workspace.toggleTaskCompletion($0) },
                            onMoveTask: moveTask
                        )
                        .frame(height: 108)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private var dayAgendaRail: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedDateTitle)
                        .font(SlateFont.sectionTitle)
                        .foregroundStyle(theme.palette.textPrimary)
                    Text("\(selectedDayTasks.count) \(selectedDayTasks.count == 1 ? "task" : "tasks")")
                        .font(SlateFont.caption)
                        .foregroundStyle(theme.palette.textTertiary)
                        .monospacedDigit()
                }
                Spacer()
                SlateIconButton(systemImage: "plus", help: "Add task on this date", size: 24) {
                    createTask(on: selectedDate)
                }
            }
            .padding(.horizontal, SlateSpacing.lg)
            .padding(.vertical, SlateSpacing.lg)

            Rectangle().fill(theme.palette.border).frame(height: 1)

            if selectedDayTasks.isEmpty {
                VStack(spacing: SlateSpacing.sm) {
                    Spacer()
                    Image(systemName: "calendar.badge.plus")
                        .font(.system(size: 18))
                        .foregroundStyle(theme.palette.textDisabled)
                    Text("No tasks scheduled")
                        .font(SlateFont.smallMedium)
                        .foregroundStyle(theme.palette.textSecondary)
                    Text("Click + or drop a task onto this day.")
                        .font(SlateFont.caption)
                        .foregroundStyle(theme.palette.textTertiary)
                        .multilineTextAlignment(.center)
                    Spacer()
                }
                .padding(.horizontal, SlateSpacing.xl)
                .frame(maxWidth: .infinity)
            } else {
                ScrollView(.vertical) {
                    LazyVStack(spacing: SlateSpacing.sm) {
                        ForEach(selectedDayTasks) { task in
                            CalendarAgendaRow(
                                task: task,
                                onToggle: { workspace.toggleTaskCompletion(task) },
                                onOpen: { navigation.openTask(task.id) }
                            )
                        }
                    }
                    .padding(SlateSpacing.lg)
                }
                .scrollIndicators(.hidden)
            }
        }
        .background(theme.palette.sidebar.opacity(0.6))
    }

    private var selectedDateTitle: String {
        if calendar.isDate(selectedDate, inSameDayAs: workspace.currentDate) {
            return "Today"
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: workspace.currentDate),
           calendar.isDate(selectedDate, inSameDayAs: tomorrow) {
            return "Tomorrow"
        }
        return selectedDate.formatted(
            .dateTime.weekday(.abbreviated).month(.abbreviated).day().locale(displayLocale)
        )
    }

    private func tasks(for day: Date) -> [TaskItem] {
        filteredTasksByDay[calendar.startOfDay(for: day)] ?? []
    }

    private enum CalendarTaskFilter: String, CaseIterable, Identifiable {
        case all
        case open
        case completed

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .all: "All"
            case .open: "Open"
            case .completed: "Done"
            }
        }
    }

    private func gridOffset(for monthStart: Date) -> Int {
        (calendar.component(.weekday, from: monthStart) - calendar.firstWeekday + 7) % 7
    }

    private func changeMonth(by value: Int) {
        guard let nextMonth = calendar.date(byAdding: .month, value: value, to: displayedMonth) else {
            return
        }
        displayedMonth = nextMonth

        let components = calendar.dateComponents([.year, .month], from: nextMonth)
        if let firstDay = calendar.date(from: components) {
            selectedDate = firstDay
        }
    }

    private func goToToday() {
        displayedMonth = workspace.currentDate
        selectedDate = calendar.startOfDay(for: workspace.currentDate)
    }

    private func selectDay(_ day: Date) {
        selectedDate = day
        if navigation.selectedTaskID != nil {
            navigation.closeTaskInspector()
        }
    }

    private func createTask(on day: Date) {
        selectedDate = day
        navigation.presentQuickCapture(
            mode: .task,
            dueDate: TaskDateHelper.todayDue(from: day, calendar: calendar)
        )
    }

    private func moveTask(_ taskID: UUID, to day: Date) {
        guard let task = workspace.findTask(id: taskID),
              let moved = TaskCalendar.moveDueDate(task, to: day, calendar: calendar) else {
            return
        }
        workspace.updateTask(moved)
    }

    private func clearTaskDate(_ taskID: UUID) {
        guard var task = workspace.findTask(id: taskID) else { return }
        task.dueAt = nil
        workspace.updateTask(task)
    }
}

private struct CalendarDayCell: View {
    let day: Date
    let tasks: [TaskItem]
    let isSelected: Bool
    let isOutsideMonth: Bool
    let isToday: Bool
    let onSelect: (Date) -> Void
    let onCreate: (Date) -> Void
    let onOpenTask: (UUID) -> Void
    let onToggleTask: (TaskItem) -> Void
    let onMoveTask: (UUID, Date) -> Void

    @Environment(\.slateTheme) private var theme
    @State private var isDropTargeted = false
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: SlateSpacing.xs) {
                Text(day.formatted(.dateTime.day()))
                    .font(SlateFont.captionMedium)
                    .monospacedDigit()
                    .foregroundStyle(
                        isToday ? theme.palette.onAccent :
                            (isOutsideMonth ? theme.palette.textDisabled : theme.palette.textSecondary)
                    )
                    .padding(.horizontal, 6)
                    .frame(minWidth: 20)
                    .frame(height: 19)
                    .background {
                        if isToday {
                            Capsule().fill(theme.accent)
                        }
                    }

                Spacer(minLength: 0)

                if isHovered || isSelected {
                    Button {
                        onCreate(day)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(theme.palette.textTertiary)
                            .frame(width: 18, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Create Task")
                    .transition(.opacity)
                }
            }

            ForEach(tasks.prefix(3)) { task in
                CalendarTaskChip(
                    task: task,
                    onToggle: { onToggleTask(task) },
                    onOpen: onOpenTask
                )
            }

            if tasks.count > 3 {
                Text("+\(tasks.count - 3) more")
                    .font(SlateFont.micro)
                    .foregroundStyle(theme.palette.textTertiary)
                    .padding(.leading, 4)
            }

            Spacer(minLength: 0)
        }
        .padding(SlateSpacing.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(cellBackground)
        .overlay(
            Rectangle()
                .strokeBorder(
                    isDropTargeted ? theme.accent :
                        (isSelected ? theme.selectionBorder : theme.palette.border.opacity(0.65)),
                    lineWidth: isSelected || isDropTargeted ? 1.5 : 0.5
                )
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(SlateMotion.hover) { isHovered = hovering }
        }
        .onTapGesture {
            onSelect(day)
        }
        .dropDestination(for: String.self) { items, _ in
            guard let raw = items.first,
                  let taskID = UUID(uuidString: raw) else {
                return false
            }
            onMoveTask(taskID, day)
            return true
        } isTargeted: { targeted in
            withAnimation(SlateMotion.hover) {
                isDropTargeted = targeted
            }
        }
    }

    private var cellBackground: Color {
        if isDropTargeted { return theme.accentSoft }
        if isSelected { return theme.palette.raised }
        if isOutsideMonth { return theme.palette.background.opacity(0.65) }
        return theme.palette.surface
    }
}

private struct CalendarTaskChip: View {
    let task: TaskItem
    let onToggle: () -> Void
    let onOpen: (UUID) -> Void

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onToggle) {
                ZStack {
                    Circle()
                        .strokeBorder(task.isCompleted ? theme.palette.success : taskColor, lineWidth: 1.2)
                        .frame(width: 10, height: 10)
                    if task.isCompleted {
                        Circle()
                            .fill(theme.palette.success)
                            .frame(width: 10, height: 10)
                        Image(systemName: "checkmark")
                            .font(.system(size: 5.5, weight: .bold))
                            .foregroundStyle(theme.isDark ? theme.palette.background : .white)
                    }
                }
                .frame(width: 14, height: 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                onOpen(task.id)
            } label: {
                HStack(spacing: 4) {
                    Text(task.displayTitle)
                        .font(SlateFont.caption)
                        .foregroundStyle(task.isCompleted ? theme.palette.textDisabled : theme.palette.textPrimary)
                        .strikethrough(task.isCompleted)
                        .lineLimit(1)

                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 5)
        .frame(height: 21)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                .fill(taskColor.opacity(isHovered ? (theme.isDark ? 0.24 : 0.18) : (theme.isDark ? 0.14 : 0.10)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                .strokeBorder(taskColor.opacity(theme.isDark ? 0.30 : 0.22), lineWidth: 1)
        )
        .onHover { hovering in
            withAnimation(SlateMotion.hover) { isHovered = hovering }
        }
        .draggable(task.id.uuidString)
    }

    private var taskColor: Color {
        if let tag = workspace.tags(for: task).first {
            return Color(hex: tag.colorHex)
        }
        if let projectID = task.projectID,
           let project = workspace.findProject(id: projectID) {
            return Color(hex: project.accentHex)
        }

        return switch task.status {
        case .todo: theme.accent
        case .inProgress: theme.palette.warning
        case .done: theme.palette.success
        }
    }
}

private struct CalendarAgendaRow: View {
    let task: TaskItem
    let onToggle: () -> Void
    let onOpen: () -> Void

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @State private var isHovered = false

    var body: some View {
        HStack(alignment: .top, spacing: SlateSpacing.sm) {
            Button(action: onToggle) {
                StatusIndicator(status: task.status)
                    .padding(.top, 2)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                Text(task.displayTitle)
                    .font(SlateFont.smallMedium)
                    .foregroundStyle(task.isCompleted ? theme.palette.textDisabled : theme.palette.textPrimary)
                    .strikethrough(task.isCompleted)
                    .lineLimit(2)

                HStack(spacing: SlateSpacing.sm) {
                    if let dueAt = task.dueAt {
                        Text(dueAt.formatted(.dateTime.hour().minute()))
                            .font(SlateFont.micro)
                            .monospacedDigit()
                            .foregroundStyle(theme.palette.textTertiary)
                    }
                    if let projectID = task.projectID,
                       let project = workspace.findProject(id: projectID) {
                        HStack(spacing: 3) {
                            Circle()
                                .fill(Color(hex: project.accentHex))
                                .frame(width: 5, height: 5)
                            Text(project.displayName)
                                .font(SlateFont.micro)
                                .foregroundStyle(theme.palette.textSecondary)
                                .lineLimit(1)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, SlateSpacing.md)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .fill(isHovered ? theme.palette.raised : theme.palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .strokeBorder(theme.palette.border, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: SlateRadius.sm))
        .onHover { hovering in
            withAnimation(SlateMotion.hover) { isHovered = hovering }
        }
        .onTapGesture(perform: onOpen)
        .draggable(task.id.uuidString)
    }
}

private struct CalendarNoDateDropZone: View {
    let onDrop: (UUID) -> Void

    @Environment(\.slateTheme) private var theme
    @State private var isTargeted = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "calendar.badge.minus")
                .font(.system(size: 11, weight: .medium))
            Text("Clear date")
                .font(SlateFont.captionMedium)
        }
        .foregroundStyle(isTargeted ? theme.accent : theme.palette.textSecondary)
        .padding(.horizontal, 9)
        .frame(height: 26)
        .background(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .fill(isTargeted ? theme.accentSoft : theme.palette.raised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .strokeBorder(isTargeted ? theme.selectionBorder : theme.palette.border, lineWidth: 1)
        )
        .help("Drop a task here to clear its due date")
        .dropDestination(for: String.self) { items, _ in
            guard let raw = items.first,
                  let taskID = UUID(uuidString: raw) else {
                return false
            }
            onDrop(taskID)
            return true
        } isTargeted: { targeted in
            withAnimation(SlateMotion.hover) {
                isTargeted = targeted
            }
        }
    }
}
