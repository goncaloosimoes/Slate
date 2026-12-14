import Foundation

public struct Tag: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var colorHex: String
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        colorHex: String = "#7A7DF0",
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var displayName: String {
        let trimmed = DomainRules.normalizedName(name)
        return trimmed.isEmpty ? "Untitled Tag" : trimmed
    }

    public func validate() throws {
        if DomainRules.normalizedName(name).isEmpty {
            throw DomainValidationError.emptyName
        }
    }
}

public struct TaskList: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var projectID: UUID
    public var name: String
    public var sortOrder: Double
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        projectID: UUID,
        name: String,
        sortOrder: Double = 0,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.projectID = projectID
        self.name = name
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var displayName: String {
        let trimmed = DomainRules.normalizedName(name)
        return trimmed.isEmpty ? "Untitled List" : trimmed
    }

    public func validate() throws {
        if DomainRules.normalizedName(name).isEmpty {
            throw DomainValidationError.emptyName
        }
    }
}
