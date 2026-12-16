import Testing
import SwiftData
import Foundation
import PDFKit
@testable import Paperlane

@MainActor
@Suite(.serialized)
struct DocumentStoreTests {

    /// In-memory store for tests. Returns the container too so the caller keeps it
    /// alive for the whole test body (avoids any teardown race / use-after-free).
    private func makeStore() throws -> (store: DocumentStore, container: ModelContainer) {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: ScannedDocument.self, configurations: config)
        let files = DocumentFileStore(
            directory: URL.temporaryDirectory.appending(path: "paperlane-store-\(UUID().uuidString)")
        )
        return (DocumentStore(context: container.mainContext, files: files), container)
    }

    @Test func saveThenListReturnsDocument() throws {
        let (store, container) = try makeStore()
        try withExtendedLifetime(container) {
            let data = PDFAssembler().assemble(images: [ImageFixtures.page("1")])
            let doc = try store.save(title: "Receipt", pdfData: data, pageCount: 1)
            let all = try store.all()
            #expect(all.count == 1)
            #expect(all.first?.title == "Receipt")
            #expect(all.first?.pageCount == 1)
            #expect(doc.fileSizeBytes == data.count)
        }
    }

    @Test func failedWriteLeavesLibraryEmptyAndCanBeRetried() throws {
        let (store, container) = try makeStore()
        try withExtendedLifetime(container) {
            let data = PDFAssembler().assemble(images: [ImageFixtures.page("1")])
            // A regular file at the directory path makes the first write fail.
            try Data().write(to: store.files.directory, options: .withoutOverwriting)
            #expect(throws: (any Error).self) {
                try store.save(title: "First", pdfData: data, pageCount: 1)
            }
            #expect(try store.all().isEmpty)
            try FileManager.default.removeItem(at: store.files.directory)
            let saved = try store.save(title: "Retry", pdfData: data, pageCount: 1)
            #expect(try store.all().count == 1)
            #expect(try store.files.read(fileName: saved.fileName) == data)
        }
    }

    @Test func failedMetadataSaveRemovesOnlyTheNewFile() throws {
        let (store, container) = try makeStore()
        let database = URL.temporaryDirectory.appending(path: "paperlane-metadata-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: database, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: database) }
        let url = database.appending(path: "test.store")
        do {
            let seed = ModelConfiguration(url: url, cloudKitDatabase: .none)
            _ = try ModelContainer(for: ScannedDocument.self, configurations: seed)
        }
        let config = ModelConfiguration(url: url, allowsSave: false, cloudKitDatabase: .none)
        let readOnly = try ModelContainer(for: ScannedDocument.self, configurations: config)
        let locked = DocumentStore(context: readOnly.mainContext, files: store.files)
        try withExtendedLifetime(container) {
            let data = PDFAssembler().assemble(images: [ImageFixtures.page("1")])
            try store.files.write(data, fileName: "existing.pdf")
            #expect(throws: (any Error).self) {
                try locked.save(title: "First", pdfData: data, pageCount: 1)
            }
            #expect(try locked.all().isEmpty)
            #expect(try FileManager.default.contentsOfDirectory(atPath: store.files.directory.path) == ["existing.pdf"])
            try store.save(title: "Retry", pdfData: data, pageCount: 1)
            #expect(try store.all().count == 1)
        }
    }

    @Test func renameUpdatesTitle() throws {
        let (store, container) = try makeStore()
        try withExtendedLifetime(container) {
            let data = PDFAssembler().assemble(images: [ImageFixtures.page("1")])
            let doc = try store.save(title: "Old", pdfData: data, pageCount: 1)
            try store.rename(doc, to: "New")
            #expect(try store.all().first?.title == "New")
        }
    }

    @Test func deleteRemovesFromLibraryAndDisk() throws {
        let (store, container) = try makeStore()
        try withExtendedLifetime(container) {
            let data = PDFAssembler().assemble(images: [ImageFixtures.page("1")])
            let doc = try store.save(title: "Temp", pdfData: data, pageCount: 1)
            let fileName = doc.fileName
            try store.delete(doc)
            #expect(try store.all().isEmpty)
            #expect(throws: (any Error).self) {
                try store.files.read(fileName: fileName)
            }
        }
    }

    @Test func setFavoritePersistsFlag() throws {
        let (store, container) = try makeStore()
        try withExtendedLifetime(container) {
            let data = PDFAssembler().assemble(images: [ImageFixtures.page("1")])
            let doc = try store.save(title: "Doc", pdfData: data, pageCount: 1)
            #expect(doc.isFavorite == false)
            try store.setFavorite(doc, true)
            #expect(try store.all().first?.isFavorite == true)
        }
    }

    @Test func duplicateCreatesIndependentCopy() throws {
        let (store, container) = try makeStore()
        try withExtendedLifetime(container) {
            let result = OCRService().makeSearchable(images: [ImageFixtures.page("PAPER CLIPS"), ImageFixtures.page("PENS")])
            let data = result.data
            let original = try store.save(title: "Report", pdfData: data, pageCount: 2,
                                          ocrText: result.text, folderID: UUID(), tags: ["Supplies"])
            let copy = try store.duplicate(original)
            #expect(try store.all().count == 2)
            #expect(copy.fileName != original.fileName)
            #expect(copy.pageCount == original.pageCount)
            #expect(copy.folderID == original.folderID)
            #expect(copy.tags == original.tags)
            let matches = LibraryArranging.arrange([copy], sort: .newest, query: "clips", folderID: original.folderID)
            #expect(matches.count == 1)
            #expect(try store.files.read(fileName: copy.fileName).count == data.count)
        }
    }

    @Test func deletingAPageRemovesItsTextFromSearchAndCopies() throws {
        let (store, container) = try makeStore()
        try withExtendedLifetime(container) {
            let doc = try store.saveScan(title: "Notes", images: [ImageFixtures.page("ALPHA"), ImageFixtures.page("BRAVO")])
            let original = try store.files.read(fileName: doc.fileName)
            #expect(doc.ocrText.contains("BRAVO"))
            let updated = try #require(PDFPageEditor().deletePage(original, at: 1))
            try store.replace(doc, withData: updated, pageCount: 1)
            #expect(doc.ocrText.contains("ALPHA"))
            #expect(!doc.ocrText.contains("BRAVO"))
            let copy = try store.duplicate(doc)
            #expect(copy.ocrText == doc.ocrText)
            #expect(LibraryArranging.arrange([doc, copy], sort: .newest, query: "BRAVO").isEmpty)
            // A document edited by an older release may still have stale metadata.
            doc.ocrText = "BRAVO"
            let legacyCopy = try store.duplicate(doc)
            #expect(!legacyCopy.ocrText.contains("BRAVO"))
        }
    }

    @Test func corruptReplacementPreservesOriginalFileAndIndex() throws {
        let (store, container) = try makeStore()
        try withExtendedLifetime(container) {
            let doc = try store.saveScan(title: "Travel", images: [ImageFixtures.page("TICKET")])
            let name = doc.fileName, original = try store.files.read(fileName: name)
            #expect(throws: (any Error).self) {
                try store.replace(doc, withData: Data(), pageCount: 1)
            }
            #expect(doc.fileName == name)
            #expect(try store.files.read(fileName: name) == original)
            #expect(doc.ocrText.contains("TICKET"))
        }
    }

    @Test func rotateChangesStoredPageOrientation() throws {
        let (store, container) = try makeStore()
        try withExtendedLifetime(container) {
            let data = PDFAssembler().assemble(images: [ImageFixtures.page("1")])
            let doc = try store.save(title: "Rot", pdfData: data, pageCount: 1)
            let before = PDFDocument(data: try store.files.read(fileName: doc.fileName))!.page(at: 0)!.rotation
            try store.rotate(doc)
            let after = PDFDocument(data: try store.files.read(fileName: doc.fileName))!.page(at: 0)!.rotation
            #expect(after == (before + 90) % 360)
            #expect(doc.pageCount == 1)
        }
    }

    @Test func saveScanIndexesOcrTextAndIsSearchable() throws {
        let (store, container) = try makeStore()
        try withExtendedLifetime(container) {
            let pages = [ImageFixtures.page("INVOICE TOTAL DUE", size: CGSize(width: 800, height: 400))]
            let doc = try store.saveScan(title: "Scan", images: pages)
            #expect(doc.pageCount == 1)
            #expect(!doc.ocrText.isEmpty)   // text indexed for free in-document search
            let pdf = PDFDocument(data: try store.files.read(fileName: doc.fileName))
            #expect((pdf?.string ?? "").isEmpty == false)   // selectable OCR layer present
        }
    }
}
