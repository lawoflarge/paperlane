import SwiftUI
import SwiftData

@MainActor
@Observable
final class CapturedBatch: Identifiable {
    let id = UUID()
    var pages: ScanPages
    var mode: ImageEnhancer.Mode = .original
    var saving = false
    var saveFailed = false

    init(images: [UIImage]) {
        pages = ScanPages(images)
    }

    /// When the lock screen replaces the library, SwiftUI can clear its sheet
    /// binding. Only a dismissal from the unlocked library should discard a draft.
    static func presentation(_ draft: Binding<CapturedBatch?>, appLock: AppLock) -> Binding<CapturedBatch?> {
        Binding(
            get: { appLock.state == .unlocked ? draft.wrappedValue : nil },
            set: { if appLock.state == .unlocked { draft.wrappedValue = $0 } }
        )
    }
}

/// Review each page before applying the chosen filter to the entire PDF.
struct ReviewScanView: View {
    @Bindable var draft: CapturedBatch
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var showCrop = false
    @State private var confirmRemoval = false
    private let enhancer = ImageEnhancer()
    let onSaved: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if let current = draft.pages.current {
                    Image(uiImage: enhancer.apply(draft.mode, to: current))
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(12)
                        .background(PaperTheme.card, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(PaperTheme.cardEdge, lineWidth: 0.5))
                        .padding(.horizontal, 20)
                        .accessibilityLabel("Preview of page \(draft.pages.index + 1)")
                }
                if draft.pages.images.count > 1 {
                    pageControls
                    Text("Filter for all pages")
                        .font(.caption)
                        .foregroundStyle(PaperTheme.inkSecondary)
                }
                filterStrip
            }
            .disabled(draft.saving)
            .padding(.vertical, 12)
            .background(PaperTheme.surface.ignoresSafeArea().paperGrain())
            .navigationTitle("Review scan")
            .navigationBarTitleDisplayMode(.inline)
            .tint(PaperTheme.accent)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() }.disabled(draft.saving) }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { save() }.fontWeight(.semibold).disabled(draft.saving || draft.pages.images.isEmpty)
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    Button { showCrop = true } label: { Label("Crop", systemImage: "crop") }
                        .disabled(draft.saving || draft.pages.images.isEmpty)
                    if draft.pages.images.count > 1 {
                        Spacer()
                        Button { draft.pages.move(by: -1) } label: {
                            Label("Move page earlier", systemImage: "arrow.backward")
                        }
                        .disabled(draft.saving || !draft.pages.hasPrevious)
                        Button { draft.pages.move(by: 1) } label: {
                            Label("Move page later", systemImage: "arrow.forward")
                        }
                        .disabled(draft.saving || !draft.pages.hasNext)
                        Spacer()
                        Button(role: .destructive) { confirmRemoval = true } label: {
                            Label("Remove page", systemImage: "trash")
                        }
                        .disabled(draft.saving)
                        .confirmationDialog("Remove page \(draft.pages.index + 1) from this PDF?",
                                            isPresented: $confirmRemoval, titleVisibility: .visible) {
                            Button("Remove from PDF", role: .destructive) { draft.pages.removeCurrent() }
                        }
                    }
                }
            }
            .sheet(isPresented: $showCrop) {
                if let current = draft.pages.current {
                    CropEditorView(image: current) { draft.pages.replaceCurrent(with: $0) }
                }
            }
            .overlay {
                if draft.saving {
                    ProgressView("Making a searchable PDF…")
                        .padding(22)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                }
            }
            .alert("Couldn’t save the PDF", isPresented: $draft.saveFailed) {
                Button("Try again") { save() }
                Button("Keep editing", role: .cancel) {}
            } message: {
                Text("Your pages are still here. Check your available storage and try again.")
            }
        }
        .interactiveDismissDisabled(draft.saving)
    }

    private var pageControls: some View {
        HStack(spacing: 16) {
            Button { draft.pages.select(draft.pages.index - 1) } label: {
                Image(systemName: "chevron.backward").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Previous page")
            .disabled(!draft.pages.hasPrevious)
            Text("Page \(draft.pages.index + 1) of \(draft.pages.images.count)")
                .font(.subheadline.weight(.semibold).monospacedDigit())
            Button { draft.pages.select(draft.pages.index + 1) } label: {
                Image(systemName: "chevron.forward").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Next page")
            .disabled(!draft.pages.hasNext)
        }
    }

    private var filterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(ImageEnhancer.Mode.allCases) { option in
                    Button { draft.mode = option } label: {
                        VStack(spacing: 6) {
                            Image(systemName: option.systemImage).font(.system(size: 19))
                            Text(option.label).font(.caption2.weight(.medium))
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(draft.mode == option ? PaperTheme.accent : PaperTheme.inkSecondary)
                        .padding(.horizontal, 8)
                        .frame(minWidth: 66, minHeight: 62)
                        .background(draft.mode == option ? PaperTheme.accentWash : PaperTheme.card,
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(draft.mode == option ? PaperTheme.accent : PaperTheme.cardEdge,
                                          lineWidth: draft.mode == option ? 1 : 0.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(option.label)
                    .accessibilityAddTraits(draft.mode == option ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func save() {
        guard !draft.saving, !draft.pages.images.isEmpty else { return }
        draft.saving = true
        let filter = draft.mode
        let images = draft.pages.images
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                OCRService().makeSearchable(images: images, filter: filter)
            }.value
            defer { draft.saving = false }
            do {
                try DocumentStore(context: context).save(
                    title: AutoNamer.suggest(ocrText: result.text),
                    pdfData: result.data,
                    pageCount: images.count,
                    ocrText: result.text
                )
                onSaved()
            } catch {
                draft.saveFailed = true
            }
        }
    }
}
