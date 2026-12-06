import Foundation
import LocSpoofCore

/// Downloads and stores the Developer Disk Image files in the app container.
enum DDIFiles {
    static var rootDirectory: URL {
        URL.applicationSupportDirectory.appendingPathComponent("DDI", isDirectory: true)
    }

    static func directory(for method: DDIMountMethod) -> URL {
        rootDirectory.appendingPathComponent(method.directoryName, isDirectory: true)
    }

    static func fileURL(_ name: String, method: DDIMountMethod) -> URL {
        directory(for: method).appendingPathComponent(name)
    }

    static func areReady(for method: DDIMountMethod) -> Bool {
        method.fileNames.allSatisfy { name in
            let url = fileURL(name, method: method)
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            return size > 0
        }
    }

    /// Downloads missing files synchronously. Must be called off the main thread.
    static func ensureDownloaded(for method: DDIMountMethod, progress: (String) -> Void) throws {
        let directory = directory(for: method)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        for name in method.fileNames {
            let destination = fileURL(name, method: method)
            let size = (try? destination.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            if size > 0 { continue }
            progress("\(method.displayName) downloaden: \(name)…")
            try download(method.remoteURL(for: name), to: destination)
        }
    }

    private static func download(_ url: URL, to destination: URL) throws {
        let semaphore = DispatchSemaphore(value: 0)
        var failure: Error?

        let task = URLSession.shared.downloadTask(with: url) { tempURL, response, error in
            defer { semaphore.signal() }
            if let error {
                failure = error
                return
            }
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode), let tempURL else {
                let status = (response as? HTTPURLResponse)?.statusCode ?? -1
                failure = SessionError(stage: .ddiDownload, message: "HTTP \(status) voor \(url.lastPathComponent)")
                return
            }
            do {
                // The temp file disappears after this handler returns, so move it now.
                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }
                try FileManager.default.moveItem(at: tempURL, to: destination)
            } catch {
                failure = error
            }
        }
        task.resume()
        semaphore.wait()

        if let failure {
            if let sessionError = failure as? SessionError { throw sessionError }
            throw SessionError(stage: .ddiDownload, message: "\(url.lastPathComponent): \(failure.localizedDescription)")
        }
    }
}
