import Foundation

public enum DomainValidationError: LocalizedError, Equatable {
    case emptyTitle
    case emptyName
    case invalidRecurrenceInterval
    case invalidReminderDate
    case invalidAttachmentPath

    public var errorDescription: String? {
        switch self {
        case .emptyTitle: "A title is required."
        case .emptyName: "A name is required."
        case .invalidRecurrenceInterval: "A recurrence interval must be at least one."
        case .invalidReminderDate: "A reminder must be scheduled in the future."
        case .invalidAttachmentPath: "The attachment path is invalid."
        }
    }
}

public enum DomainRules {
    public static func normalizedTitle(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func normalizedName(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public extension Calendar {
    /// A timezone-aware, half-open interval for the calendar day containing `date`.
    func dayInterval(containing date: Date) -> DateInterval {
        let start = startOfDay(for: date)
        let end = self.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        return DateInterval(start: start, end: end)
    }

    func weekInterval(containing date: Date, firstWeekday: Int? = nil) -> DateInterval {
        var calendar = self
        if let firstWeekday {
            calendar.firstWeekday = firstWeekday
        }
        let components = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        let start = calendar.date(from: components) ?? calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .weekOfYear, value: 1, to: start) ?? start.addingTimeInterval(604_800)
        return DateInterval(start: start, end: end)
    }

}

public extension Date {
    /// A stable identifier-friendly timestamp used by persistence adapters.
    var persistenceTimestamp: Double { timeIntervalSince1970 }

    static func fromPersistenceTimestamp(_ value: Double) -> Date {
        Date(timeIntervalSince1970: value)
    }
}
