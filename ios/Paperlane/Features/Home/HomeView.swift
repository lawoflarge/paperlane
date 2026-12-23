import SwiftUI
import SwiftData
import PhotosUI
import StoreReviewSupport

/// Home screen: a giant Scan button (<=1 tap to capture) over a local-first library.
struct HomeView: View {
    static let isScreenshotRun = ProcessInfo.processInfo.arguments.contains("-screenshots")

    @Environment(\.modelContext) private var context
    @Environment(IAPManager.self) private var iap
    @Environment(ConsentManager.self) private var consent
    @Environment(AppLock.self) private var appLock
    @Environment(InterstitialAdManager.self) private var interstitial
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query(sort: \ScannedDocument.createdAt, order: .reverse) private var documents: [ScannedDocument]
    @Query(sort: \Folder.createdAt) private var folders: [Folder]

    @State private var showScanner = false
    @State private var selected: ScannedDocument?
    @State private var renaming: ScannedDocument?
    @State private var renameText = ""
    @State private var showMerge = false
    @State private var showPaywall = false
    @State private var sort: DocumentSort = .newest
    @State private var searchText = ""
    @FocusState private var searching: Bool
    @Binding var batch: CapturedBatch?
    @State private var showPhotos = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var scanError: String?
    @AppStorage("didSeeWelcomeV2") private var didSeeWelcome = false
    @State private var showWelcome = false
    @State private var firstAction: FirstRunView.Action?
    @State private var selectedFolderID: UUID?
    @State private var creatingFolder = false
    @State private var newFolderName = ""
    @State private var showSettings = false
    @State private var session = ScanSession.document
    @State private var cameraResult = ScanSession.Result.canceled
    @State private var scanReview = ScanSaveReview.inactive
    @State private var review = ReviewOpportunity()
    @State private var consentAttemptSettled = false
    @FocusState private var sortFocused: Bool
    @AccessibilityFocusState private var sortAccessible: Bool

