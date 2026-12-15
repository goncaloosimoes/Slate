import SwiftUI
import SlateCore

struct UpcomingView: View {
    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @State private var selection = TaskBulkSelection()

    private struct DayGroup: Identifiable {
        let day: Date
        let tasks: [TaskItem]
        var id: Date { day }
    }

    private var groups: [DayGroup] {
        let calendar = workspace.calendar
        var buckets: [Date: [TaskItem]] = [:]
        for task in workspace.upcomingTasks {
            let day = calendar.startOfDay(for: task.dueAt ?? workspace.currentDate)
            buckets[day, default: []].append(task)
        }
        return buckets
            .map { key, value in
                DayGroup(
                    day: key,
                    tasks: value.sorted { ($0.dueAt ?? Date.distantFuture) < ($1.dueAt ?? Date.distantFuture) }
                )
            }
            .sorted { $0.day < $1.day }
    }

    var body: some View {
        WorkspacePage(
            title: "Upcoming",
            subtitle: "Everything with a future due date, in chronological order."
        ) {
            if workspace.upcomingTasks.isEmpty {
                EmptyStateView(
                    systemImage: "calendar",
                    title: "Nothing scheduled ahead",
                    message: "Tasks with a future due date will collect here so you can see what is next."
                )
            } else {
                VStack(spacing: 0) {
                    BulkActionBar(selection: $selection, visibleTasks: workspace.upcomingTasks)
                        .padding(.horizontal, SlateLayout.pageHorizontal)
                        .padding(.top, SlateSpacing.xl)
                        .padding(.bottom, SlateSpacing.sm)

                    ScrollView(.vertical) {
                        LazyVStack(alignment: .leading, spacing: SlateSpacing.xl) {
                            ForEach(groups) { group in
                                VStack(alignment: .leading, spacing: SlateSpacing.sm) {
                                    Text(dayLabel(group.day))
                                        .font(SlateFont.micro)
                                        .foregroundStyle(theme.palette.textTertiary)
                                    ForEach(group.tasks) { task in
                                        TaskRowView(
                                            task: task,
                                            showProjectBadge: true,
                                            isBulkSelecting: selection.isActive,
                                            isBulkSelected: selection.ids.contains(task.id),
                                            onToggleBulkSelection: { selection.toggle(task.id) }
                                        )
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, SlateLayout.pageHorizontal)
                        .padding(.top, SlateSpacing.xs)
                        .padding(.bottom, SlateSpacing.xxxl)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollIndicators(.hidden)
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func dayLabel(_ date: Date) -> String {
        let label = date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().locale(Locale(identifier: "en_US")))
        if Calendar.current.isDateInToday(date) { return "Today" }
        if Calendar.current.isDateInTomorrow(date) { return "Tomorrow" }
        return label
    }
}
