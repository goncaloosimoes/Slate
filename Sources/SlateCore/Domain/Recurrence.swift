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
        self.weekdays = Array(Set(weekdays)).sorted()
        self.endAt = endAt
        self.occurrenceCount = occurrenceCount
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func nextDate(after date: Date, calendar: Calendar = .current) -> Date? {
        guard interval >= 1 else { return nil }
        let next = calendar.date(byAdding: frequency.calendarComponent, value: interval, to: date)
        guard let next else { return nil }
        if let endAt, next > endAt { return nil }
        return next
    }

    public func validate() throws {
        if interval < 1 {
            throw DomainValidationError.invalidRecurrenceInterval
        }
        if let occurrenceCount, occurrenceCount < 1 {
            throw DomainValidationError.invalidRecurrenceInterval
        }
    }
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
