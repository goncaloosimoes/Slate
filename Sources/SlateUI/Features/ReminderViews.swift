import AppKit
import SwiftUI
import SlateCore

// MARK: - Missed reminders

struct MissedRemindersBanner: View {
    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation

    var body: some View {
        if !workspace.missedReminders.isEmpty {
            HStack(spacing: SlateSpacing.md) {
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.palette.warning)

                VStack(alignment: .leading, spacing: 1) {
                    Text("\(workspace.missedReminders.count) missed \(workspace.missedReminders.count == 1 ? "reminder" : "reminders")")
                        .font(SlateFont.smallMedium)
                        .foregroundStyle(theme.palette.textPrimary)
                    Text("Review them before they slip away.")
                        .font(SlateFont.caption)
                        .foregroundStyle(theme.palette.textTertiary)
                }

                Spacer()

                SlateButton("Review", kind: .secondary, isSmall: true) {
                    navigation.presentMissedReminders()
                }

                SlateButton("Dismiss All", kind: .quiet, isSmall: true) {
                    withAnimation(SlateMotion.content) {
                        workspace.dismissAllMissedReminders()
                    }
                }
            }
            .padding(.horizontal, SlateSpacing.xl)
            .padding(.vertical, 7)
            .background(theme.palette.warning.opacity(theme.isDark ? 0.10 : 0.08))
            .overlay(alignment: .bottom) {
                Rectangle().fill(theme.palette.border).frame(height: 1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(workspace.missedReminders.count) missed reminders. Review or dismiss all.")
        }
    }
}

struct MissedRemindersSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @Environment(NavigationModel.self) private var navigation

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: SlateSpacing.md) {
                Image(systemName: "bell.badge")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(theme.palette.warning)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Missed Reminders")
                        .font(SlateFont.sectionTitle)
                        .foregroundStyle(theme.palette.textPrimary)
                    Text("Snooze, complete or dismiss what you missed.")
                        .font(SlateFont.caption)
                        .foregroundStyle(theme.palette.textTertiary)
                }
                Spacer()
                SlateIconButton(systemImage: "xmark", help: "Close", size: 24) {
                    dismiss()
                }
            }
            .padding(.horizontal, SlateSpacing.xl)
            .padding(.vertical, SlateSpacing.lg)

            Rectangle().fill(theme.palette.border).frame(height: 1)

            if workspace.missedReminders.isEmpty {
                VStack(spacing: SlateSpacing.sm) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 22))
                        .foregroundStyle(theme.palette.success)
                    Text("You are all caught up")
                        .font(SlateFont.bodyMedium)
                        .foregroundStyle(theme.palette.textPrimary)
                    Text("Missed reminders will collect here the next time one is due.")
                        .font(SlateFont.small)
                        .foregroundStyle(theme.palette.textSecondary)
                }
                .frame(maxWidth: .infinity, minHeight: 220)
            } else {
                ScrollView(.vertical) {
                    LazyVStack(spacing: SlateSpacing.sm) {
                        ForEach(workspace.missedReminders) { item in
                            reminderRow(item)
                        }
                    }
                    .padding(SlateSpacing.xl)
                }
                .scrollIndicators(.hidden)
                .frame(maxHeight: 420)
            }

            Rectangle().fill(theme.palette.border).frame(height: 1)

            HStack {
                Text("\(workspace.missedReminders.count) pending")
                    .font(SlateFont.caption)
                    .foregroundStyle(theme.palette.textTertiary)
                    .monospacedDigit()
                Spacer()
                if !workspace.missedReminders.isEmpty {
                    SlateButton("Dismiss All", kind: .quiet, isSmall: true) {
                        withAnimation(SlateMotion.content) {
                            workspace.dismissAllMissedReminders()
                        }
                    }
                }
                SlateButton("Done", kind: .primary, isSmall: true) {
                    dismiss()
                }
            }
            .padding(.horizontal, SlateSpacing.xl)
            .padding(.vertical, SlateSpacing.lg)
        }
        .frame(width: 540)
        .background(theme.palette.background)
    }

    private func reminderRow(_ item: MissedReminderItem) -> some View {
        VStack(alignment: .leading, spacing: SlateSpacing.md) {
            HStack(alignment: .top, spacing: SlateSpacing.md) {
                Button {
                    workspace.toggleTaskCompletion(item.task)
                } label: {
                    Image(systemName: item.task.isCompleted ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 14))
                        .foregroundStyle(item.task.isCompleted ? theme.palette.success : theme.palette.textDisabled)
                }
                .buttonStyle(.plain)
                .help(item.task.isCompleted ? "Reopen task" : "Complete task")

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.task.displayTitle)
                        .font(SlateFont.bodyMedium)
                        .foregroundStyle(theme.palette.textPrimary)
                        .lineLimit(2)
                    HStack(spacing: SlateSpacing.sm) {
                        Image(systemName: "clock")
                            .font(.system(size: 9))
                        Text(item.reminder.remindAt.formatted(.relative(presentation: .named)))
                            .font(SlateFont.caption)
                        if let projectID = item.task.projectID,
                           let project = workspace.findProject(id: projectID) {
                            Text("·")
                            Text(project.displayName)
                                .font(SlateFont.caption)
                        }
                    }
                    .foregroundStyle(theme.palette.textTertiary)
                }

                Spacer()

                Button("Open") {
                    dismiss()
                    navigation.openTask(item.task.id)
                }
                .buttonStyle(.plain)
                .font(SlateFont.captionMedium)
                .foregroundStyle(theme.accent)
            }

            HStack(spacing: SlateSpacing.sm) {
                actionChip("Snooze 15m", icon: "clock.arrow.circlepath") {
                    workspace.snoozeReminder(taskID: item.task.id, minutes: 15)
                }
                actionChip("Snooze 1h", icon: "clock.arrow.circlepath") {
                    workspace.snoozeReminder(taskID: item.task.id, minutes: 60)
                }
                actionChip("Dismiss", icon: "xmark") {
                    workspace.dismissMissedReminder(item.reminder)
                }
                Spacer()
            }
        }
        .padding(SlateSpacing.lg)
        .background(
            RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous)
                .fill(theme.palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: SlateRadius.md, style: .continuous)
                .strokeBorder(theme.palette.border, lineWidth: 1)
        )
    }

    private func actionChip(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .medium))
                Text(title)
                    .font(SlateFont.captionMedium)
            }
            .foregroundStyle(theme.palette.textSecondary)
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(
                RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                    .fill(theme.palette.raised)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Notification permission

struct ReminderPermissionNotice: View {
    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace
    @State private var isRequesting = false

    var body: some View {
        VStack(alignment: .leading, spacing: SlateSpacing.sm) {
            HStack(spacing: SlateSpacing.sm) {
                Image(systemName: statusIcon)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(statusColor)
                Text(statusTitle)
                    .font(SlateFont.captionMedium)
                    .foregroundStyle(theme.palette.textPrimary)
                Spacer()
            }

            Text(statusMessage)
                .font(SlateFont.caption)
                .foregroundStyle(theme.palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if workspace.reminderPermissionStatus != .authorized {
                HStack(spacing: SlateSpacing.sm) {
                    SlateButton(
                        workspace.reminderPermissionStatus == .denied ? "Open System Settings" : "Enable Notifications",
                        systemImage: workspace.reminderPermissionStatus == .denied ? "gearshape" : "bell.badge",
                        kind: .secondary,
                        isSmall: true
                    ) {
                        if workspace.reminderPermissionStatus == .denied {
                            openNotificationSettings()
                        } else {
                            requestPermission()
                        }
                    }
                    .disabled(isRequesting)
                }
            } else {
                SlateButton("Send Test Notification", systemImage: "paperplane", kind: .quiet, isSmall: true) {
                    workspace.sendTestNotification()
                }
            }
        }
        .padding(SlateSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .fill(theme.palette.raised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: SlateRadius.sm, style: .continuous)
                .strokeBorder(theme.palette.border, lineWidth: 1)
        )
        .task {
            await workspace.refreshReminderPermissionStatus()
        }
    }

    private var statusIcon: String {
        switch workspace.reminderPermissionStatus {
        case .authorized: "checkmark.circle.fill"
        case .denied: "exclamationmark.triangle.fill"
        case .notDetermined: "bell.badge"
        }
    }

    private var statusColor: Color {
        switch workspace.reminderPermissionStatus {
        case .authorized: theme.palette.success
        case .denied: theme.palette.warning
        case .notDetermined: theme.accent
        }
    }

    private var statusTitle: String {
        switch workspace.reminderPermissionStatus {
        case .authorized: "Notifications enabled"
        case .denied: "Notifications are turned off"
        case .notDetermined: "Allow reminders"
        }
    }

    private var statusMessage: String {
        switch workspace.reminderPermissionStatus {
        case .authorized:
            "Slate can alert you when a task reminder is due. Actions let you complete or snooze from the notification."
        case .denied:
            "Slate cannot show reminders until you allow notifications in System Settings."
        case .notDetermined:
            "Turn on notifications to be reminded about tasks, even when Slate is in the background."
        }
    }

    private func requestPermission() {
        isRequesting = true
        Task { @MainActor in
            _ = await workspace.requestReminderPermission()
            isRequesting = false
        }
    }

    private func openNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - Recurrence editor

struct RecurrenceEditorView: View {
    let task: TaskItem

    @Environment(\.slateTheme) private var theme
    @Environment(WorkspaceModel.self) private var workspace

    private var rule: RecurrenceRule? { workspace.recurrences[task.id] }
    private var preview: [Date] { workspace.recurrencePreview(for: task.id, count: 4) }

    var body: some View {
        VStack(alignment: .leading, spacing: SlateSpacing.md) {
            HStack {
                Text("Repeat")
                    .font(SlateFont.small)
                    .foregroundStyle(theme.palette.textSecondary)
                Spacer()
                Picker("Repeat", selection: frequencyBinding) {
                    Text("Never").tag(RecurrenceFrequency?.none)
                    ForEach(RecurrenceFrequency.allCases, id: \.self) { frequency in
                        Text(frequency.displayName).tag(Optional(frequency))
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }

            if let rule {
                HStack(spacing: SlateSpacing.sm) {
                    Text("Every")
                        .font(SlateFont.small)
                        .foregroundStyle(theme.palette.textSecondary)
                    Stepper(value: intervalBinding, in: 1...99) {
                        Text("\(rule.interval) \(rule.frequency.unitLabel)\(rule.interval == 1 ? "" : "s")")
                            .font(SlateFont.captionMedium)
                            .foregroundStyle(theme.palette.textPrimary)
                            .monospacedDigit()
                    }
                    .controlSize(.small)
                    Spacer()
                }

                if rule.frequency == .weekly && rule.interval == 1 {
                    weekdayPicker
                } else if rule.frequency == .weekly {
                    Text("Weekday selection applies to weekly rules that repeat every week.")
                        .font(SlateFont.caption)
                        .foregroundStyle(theme.palette.textTertiary)
                }

                Toggle("End date", isOn: hasEndDateBinding)
                    .font(SlateFont.small)
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .tint(theme.accent)

                if let endAt = rule.endAt {
                    DatePicker(
                        "Ends",
                        selection: endDateBinding,
                        displayedComponents: [.date]
                    )
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(maxWidth: 180, alignment: .leading)

                    HStack(spacing: SlateSpacing.xs) {
                        Text("Ends \(endAt.formatted(.dateTime.month(.abbreviated).day().year().locale(Locale(identifier: "en_US"))))")
                            .font(SlateFont.caption)
                            .foregroundStyle(theme.palette.textTertiary)
                        Spacer()
                    }
                }

                if !preview.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("NEXT OCCURRENCES")
                            .font(SlateFont.micro)
                            .tracking(0.6)
                            .foregroundStyle(theme.palette.textTertiary)
                        ForEach(Array(preview.enumerated()), id: \.offset) { _, date in
                            HStack(spacing: 6) {
                                Image(systemName: "repeat")
                                    .font(.system(size: 8))
                                    .foregroundStyle(theme.accent)
                                Text(date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute().locale(Locale(identifier: "en_US"))))
                                    .font(SlateFont.caption)
                                    .foregroundStyle(theme.palette.textSecondary)
                            }
                        }
                    }
                    .padding(SlateSpacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                            .fill(theme.palette.surface)
                    )
                } else if rule.endAt != nil {
                    Text("No occurrences remain before the end date.")
                        .font(SlateFont.caption)
                        .foregroundStyle(theme.palette.warning)
                }
            }
        }
    }

    private var frequencyBinding: Binding<RecurrenceFrequency?> {
        Binding(
            get: { rule?.frequency },
            set: { newValue in
                guard let newValue else {
                    workspace.setRecurrence(for: task.id, frequency: nil)
                    return
                }
                workspace.setRecurrence(
                    for: task.id,
                    frequency: newValue,
                    interval: rule?.interval ?? 1,
                    weekdays: rule?.weekdays ?? [],
                    endAt: rule?.endAt,
                    occurrenceCount: rule?.occurrenceCount
                )
            }
        )
    }

    private var intervalBinding: Binding<Int> {
        Binding(
            get: { rule?.interval ?? 1 },
            set: { newValue in
                apply(interval: max(1, newValue))
            }
        )
    }

    private var hasEndDateBinding: Binding<Bool> {
        Binding(
            get: { rule?.endAt != nil },
            set: { enabled in
                let defaultEnd = workspace.calendar.date(byAdding: .month, value: 1, to: task.dueAt ?? workspace.currentDate)
                apply(endAt: enabled ? defaultEnd : nil, updatesEnd: true)
            }
        )
    }

    private var endDateBinding: Binding<Date> {
        Binding(
            get: { rule?.endAt ?? task.dueAt ?? workspace.currentDate },
            set: { apply(endAt: $0, updatesEnd: true) }
        )
    }

    private var weekdayPicker: some View {
        HStack(spacing: 4) {
            ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { index, symbol in
                let weekday = index + 1
                let selected = rule?.weekdays.contains(weekday) == true
                Button {
                    toggleWeekday(weekday)
                } label: {
                    Text(symbol)
                        .font(SlateFont.micro)
                        .foregroundStyle(selected ? theme.accent : theme.palette.textTertiary)
                        .frame(width: 24, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                                .fill(selected ? theme.accentSoft : theme.palette.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: SlateRadius.xs, style: .continuous)
                                .strokeBorder(selected ? theme.selectionBorder : theme.palette.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .help("Repeat on \(symbol)")
                .accessibilityLabel("Repeat on \(symbol)")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
    }

    private var weekdaySymbols: [String] {
        ["S", "M", "T", "W", "T", "F", "S"]
    }

    private func toggleWeekday(_ weekday: Int) {
        guard let rule else { return }
        var weekdays = rule.weekdays
        if let index = weekdays.firstIndex(of: weekday) {
            weekdays.remove(at: index)
        } else {
            weekdays.append(weekday)
            weekdays.sort()
        }
        apply(weekdays: weekdays)
    }

    private func apply(
        interval: Int? = nil,
        weekdays: [Int]? = nil,
        endAt: Date? = nil,
        updatesEnd: Bool = false
    ) {
        guard let current = rule else { return }
        workspace.setRecurrence(
            for: task.id,
            frequency: current.frequency,
            interval: interval ?? current.interval,
            weekdays: weekdays ?? current.weekdays,
            endAt: updatesEnd ? endAt : current.endAt,
            occurrenceCount: current.occurrenceCount
        )
    }
}
