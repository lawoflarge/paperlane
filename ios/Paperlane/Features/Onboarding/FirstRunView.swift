import SwiftUI

struct FirstRunView: View {
    enum Action { case scan, photos }

    @Environment(\.dismiss) private var dismiss
    let onChoose: (Action) -> Void

    var body: some View {
        VStack(spacing: 8) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Image(systemName: "doc.text.viewfinder")
                        .font(.system(size: 44, weight: .light))
                        .foregroundStyle(PaperTheme.accent)
                    Text("Make a searchable PDF")
                        .font(.serif(34, .bold))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    feature("doc.on.doc", "One file, in order",
                            "Scan a stack or choose up to \(PhotoImport.limit) photos. Crop and arrange the pages before saving.")
                    feature("magnifyingglass", "Find it again",
                            "Search for a word inside a scan, even if you forgot the file name.")
                    feature("lock.shield", "On your device",
                            "Paperlane recognizes text on your device. No account or watermark.")
                    Text("Free with ads. Pro is an optional one-time purchase.")
                        .font(.footnote)
                        .foregroundStyle(PaperTheme.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 28)
                .padding(.vertical, 32)
            }
            Button { choose(.scan) } label: {
                Label("Scan with camera", systemImage: "viewfinder")
                    .font(.headline)
                    .foregroundStyle(PaperTheme.scanButtonGlyph)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(RoundedRectangle(cornerRadius: 18).fill(PaperTheme.accent))
            }
            .buttonStyle(InkPressButtonStyle())
            Button { choose(.photos) } label: {
                Label("Photos to PDF", systemImage: "photo.on.rectangle")
                    .font(.headline)
                    .foregroundStyle(PaperTheme.accent)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(PaperTheme.accentWash, in: RoundedRectangle(cornerRadius: 18))
            }
            Button("Open library") { dismiss() }
                .font(.subheadline)
                .foregroundStyle(PaperTheme.inkSecondary)
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
        .foregroundStyle(PaperTheme.inkPrimary)
        .background(PaperTheme.surface.ignoresSafeArea().paperGrain())
    }

    private func choose(_ action: Action) {
        onChoose(action)
        dismiss()
    }

    private func feature(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(PaperTheme.accent)
                .frame(width: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(PaperTheme.inkSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
