import Foundation

public struct Project: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var summary: String
    public var iconName: String
    public var accentHex: String
    public var isArchived: Bool
    public var completedAt: Date?
    public var sortOrder: Double
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        summary: String = "",
        iconName: String = "square.stack.3d.up",
        accentHex: String = "#7A7DF0",
        isArchived: Bool = false,
        completedAt: Date? = nil,
        sortOrder: Double = 0,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        self.iconName = iconName
        self.accentHex = accentHex
        self.isArchived = isArchived
        self.completedAt = completedAt
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var displayName: String {
        let trimmed = DomainRules.normalizedName(name)
        return trimmed.isEmpty ? "Untitled Project" : trimmed
    }

    public func validate() throws {
        if DomainRules.normalizedName(name).isEmpty {
            throw DomainValidationError.emptyName
        }
    }
}
