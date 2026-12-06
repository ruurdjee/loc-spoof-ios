import Foundation
import LocSpoofCore

/// Stores the imported pairing file inside the app container.
enum PairingStore {
    static var fileURL: URL {
        URL.applicationSupportDirectory.appendingPathComponent("pairing.plist")
    }

    static var exists: Bool {
        FileManager.default.fileExists(atPath: fileURL.path)
    }

    enum ImportError: LocalizedError {
        case unreadable(String)
        case invalid(PairingFileCheck.Problem)

        var errorDescription: String? {
            switch self {
            case .unreadable(let detail): return "Het bestand kon niet gelezen worden: \(detail)"
            case .invalid(let problem): return problem.errorDescription
            }
        }
    }

    /// Copies a file picked in the Files app (security-scoped URL) into the container.
    static func importFile(from pickedURL: URL) throws {
        let accessing = pickedURL.startAccessingSecurityScopedResource()
        defer { if accessing { pickedURL.stopAccessingSecurityScopedResource() } }

        let data: Data
        do {
            data = try Data(contentsOf: pickedURL)
        } catch {
            throw ImportError.unreadable(error.localizedDescription)
        }
        if let problem = PairingFileCheck.validate(data) {
            throw ImportError.invalid(problem)
        }

        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Credentials: keep them protected while the device is locked-until-first-unlock.
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func delete() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
