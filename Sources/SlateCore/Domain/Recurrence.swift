import Foundation

public enum RecurrenceFrequency: String, CaseIterable, Codable, Sendable {
    case daily
    case weekly
    case monthly
    case yearly

    public var displayName: String {
        switch self {
        case .daily: "Daily"
        case .weekly: "Weekly"
        case .monthly: "Monthly"
        case .yearly: "Yearly"
        }
    }

    public var unitLabel: String {
        switch self {
        case .daily: "day"
        case .weekly: "week"
        case .monthly: "month"
        case .yearly: "year"
        }
    }

    public var calendarComponent: Calendar.Component {
        switch self {
        case .daily: .day
        case .weekly: .weekOfYear
        case .monthly: .month
        case .yearly: .year
        }
    }
}

public struct RecurrenceRule: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var taskID: UUID
    public var frequency: RecurrenceFrequency
    public var interval: Int
    /// Calendar weekday numbers (1 = Sunday in the Gregorian calendar). Used
    /// by weekly rules; an empty array means "same weekday as the due date".
    public var weekdays: [Int]
    public var endAt: Date?
    public var occurrenceCount: Int?
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        taskID: UUID,
        frequency: RecurrenceFrequency,
        interval: Int = 1,
        weekdays: [Int] = [],
        endAt: Date? = nil,
        occurrenceCount: Int? = nil,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.taskID = taskID
        self.frequency = frequency
        self.interval = max(1, interval)
        self.weekdays = Array(Set(weekdays.filter { (1...7).contains($0) })).sorted()
        self.endAt = endAt
        self.occurrenceCount = occurrenceCount
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func nextDate(after date: Date, calendar: Calendar = .current) -> Date? {
        guard interval >= 1 else { return nil }

        let next: Date?
        if frequency == .weekly && interval == 1 && !weekdays.isEmpty {
            next = nextWeeklyDate(after: date, calendar: calendar)
        } else {
            next = calendar.date(byAdding: frequency.calendarComponent, value: interval, to: date)
        }

        guard let next else { return nil }
        if let endAt, next > endAt { return nil }
        return next
    }

    /// Generates up to `count` upcoming recurrence dates after `date` for UI preview and testing.
    public func previewDates(startingFrom date: Date, count: Int = 5, calendar: Calendar = .current) -> [Date] {
        guard count > 0 else { return [] }
        let maxOccurrences = occurrenceCount.map { min(count, max(0, $0 - 1)) } ?? count
        var results: [Date] = []
        var cursor = date
        for _ in 0..<maxOccurrences {
            guard let next = nextDate(after: cursor, calendar: calendar) else { break }
            results.append(next)
            cursor = next
        }
        return results
    }

    public var summaryDescription: String {
        let base = interval == 1
            ? frequency.displayName
            : "Every \(interval) \(frequency.unitLabel)s"
        if frequency == .weekly && !weekdays.isEmpty {
            let symbols = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
            let names = weekdays.compactMap { (1...7).contains($0) ? symbols[$0 - 1] : nil }
            if !names.isEmpty {
                return "\(base) on \(names.joined(separator: ", "))"
            }
        }
        return base
    }

    public func validate() throws {
        if interval < 1 {
            throw DomainValidationError.invalidRecurrenceInterval
        }
        if let occurrenceCount, occurrenceCount < 1 {
            throw DomainValidationError.invalidRecurrenceInterval
        }
    }

    private func nextWeeklyDate(after date: Date, calendar: Calendar) -> Date? {
        let timeComponents = calendar.dateComponents([.hour, .minute, .second], from: date)
        let currentWeekday = calendar.component(.weekday, from: date)

        // Check if there is another selected weekday later in the same calendar week
        if let laterWeekday = weekdays.first(where: { $0 > currentWeekday }) {
            let deltaDays = laterWeekday - currentWeekday
            if let candidate = calendar.date(byAdding: .day, value: deltaDays, to: date) {
                return candidate
            }
        }

        // Otherwise advance `interval` weeks and pick the earliest selected weekday
        guard let targetWeekday = weekdays.first,
              let weekStart = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)),
              let futureWeekStart = calendar.date(byAdding: .weekOfYear, value: interval, to: weekStart) else {
            return nil
        }

        let futureStartWeekday = calendar.component(.weekday, from: futureWeekStart)
        var offset = targetWeekday - futureStartWeekday
        if offset < 0 { offset += 7 }
        guard let targetDay = calendar.date(byAdding: .day, value: offset, to: futureWeekStart) else {
            return nil
        }
        return calendar.date(
            bySettingHour: timeComponents.hour ?? 0,
            minute: timeComponents.minute ?? 0,
            second: timeComponents.second ?? 0,
            of: targetDay
        )
    }
}

public enum ReminderPermissionStatus: String, Sendable, Equatable {
    case notDetermined
    case denied
    case authorized
}

public enum ReminderAction: String, Sendable, Equatable {
    case completeTask
    case snooze15Minutes
    case snooze1Hour
}

public struct Reminder: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var taskID: UUID
    public var remindAt: Date
    public var deliveredAt: Date?
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        taskID: UUID,
        remindAt: Date,
        deliveredAt: Date? = nil,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.taskID = taskID
        self.remindAt = remindAt
        self.deliveredAt = deliveredAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var isPending: Bool { deliveredAt == nil }

    /// Notification identifiers are stable per task so rescheduling can replace
    /// an existing request rather than creating duplicates.
    public var notificationIdentifier: String {
        "slate.reminder.\(id.uuidString)"
    }

    public func validate(referenceDate: Date = .now) throws {
        if remindAt < referenceDate {
            throw DomainValidationError.invalidReminderDate
        }
    }
}