    private let files = DocumentFileStore.defaultStore()
    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 16)]

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                PaperTheme.surface.ignoresSafeArea().paperGrain()

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        header
                        if documents.isEmpty {
                            emptyState
                        } else {
                            HStack(spacing: 4) {
                                searchField
                                sortMenu
                                if documents.count >= 2 {
                                    Button(action: combine) {
                                        Image(systemName: "doc.on.doc").frame(width: 44, height: 44)
                                    }
                                    .accessibilityLabel("Merge PDFs")
                                    .tint(PaperTheme.accent)
                                }
                            }
                            folderBar
                            if arranged.isEmpty {
                                noMatchesState
                            } else {
                                library(arranged)
                            }
                        }
                        if !searching { Color.clear.frame(height: 110) }
                    }
                    .padding(20)
                }
                .scrollDismissesKeyboard(.interactively)

                if !searching {
                    InkScanButton(action: startScan)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 12)
                }
            }
            .safeAreaInset(edge: .bottom) {
                // -screenshots haelt den Werbeplatz aus den Store-Aufnahmen heraus:
                // im Simulator laedt AdMob ein Testbanner, und ein Testbanner in
                // einem Store-Poster ist ein Ablehnungsgrund.
                if !iap.isPro && consent.canRequestAds && !Self.isScreenshotRun {
                    VStack(spacing: 0) {
                        Button { showPaywall = true } label: {
                            Text("Remove ads — unlock Pro")
                                .font(.caption)
                                .foregroundStyle(PaperTheme.inkSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 2)
                        }
                        AdBannerView(onInteraction: interruptReview)
                    }
                    .background(PaperTheme.surface)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .simultaneousGesture(LongPressGesture(minimumDuration: 0).onEnded { _ in interruptReview() })
            .onChange(of: selectedFolderID) { interruptReview() }
            .onChange(of: sort) { interruptReview() }
            .disabled(importing)
            .overlay {
                if importing {
                    ZStack {
                        Color.black.opacity(0.2).ignoresSafeArea()
                        VStack(spacing: 16) {
                            ProgressView("Preparing photos…")
                            Button("Cancel") { photoItems = [] }
                        }
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    }
                }
            }
            .fullScreenCover(isPresented: $showScanner, onDismiss: { finishScan() }) {
                DocumentScannerView { cameraResult = $0 }
                    .ignoresSafeArea()
            }
            .sheet(item: $selected) { doc in
                DocumentPreviewView(document: doc, files: files)
            }
            .sheet(isPresented: $showMerge) { MergeView() }
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .sheet(item: CapturedBatch.presentation($batch, appLock: appLock), onDismiss: finishReview) { captured in
                ReviewScanView(draft: captured) {
                    guard batch === captured else { return }
                    scanReview.confirmSave()
                    batch = nil
                    searchText = ""
                    selectedFolderID = nil
                }
            }
            .photosPicker(isPresented: $showPhotos, selection: $photoItems,
                          maxSelectionCount: PhotoImport.limit, selectionBehavior: .ordered, matching: .images)
            .task(id: showPhotos ? [] : photoItems) { await loadPhotos() }
            .alert("Paperlane", isPresented: Binding(
                get: { scanError != nil }, set: { if !$0 { scanError = nil } }
            )) {
                Button("OK") { scanError = nil }
            } message: {
                Text(scanError ?? "")
            }
            .sheet(isPresented: $showWelcome, onDismiss: finishWelcome) {
                FirstRunView { firstAction = $0 }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .onAppear { if !didSeeWelcome { showWelcome = true } }
            .task(id: libraryReadyForAds) {
                guard libraryReadyForAds else { return }
                consentAttemptSettled = false
                // Give the departing sheet time to finish its dismissal animation.
                try? await Task.sleep(for: .milliseconds(550))
                guard !Task.isCancelled, libraryReadyForAds else { return }
                if await consent.startAdsFromLibrary(whileAvailable: { libraryReadyForAds }), !iap.isPro {
                    interstitial.preload()
                }
                // A failed attempt also ends the wait, but a canceled task belongs to a prior visit.
                guard !Task.isCancelled, libraryIsIdle else { return }
                consentAttemptSettled = true
            }
            .alert("Rename document", isPresented: renameBinding) {
                TextField("Name", text: $renameText)
                Button("Save") { commitRename() }
                Button("Cancel", role: .cancel) { renaming = nil }
            }
            .alert("New folder", isPresented: $creatingFolder) {
                TextField("Folder name", text: $newFolderName)
                Button("Create") { commitNewFolder() }
                Button("Cancel", role: .cancel) { newFolderName = "" }
            }
        }
        .reviewWhenIdle(review, isIdle: libraryReadyForReview)
        .onChange(of: libraryIsIdle) { _, idle in
            if !idle {
                consentAttemptSettled = false
                interruptReview()
            }
        }
        .onChange(of: consentSettled) { _, settled in
            if settled && scanReview == .waitingForConsent { finishReview() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { scanReview = .inactive }
        }
        .onChange(of: batch?.saveFailed) { _, failed in
            if failed == true { scanReview = .inactive }
        }
        .onDisappear { scanReview = .inactive }
    }

    private var libraryIsIdle: Bool {
        scenePhase == .active && appLock.state == .unlocked && didSeeWelcome && !showWelcome && !Self.isScreenshotRun &&
        !searching && !showPhotos && !importing && !showScanner && batch == nil && selected == nil &&
        !showSettings && !showMerge && !showPaywall && !creatingFolder && renaming == nil && scanError == nil
    }

    private var libraryReadyForAds: Bool {
        libraryIsIdle && !iap.isPro && consent.informationReady && !consent.canRequestAds
    }

    private var consentSettled: Bool {
        iap.isPro || (consent.informationReady && (!libraryReadyForAds || consentAttemptSettled))
    }

    private var libraryReadyForReview: Bool {
        libraryIsIdle && !iap.purchaseInFlight && consentSettled &&
        !sortFocused && !sortAccessible
    }

    private func finishReview() {
        guard scanReview.finish(inLibrary: libraryIsIdle, consentSettled: consentSettled) else { return }
        review.completed(allowRequest: libraryReadyForReview)
    }

    private func interruptReview() {
        scanReview.cancelPending()
        review.cancel()
    }

    private var header: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Paperlane")
                        .font(.serif(34, .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(PaperTheme.inkPrimary)
                    Text(documents.count == 1 ? "1 document" : "\(documents.count) documents")
                        .font(.system(size: 13).monospacedDigit())
                        .foregroundStyle(PaperTheme.inkSecondary)
                }
                Spacer(minLength: 0)
                if !iap.isPro { proButton }
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Settings")
            }
            let layout = typeSize >= .xxLarge
                ? AnyLayout(VStackLayout(spacing: 8))
                : AnyLayout(HStackLayout(spacing: 12))
            layout {
                Button { showPhotos = true } label: {
                    Label("Photos to PDF", systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(PaperTheme.accentWash, in: RoundedRectangle(cornerRadius: 12))
                }
                .accessibilityHint("Select up to \(PhotoImport.limit) photos in order.")
                Button(action: startIDCard) {
                    Label("ID card", systemImage: "person.text.rectangle")
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(PaperTheme.accentWash, in: RoundedRectangle(cornerRadius: 12))
                }
                .accessibilityHint("Scan the front and back onto one page.")
            }
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
        }
        .tint(PaperTheme.accent)
    }

    /// Always-visible entry to the Pro upgrade (even with zero documents) so the
    /// in-app purchase is easy to find. Hidden once Pro is unlocked.
    private var proButton: some View {
        Button { showPaywall = true } label: {
            Label("Pro", systemImage: "crown.fill")
                .font(.system(size: 14, weight: .semibold))
                .frame(minWidth: 44, minHeight: 44)
        }
        .tint(PaperTheme.accent)
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort", selection: $sort) {
                ForEach(DocumentSort.allCases) { option in
                    Label(option.label, systemImage: option.systemImage).tag(option)
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down.circle").frame(width: 44, height: 44)
        }
        .accessibilityLabel("Sort documents")
        .focused($sortFocused)
        .accessibilityFocused($sortAccessible)
        .tint(PaperTheme.accent)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(PaperTheme.inkTertiary)
            TextField("Search documents", text: $searchText)
                .focused($searching)
                .submitLabel(.search)
                .onSubmit { searching = false }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundStyle(PaperTheme.inkPrimary)
            if !searchText.isEmpty {
                Button { searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(PaperTheme.inkTertiary)
                }
                .accessibilityLabel("Clear search")
                .buttonStyle(.plain)
            }
        }
        .font(.system(size: 15))
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(PaperTheme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(PaperTheme.cardEdge, lineWidth: 0.5)
        )
    }

    private var noMatchesState: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(PaperTheme.inkTertiary)
            Text("No matches")
                .font(.serif(20, .semibold))
                .foregroundStyle(PaperTheme.inkPrimary)
            Text("No documents match “\(searchText)”.")
                .font(.system(size: 14))
                .foregroundStyle(PaperTheme.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }

    private var arranged: [ScannedDocument] {
        LibraryArranging.arrange(documents, sort: sort, query: searchText, folderID: selectedFolderID)
    }

    private func library(_ docs: [ScannedDocument]) -> some View {
        LazyVGrid(columns: columns, spacing: 16) {
            ForEach(docs) { doc in
                Button { selected = doc } label: {
                    PaperCardTile(
                        title: doc.title,
                        pageCount: doc.pageCount,
                        createdAt: doc.createdAt,
                        fileSizeBytes: doc.fileSizeBytes,
                        pdfURL: files.fileURL(doc.fileName)
                    )
                    .overlay(alignment: .topLeading) {
                        if doc.isFavorite {
                            Image(systemName: "star.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(PaperTheme.accent)
                                .padding(6)
                                .background(.ultraThinMaterial, in: Circle())
                                .padding(8)
                        }
                    }
                    .id("\(doc.fileName)#\(doc.fileSizeBytes)")
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button { startRename(doc) } label: { Label("Rename", systemImage: "pencil") }
                    Button { toggleFavorite(doc) } label: {
                        Label(doc.isFavorite ? "Unfavorite" : "Favorite",
                              systemImage: doc.isFavorite ? "star.slash" : "star")
                    }
                    Button { duplicate(doc) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                    Button { rotate(doc) } label: { Label("Rotate 90°", systemImage: "rotate.right") }
                    Menu {
                        Button { setFolder(doc, nil) } label: { Label("None", systemImage: "tray") }
                        ForEach(folders) { folder in
                            Button { setFolder(doc, folder.uuid) } label: { Label(folder.name, systemImage: "folder") }
                        }
                    } label: { Label("Move to…", systemImage: "folder") }
                    Divider()
                    Button(role: .destructive) { delete(doc) } label: { Label("Delete", systemImage: "trash") }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "doc.text.viewfinder")
                .font(.system(size: 52, weight: .light))
                .foregroundStyle(PaperTheme.inkTertiary)
            Text("No documents yet")
                .font(.serif(22, .semibold))
                .foregroundStyle(PaperTheme.inkPrimary)
            Text("Scan a page or choose up to \(PhotoImport.limit) photos to make one searchable PDF.")
                .font(.system(size: 15))
                .foregroundStyle(PaperTheme.inkSecondary)
                .multilineTextAlignment(.center)
            if !iap.isPro {
                Button { showPaywall = true } label: {
                    Label("Unlock Paperlane Pro", systemImage: "crown.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(PaperTheme.accent)
                }
                .padding(.top, 10)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
    }

    private var renameBinding: Binding<Bool> {
        Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })
    }

    // MARK: - Actions

    private func finishWelcome() {
        didSeeWelcome = true
        switch firstAction {
        case .scan: startScan()
        case .photos: showPhotos = true
        case nil: break
        }
        firstAction = nil
    }

    private func startScan() {
        cameraResult = .canceled
        #if targetEnvironment(simulator)
        cameraResult = .pages(Samples.pages())
        finishScan(sample: true)
        #else
        guard DocumentScannerView.isSupported else {
            session = .document
            scanError = String(localized: "The document camera is unavailable. Try Photos to PDF instead.")
            return
        }
        showScanner = true
        #endif
    }

    private func finishScan(sample: Bool = false) {
        let next = session.finish(cameraResult)
        cameraResult = .canceled
        switch next {
        case .idle: break
        case .captureBack: startScan()
        case .review(let images):
            scanReview.begin(sample: sample)
            batch = CapturedBatch(images: images)
        case .showError:
            scanError = String(localized: "The camera couldn’t finish scanning. Check camera access in Settings and try again.")
        }
    }

    private func startIDCard() {
        session = .cardFront
        startScan()
    }

    private var importing: Bool { !showPhotos && !photoItems.isEmpty }

    private func loadPhotos() async {
        guard importing else { return }
        let selected = photoItems
        do {
            let images = try await PhotoImport.load(selected)
            guard !Task.isCancelled, selected == photoItems else { return }
            scanReview.begin(sample: false)
            batch = CapturedBatch(images: images)
        } catch {
            guard !Task.isCancelled, selected == photoItems else { return }
            scanError = String(localized: "At least one photo couldn’t be opened. No pages were saved. Check that each photo is available and try again.")
        }
        photoItems = []
    }

    private func combine() {
        if iap.isPro { showMerge = true } else { showPaywall = true }
    }

    private func delete(_ doc: ScannedDocument) {
        try? DocumentStore(context: context).delete(doc)
    }

    private func startRename(_ doc: ScannedDocument) {
        renameText = doc.title
        renaming = doc
    }

    private func commitRename() {
        guard let doc = renaming else { return }
        try? DocumentStore(context: context).rename(doc, to: renameText)
        renaming = nil
    }

    private func toggleFavorite(_ doc: ScannedDocument) {
        try? DocumentStore(context: context).setFavorite(doc, !doc.isFavorite)
    }

    private func duplicate(_ doc: ScannedDocument) {
        do {
            _ = try DocumentStore(context: context).duplicate(doc)
        } catch {
            scanError = String(localized: "Couldn’t copy this PDF. Check your available storage and try again.")
        }
    }

    private func rotate(_ doc: ScannedDocument) {
        try? DocumentStore(context: context).rotate(doc)
    }

    private func setFolder(_ doc: ScannedDocument, _ id: UUID?) {
        try? DocumentStore(context: context).setFolder(doc, folderID: id)
    }

    private func commitNewFolder() {
        let name = newFolderName.trimmingCharacters(in: .whitespaces)
        newFolderName = ""
        guard !name.isEmpty else { return }
        _ = try? DocumentStore(context: context).createFolder(name: name)
    }

    private var folderBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                folderChip(title: String(localized: "All"), id: nil)
                ForEach(folders) { folder in folderChip(title: folder.name, id: folder.uuid) }
                Button { creatingFolder = true } label: {
                    Label("New", systemImage: "folder.badge.plus")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(PaperTheme.card, in: Capsule())
                        .overlay(Capsule().strokeBorder(PaperTheme.cardEdge, lineWidth: 0.5))
                        .foregroundStyle(PaperTheme.accent)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func folderChip(title: String, id: UUID?) -> some View {
        let selected = selectedFolderID == id
        return Button { selectedFolderID = id } label: {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(selected ? PaperTheme.accent : PaperTheme.card, in: Capsule())
                .foregroundStyle(selected ? PaperTheme.scanButtonGlyph : PaperTheme.inkSecondary)
                .overlay(Capsule().strokeBorder(selected ? Color.clear : PaperTheme.cardEdge, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
