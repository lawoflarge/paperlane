import Testing
import Foundation
@testable import Paperlane

struct DocumentFileStoreTests {

    private func tempStore() -> DocumentFileStore {
        let dir = URL.temporaryDirectory.appending(path: "paperlane-files-\(UUID().uuidString)")
        return DocumentFileStore(directory: dir)
    }

    @Test func writeThenReadRoundTrips() throws {
        let store = tempStore()
        let data = Data("hello pdf".utf8)
        try store.write(data, fileName: "a.pdf")
        #expect(try store.read(fileName: "a.pdf") == data)
    }

    @Test func localizedDatesInExportNamesDoNotCreateSubdirectories() throws {
        let title = "发票 \(UUID())"
        let data = Data("办公用品".utf8)
        let export = try DocumentFileStore.TemporaryExport(data, named: "\(title) 23/12/2026.txt")
        defer { export.remove() }
        #expect(export.url.lastPathComponent == "\(title) 23-12-2026.txt")
        #expect(try Data(contentsOf: export.url) == data)
    }

    @Test func pendingExportsDoNotOverwriteEachOther() throws {
        let first = try DocumentFileStore.TemporaryExport(Data([1]), named: "A/B.pdf")
        defer { first.remove() }
        let second = try DocumentFileStore.TemporaryExport(Data([2]), named: "A-B.pdf")
        defer { second.remove() }
        #expect(first.url != second.url)
        #expect(first.url.lastPathComponent == second.url.lastPathComponent)
        #expect(try Data(contentsOf: first.url) == Data([1]))
        first.remove()
        #expect(!FileManager.default.fileExists(atPath: first.url.deletingLastPathComponent().path))
        #expect(try Data(contentsOf: second.url) == Data([2]))
    }

    @Test(arguments: ["txt", "docx", "jpg", "png", "pdf"])
    func longChineseExportNamesPreserveWholeCharactersAndExtension(_ ext: String) throws {
        let title = String(repeating: "发票📄", count: 100)
        let export = try DocumentFileStore.TemporaryExport(Data([3]), named: "\(title).\(ext)")
        defer { export.remove() }
        #expect(export.url.lastPathComponent.utf8.count <= 255)
        #expect(export.url.pathExtension == ext)
        #expect(title.hasPrefix(export.url.deletingPathExtension().lastPathComponent))
        #expect(try Data(contentsOf: export.url) == Data([3]))
    }

    @Test func exportReportsAnUnavailableDestination() throws {
        let file = URL.temporaryDirectory.appending(component: UUID().uuidString)
        try Data([4]).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(throws: (any Error).self) {
            try DocumentFileStore.TemporaryExport(Data([5]), named: "发票.pdf", in: file)
        }
        #expect(try Data(contentsOf: file) == Data([4]))
    }

    @Test func deleteRemovesFile() throws {
        let store = tempStore()
        try store.write(Data([1, 2, 3]), fileName: "b.pdf")
        try store.delete(fileName: "b.pdf")
        #expect(throws: (any Error).self) {
            try store.read(fileName: "b.pdf")
        }
    }
}
