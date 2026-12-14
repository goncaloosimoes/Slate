import Charts
import SwiftUI
import SlateCore

struct StatisticsView: View {
    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @State private var windowDays: Int = 14

    private var stats: WorkspaceStatistics {
        workspace.statistics(days: windowDays)
    }

    var body: some View {
        WorkspacePage(
            title: "Statistics",
            subtitle: "A clear view of your daily and weekly momentum.",
            trailing: {
                if stats.hasAnyActivity {
                    Picker("Range", selection: $windowDays) {
                        Text("7 days").tag(7)
                        Text("14 days").tag(14)
                        Text("30 days").tag(30)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 210)
                }
            }
        ) {
            if !stats.hasAnyActivity {
                EmptyStateView(
                    systemImage: "chart.bar.xaxis",
                    title: "No activity yet",
                    message: "Completed tasks will turn into daily and weekly insights. Nothing is estimated or invented."
                )
            } else {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: SlateSpacing.xl) {
                        kpiGrid
                        activityChartCard
                        breakdownRow
                        writingAndStatusCard
                    }
                    .padding(SlateLayout.pageHorizontal)
                    .frame(maxWidth: 920, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private var kpiGrid: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: SlateSpacing.lg), count: 4),
            spacing: SlateSpacing.lg
        ) {
            kpiCard(
                title: "Completed Today",
                value: "\(stats.completedToday)",
                icon: "checkmark.circle.fill",
                tint: theme.palette.success
            )
            kpiCard(
                title: "This Week",
                value: "\(stats.completedThisWeek)",
                icon: "calendar",
                tint: theme.accent
            )
            kpiCard(
                title: "Current Streak",
                value: "\(stats.currentStreakDays)d",
                icon: "flame.fill",
                tint: theme.palette.warning
            )
            kpiCard(
                title: "Completion Rate",
                value: "\(Int((stats.completionRate * 100).rounded()))%",
                icon: "chart.line.uptrend.xyaxis",
                tint: theme.palette.info
            )
        }
    }

    private func kpiCard(title: String, value: String, icon: String, tint: Color) -> some View {
        SlateCard(padding: SlateSpacing.lg) {
            VStack(alignment: .leading, spacing: SlateSpacing.md) {
                HStack {
                    Text(title)
                        .font(SlateFont.small)
                        .foregroundStyle(theme.palette.textSecondary)
                    Spacer()
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(tint)
                }

                Text(value)
                    .font(.system(size: 24, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(theme.palette.textPrimary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var activityChartCard: some View {
        SlateCard(padding: SlateSpacing.xl) {
            VStack(alignment: .leading, spacing: SlateSpacing.lg) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Completions over the last \(windowDays) days")
                            .font(SlateFont.sectionTitle)
                            .foregroundStyle(theme.palette.textPrimary)
                        let periodTotal = stats.dailyCompletions.reduce(0) { $0 + $1.count }
                        Text("\(periodTotal) task\(periodTotal == 1 ? "" : "s") completed in this window")
                            .font(SlateFont.small)
                            .foregroundStyle(theme.palette.textSecondary)
                    }
                    Spacer()
                }

                Chart(stats.dailyCompletions) { point in
                    BarMark(
                        x: .value("Day", point.date, unit: .day),
                        y: .value("Completed", point.count)
                    )
                    .foregroundStyle(theme.accent.gradient)
                    .cornerRadius(4)
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: windowDays > 14 ? 5 : 2)) { value in
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                            .font(SlateFont.micro)
                            .foregroundStyle(theme.palette.textTertiary)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                            .foregroundStyle(theme.palette.border)
                        AxisValueLabel()
                            .font(SlateFont.micro)
                            .foregroundStyle(theme.palette.textTertiary)
                    }
                }
                .frame(height: 190)
            }
        }
    }

    private var breakdownRow: some View {
        HStack(alignment: .top, spacing: SlateSpacing.lg) {
            SlateCard(padding: SlateSpacing.xl) {
                VStack(alignment: .leading, spacing: SlateSpacing.lg) {
                    Text("By Priority")
                        .font(SlateFont.sectionTitle)
                        .foregroundStyle(theme.palette.textPrimary)

                    ForEach(stats.priorityBreakdown) { item in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                PriorityIndicator(priority: item.priority, showsLabel: true)
                                Spacer()
                                Text("\(item.doneCount)/\(item.totalCount)")
                                    .font(SlateFont.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(theme.palette.textSecondary)
                            }
                            ProjectProgressBar(
                                progress: ProjectProgress(total: item.totalCount, completed: item.doneCount)
                            )
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)

            SlateCard(padding: SlateSpacing.xl) {
                VStack(alignment: .leading, spacing: SlateSpacing.lg) {
                    Text("By Project")
                        .font(SlateFont.sectionTitle)
                        .foregroundStyle(theme.palette.textPrimary)

                    if stats.projectBreakdown.isEmpty {
                        Text("No tasks assigned to projects yet.")
                            .font(SlateFont.small)
                            .foregroundStyle(theme.palette.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        ForEach(stats.projectBreakdown.prefix(6)) { item in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: SlateSpacing.sm) {
                                    Circle()
                                        .fill(Color(hex: item.accentHex))
                                        .frame(width: 7, height: 7)
                                    Text(item.name)
                                        .font(SlateFont.smallMedium)
                                        .foregroundStyle(theme.palette.textPrimary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("\(item.doneCount)/\(item.totalCount)")
                                        .font(SlateFont.caption)
                                        .monospacedDigit()
                                        .foregroundStyle(theme.palette.textSecondary)
                                }
                                ProjectProgressBar(progress: item.progress)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var writingAndStatusCard: some View {
        SlateCard(padding: SlateSpacing.xl) {
            HStack(spacing: SlateSpacing.xxxl) {
                summaryStat(label: "Open Tasks", value: "\(stats.openTasks)", color: theme.palette.textPrimary)
                summaryStat(label: "In Progress", value: "\(stats.inProgressTasks)", color: theme.palette.warning)
                summaryStat(
                    label: "Overdue",
                    value: "\(stats.overdueTasks)",
                    color: stats.overdueTasks > 0 ? theme.palette.danger : theme.palette.textSecondary
                )
                summaryStat(label: "Notes", value: "\(stats.totalNotes)", color: theme.accent)
                summaryStat(label: "Words Written", value: "\(stats.totalWords)", color: theme.palette.textPrimary)
                Spacer()
            }
        }
    }

    private func summaryStat(label: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.system(size: 18, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(color)
            Text(label)
                .font(SlateFont.caption)
                .foregroundStyle(theme.palette.textSecondary)
        }
    }
}
