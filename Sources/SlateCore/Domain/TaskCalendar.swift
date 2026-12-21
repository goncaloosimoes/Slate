import Foundation

public enum TaskCalendar {
    public static func tasksByDay(
        _ tasks: [TaskItem],
        calendar: Calendar = .current
    ) -> [Date: [TaskItem]] {
        var grouped: [Date: [TaskItem]] = [:]

        for task in tasks {
            guard let dueAt = task.dueAt else { continue }
            let day = calendar.startOfDay(for: dueAt)
            grouped[day, default: []].append(task)
        }

        for (day, dayTasks) in grouped {
            grouped[day] = dayTasks.sorted {
                if let lhsDue = $0.dueAt, let rhsDue = $1.dueAt, lhsDue != rhsDue {
                    return lhsDue < rhsDue
                }
                return $0.displayTitle.localizedCaseInsensitiveCompare($1.displayTitle) == .orderedAscending
            }
        }

        return grouped
    }

    public static func moveDueDate(
        _ task: TaskItem,
        to day: Date,
        calendar: Calendar = .current
    ) -> TaskItem? {
        guard let dueAt = task.dueAt else { return nil }

        let time = calendar.dateComponents([.hour, .minute, .second], from: dueAt)
        let targetDay = calendar.startOfDay(for: day)
        guard let movedDate = calendar.date(
            bySettingHour: time.hour ?? 0,
            minute: time.minute ?? 0,
            second: time.second ?? 0,
            of: targetDay
        ) else {
            return nil
        }

        var updated = task
        updated.dueAt = movedDate
        return updated
    }
}
