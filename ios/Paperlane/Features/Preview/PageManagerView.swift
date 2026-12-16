import SwiftUI
import SwiftData
import PDFKit
import PhotosUI

/// Page-level editing (free): reorder by drag, swipe to delete, add a page from
/// Photos. Edits apply to the document's PDF bytes via `PDFPageEditor` and persist
/// through `DocumentStore.replace`.
struct PageManagerView: View {
    let document: ScannedDocument
    let files: DocumentFileStore
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var pages: [UIImage] = []
    @State private var photoItem: PhotosPickerItem?
    @State private var editFailed = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(pages.enumerated()), id: \.offset) { index, image in
                    HStack(spacing: 14) {
                        Image(uiImage: image)
                            .resizable().scaledToFit()
                            .frame(width: 52, height: 70)
                            .background(PaperTheme.card)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(PaperTheme.cardEdge, lineWidth: 0.5))
                        Text("Page \(index + 1)")
                            .font(.system(size: 15)).foregroundStyle(PaperTheme.inkPrimary)
                        Spacer()
                    }
                }
                .onMove(perform: move)
                .onDelete(perform: delete)
            }
            .listStyle(.plain)
            .navigationTitle("Pages")
            .navigationBarTitleDisplayMode(.inline)
            .tint(PaperTheme.accent)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
                ToolbarItem(placement: .bottomBar) {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label("Add page", systemImage: "plus")
                    }
                }
            }
            .onAppear(perform: loadThumbnails)
            .disabled(photoItem != nil)
            .overlay {
                if photoItem != nil {
                    ProgressView("Adding page…")
                        .padding(20)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .task(id: photoItem) { await addPage() }
            .alert("Couldn’t update the PDF", isPresented: $editFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Your last saved version is unchanged. Check storage and try again.")
            }
        }
        .interactiveDismissDisabled(photoItem != nil)
    }

    private func loadThumbnails() {
        guard let data = try? files.read(fileName: document.fileName),
              let pdf = PDFDocument(data: data) else { return }
        pages = (0..<pdf.pageCount).compactMap { pdf.page(at: $0) }
            .map { $0.thumbnail(of: CGSize(width: 160, height: 220), for: .mediaBox) }
    }

    private func move(from source: IndexSet, to destination: Int) {
        guard source.count == 1, let from = source.first,
              let data = try? files.read(fileName: document.fileName) else { editFailed = true; return }
        let toIndex = from < destination ? destination - 1 : destination
        guard let newData = PDFPageEditor().reorder(data, from: from, to: toIndex),
              persist(newData, pageCount: pages.count) else { editFailed = true; return }
        pages.move(fromOffsets: source, toOffset: destination)
    }

    private func delete(_ offsets: IndexSet) {
        guard pages.count > 1 else { return }
        guard offsets.count == 1, let index = offsets.first,
              let data = try? files.read(fileName: document.fileName),
              let newData = PDFPageEditor().deletePage(data, at: index),
              persist(newData, pageCount: pages.count - 1) else { editFailed = true; return }
        pages.remove(atOffsets: offsets)
    }

    private func addPage() async {
        guard let item = photoItem else { return }
        defer { photoItem = nil }
        do {
            let images = try await PhotoImport.load([item])
            let pageData = await Task.detached(priority: .userInitiated) {
                OCRService().makeSearchablePDF(images: images)
            }.value
            try Task.checkCancellation()
            let base = try files.read(fileName: document.fileName)
            guard let data = PDFPageEditor().append(pageData, to: base),
                  persist(data, pageCount: document.pageCount + 1) else { editFailed = true; return }
            loadThumbnails()
        } catch {
            if !Task.isCancelled { editFailed = true }
        }
    }

    private func persist(_ data: Data, pageCount: Int) -> Bool {
        do {
            try DocumentStore(context: context, files: files).replace(document, withData: data, pageCount: pageCount)
            return true
        } catch {
            return false
        }
    }
}
