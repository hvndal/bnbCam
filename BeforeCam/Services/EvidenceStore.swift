import Foundation

/// Stores original evidence files in the app container (not the Photos library).
/// Files are written once and never edited.
final class EvidenceStore {
    static let shared = EvidenceStore()

    let directory: URL

    init(directory: URL? = nil) {
        if let directory {
            self.directory = directory
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            self.directory = base.appendingPathComponent("Evidence", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = false
        var dir = self.directory
        try? dir.setResourceValues(values)
    }

    func url(for fileName: String) -> URL {
        directory.appendingPathComponent(fileName, isDirectory: false)
    }

    /// Writes new bytes. Refuses to overwrite an existing file.
    @discardableResult
    func write(_ data: Data, fileName: String) throws -> URL {
        let url = url(for: fileName)
        guard !FileManager.default.fileExists(atPath: url.path) else {
            throw CocoaError(.fileWriteFileExists)
        }
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return url
    }

    /// Moves a recorded file (for example a video) into the store.
    @discardableResult
    func move(from source: URL, fileName: String) throws -> URL {
        let url = url(for: fileName)
        try FileManager.default.moveItem(at: source, to: url)
        return url
    }

    func delete(fileName: String) {
        try? FileManager.default.removeItem(at: url(for: fileName))
    }

    /// Removes every file that belongs to a capture: the proof copy and, when present, the untouched original.
    func deleteFiles(of capture: Capture) {
        delete(fileName: capture.fileName)
        if let original = capture.originalFileName {
            delete(fileName: original)
        }
    }
}
