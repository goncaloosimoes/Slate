import Foundation
import Testing
@testable import SlateCore

@Suite("Domain value rules")
struct DomainValueRuleTests {
    @Test("Names and titles are normalized without losing content")
    func normalization() {
        #expect(DomainRules.normalizedTitle("  A task \n") == "A task")
        #expect(DomainRules.normalizedName("\n  A project ") == "A project")
    }

    @Test("Priority ordering is deterministic")
    func priorityOrdering() {
        let sorted = [TaskPriority.high, .none, .medium, .low].sorted()
        #expect(sorted == [.none, .low, .medium, .high])
    }

    @Test("Recurring rules never return a date beyond their end")
    func recurrenceEndBoundary() {
        let calendar = TestSupport.calendar()
        let start = TestSupport.date(2026, 7, 1)
        let rule = RecurrenceRule(
            taskID: UUID(),
            frequency: .monthly,
            interval: 1,
            endAt: TestSupport.date(2026, 7, 15)
        )
        #expect(rule.nextDate(after: start, calendar: calendar) == nil)
    }
}
