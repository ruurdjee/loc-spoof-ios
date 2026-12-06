import Foundation

public struct Favorite: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var coordinate: Coordinate
    public var createdAt: Date

    public init(id: UUID = UUID(), name: String, coordinate: Coordinate, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.coordinate = coordinate
        self.createdAt = createdAt
    }
}

public enum FavoritesError: LocalizedError, Equatable {
    case emptyName
    case nameTooLong(max: Int)
    case duplicateName(String)

    public var errorDescription: String? {
        switch self {
        case .emptyName:
            return "Geef de favoriet een naam."
        case .nameTooLong(let max):
            return "De naam is te lang (maximaal \(max) tekens)."
        case .duplicateName(let name):
            return "Er bestaat al een favoriet met de naam \"\(name)\"."
        }
    }
}

/// Keeps favorites in a JSON file. Not thread-safe: use it from one thread (the main thread in the app).
public final class FavoritesStore {
    public static let maxNameLength = 60

    public private(set) var favorites: [Favorite] = []
    private let fileURL: URL

    /// Loads existing favorites from `fileURL`. A missing file means an empty list;
    /// an unreadable file is kept aside as `<name>.corrupt` so nothing is silently lost.
    public init(fileURL: URL) {
        self.fileURL = fileURL
        load()
    }

    @discardableResult
    public func add(name rawName: String, coordinate: Coordinate, date: Date = Date()) throws -> Favorite {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw FavoritesError.emptyName }
        guard name.count <= Self.maxNameLength else { throw FavoritesError.nameTooLong(max: Self.maxNameLength) }
        guard !favorites.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
            throw FavoritesError.duplicateName(name)
        }
        let favorite = Favorite(name: name, coordinate: coordinate, createdAt: date)
        favorites.append(favorite)
        try save()
        return favorite
    }

    public func remove(id: UUID) throws {
        favorites.removeAll { $0.id == id }
        try save()
    }

    public func favorite(id: UUID) -> Favorite? {
        favorites.first { $0.id == id }
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else {
            favorites = []
            return
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([Favorite].self, from: data) {
            favorites = decoded.sorted { $0.createdAt < $1.createdAt }
        } else {
            let backup = fileURL.appendingPathExtension("corrupt")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.moveItem(at: fileURL, to: backup)
            favorites = []
        }
    }

    private func save() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(favorites)
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: .atomic)
    }
}
