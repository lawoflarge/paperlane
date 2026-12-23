import Foundation

/// Local-first PDF file storage. The on-device library is the source of truth;
/// iCloud / cloud export is an explicit, opt-in user action (never the only copy).
/// Injectable directory so the whole pipeline is testable on a temp folder.
struct DocumentFileStore {
    let directory: URL

    init(directory: URL) {
        self.directory = directory
    }

    /// The production store under Application Support.
    static func defaultStore() -> DocumentFileStore {
        let base = URL.applicationSupportDirectory
            .appending(path: "ScannedDocuments", directoryHint: .isDirectory)
        return DocumentFileStore(directory: base)
    }

    func fileURL(_ fileName: String) -> URL {
        directory.appending(path: fileName, directoryHint: .notDirectory)
    }

    /// Keep a share's display name independent of other pending exports.
    struct TemporaryExport: Identifiable, Sendable {
        let url: URL
        var id: URL { url }

        init(_ data: Data, named name: String, in directory: URL = .temporaryDirectory) throws {
            let clean = name.replacingOccurrences(of: "/", with: "-")
            guard !clean.contains("\0"), let dot = clean.lastIndex(of: ".") else {
                throw CocoaError(.fileWriteInvalidFileName)
            }
            // Keep the extension and whole characters within a 255-byte filename.
            let suffix = clean[dot...]
            var remaining = 255 - suffix.utf8.count
            let stem = clean[..<dot].prefix { character in
                remaining -= character.utf8.count
                return remaining >= 0
            }
            guard !stem.isEmpty, suffix.count > 1 else { throw CocoaError(.fileWriteInvalidFileName) }
            let folder = directory.appending(component: UUID().uuidString, directoryHint: .isDirectory)
            url = folder.appending(component: String(stem) + suffix, directoryHint: .notDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
            do {
                try data.write(to: url, options: .atomic)
            } catch {
                remove()
                throw error
            }
        }

        func remove() {
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
        }
    }

    private func ensureDirectory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    @discardableResult
    func write(_ data: Data, fileName: String) throws -> URL {
        try ensureDirectory()
        let url = fileURL(fileName)
        try data.write(to: url, options: .atomic)
        return url
    }

    func read(fileName: String) throws -> Data {
        try Data(contentsOf: fileURL(fileName))
    }

    func delete(fileName: String) throws {
        let url = fileURL(fileName)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }
}
