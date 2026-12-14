import Foundation

public struct NoteFolder: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var parentID: UUID?
    public var sortOrder: Double
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        parentID: UUID? = nil,
        sortOrder: Double = 0,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.parentID = parentID
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var displayName: String {
        let trimmed = DomainRules.normalizedName(name)
        return trimmed.isEmpty ? "Untitled Folder" : trimmed
    }

    public func validate() throws {
        if DomainRules.normalizedName(name).isEmpty {
            throw DomainValidationError.emptyName
        }
    }
}

public struct NoteFolderTree: Identifiable, Hashable, Sendable {
    public var folder: NoteFolder
    public var children: [NoteFolderTree]
    public var noteCount: Int

    public var id: UUID { folder.id }

    public init(folder: NoteFolder, children: [NoteFolderTree] = [], noteCount: Int = 0) {
        self.folder = folder
        self.children = children
        self.noteCount = noteCount
    }

    /// Builds a deterministic parent/child tree from a flat folder list. Folders
    /// whose parent is missing are surfaced at the root so no data is hidden.
    public static func build(from folders: [NoteFolder], noteCounts: [UUID: Int] = [:]) -> [NoteFolderTree] {
        let grouped = Dictionary(grouping: folders, by: \.parentID)
        let knownIDs = Set(folders.map(\.id))

        func nodes(parentID: UUID?, visited: Set<UUID>) -> [NoteFolderTree] {
            (grouped[parentID] ?? [])
                .filter { !visited.contains($0.id) }
                .sorted {
                    if $0.sortOrder == $1.sortOrder {
                        return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
                    }
                    return $0.sortOrder < $1.sortOrder
                }
                .map { folder in
                    NoteFolderTree(
                        folder: folder,
                        children: nodes(parentID: folder.id, visited: visited.union([folder.id])),
                        noteCount: noteCounts[folder.id] ?? 0
                    )
                }
        }

        let roots = nodes(parentID: nil, visited: [])
        let orphaned = folders
            .filter { folder in
                guard let parentID = folder.parentID else { return false }
                return !knownIDs.contains(parentID)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            .map { NoteFolderTree(folder: $0, noteCount: noteCounts[$0.id] ?? 0) }

        let rootIDs = Set(roots.map(\.id))
        return roots + orphaned.filter { !rootIDs.contains($0.id) }
    }

    /// Flattened depth-first list useful for pickers and move menus.
    public func flattened(depth: Int = 0) -> [(folder: NoteFolder, depth: Int)] {
        [(folder, depth)] + children.flatMap { $0.flattened(depth: depth + 1) }
    }
}

public struct Note: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var title: String
    public var bodyMarkdown: String
    public var folderID: UUID?
    public var projectID: UUID?
    public var isFavorite: Bool
    public var isInbox: Bool
    public var createdAt: Date
    public var updatedAt: Date
    public var taskIDs: [UUID]
    public var attachmentIDs: [UUID]

    public init(
        id: UUID = UUID(),
        title: String,
        bodyMarkdown: String = "",
        folderID: UUID? = nil,
        projectID: UUID? = nil,
        isFavorite: Bool = false,
        isInbox: Bool = false,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        taskIDs: [UUID] = [],
        attachmentIDs: [UUID] = []
    ) {
        self.id = id
        self.title = title
        self.bodyMarkdown = bodyMarkdown
        self.folderID = folderID
        self.projectID = projectID
        self.isFavorite = isFavorite
        self.isInbox = isInbox
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.taskIDs = taskIDs
        self.attachmentIDs = attachmentIDs
    }

    /// Notes may legitimately be untitled while being written. The first
    /// non-empty Markdown line is used as a fallback in lists.
    public var displayTitle: String {
        let trimmed = DomainRules.normalizedTitle(title)
        if !trimmed.isEmpty { return trimmed }

        let firstLine = bodyMarkdown
            .split(whereSeparator: \.isNewline)
            .first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) ?? ""
        let cleaned = firstLine
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "^#{1,6}\\s*", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? "Untitled Note" : cleaned
    }

    public var excerpt: String {
        let stripped = bodyMarkdown
            .replacingOccurrences(of: "```", with: "")
            .replacingOccurrences(of: "#", with: "")
            .replacingOccurrences(of: "*", with: "")
            .replacingOccurrences(of: "- [ ] ", with: "")
            .replacingOccurrences(of: "- [x] ", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(stripped.prefix(180))
    }

    public var wordCount: Int {
        bodyMarkdown.split { $0.isWhitespace || $0.isNewline }.count
    }
}
