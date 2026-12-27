import SwiftUI
import SwiftData

@main
struct PaperlaneApp: App {
    private static let hostingTests: Bool = {
        #if DEBUG
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        #else
        false
        #endif
    }()

    @State private var iap = IAPManager(observeTransactions: !PaperlaneApp.hostingTests)
    @State private var appLock = AppLock()
    @State private var consent = ConsentManager()
    @State private var gate = AdGate()
    @State private var interstitial = InterstitialAdManager()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            if Self.hostingTests {
                // Unit tests use local documents and their own StoreKit sessions.
                Color.clear
            } else {
                LibraryRoot()
                    .environment(iap)
                    .environment(appLock)
                    .environment(consent)
                    .environment(gate)
                    .environment(interstitial)
                    .task {
                        await iap.start()
                        await consent.refreshInformation()
                        AdGate.bumpSession()
                    }
                    .onChange(of: scenePhase) { _, phase in
                        if phase == .background { appLock.lockIfEnabled() }
                    }
            }
        }
        .modelContainer(for: [ScannedDocument.self, Folder.self])
    }
}

/// Keep a draft in memory for this window while the library is locked.
private struct LibraryRoot: View {
    @Environment(AppLock.self) private var appLock
    @State private var batch: CapturedBatch?

    var body: some View {
        if appLock.state == .locked {
            LockView()
        } else {
            HomeView(batch: $batch)
        }
    }
}
