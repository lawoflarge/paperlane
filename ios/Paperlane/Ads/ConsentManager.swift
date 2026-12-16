import Foundation
import GoogleMobileAds
import UserMessagingPlatform
import AppTrackingTransparency
import UIKit

@MainActor @Observable
final class ConsentManager {
    private(set) var canRequestAds = false
    private(set) var informationReady = false
    private var refreshing = false
    private var presenting = false

    func refreshInformation() async {
        guard !refreshing, !informationReady else { return }
        refreshing = true
        defer { refreshing = false }
        let params = RequestParameters()
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            ConsentInformation.shared.requestConsentInfoUpdate(with: params) { _ in c.resume() }
        }
        informationReady = true
    }

    /// Refresh consent at launch, but wait for an unobstructed library before
    /// presenting a form. No ad request can start while consent is outstanding.
    func startAdsFromLibrary(whileAvailable isAvailable: () -> Bool) async -> Bool {
        guard informationReady, !presenting, !canRequestAds, isAvailable() else { return false }
        let form: ConsentForm?
        if ConsentInformation.shared.consentStatus == .required {
            do {
                form = try await ConsentForm.load()
            } catch {
                return false
            }
        } else {
            form = nil
        }
        guard !Task.isCancelled, isAvailable(), !presenting, !canRequestAds,
              UIApplication.shared.applicationState == .active,
              let root = Self.topViewController(), root.presentingViewController == nil else { return false }
        presenting = true
        defer { presenting = false }
        if let form {
            do {
                try await form.present(from: root)
            } catch {
                return false
            }
        }
        guard !Task.isCancelled, isAvailable(), ConsentInformation.shared.canRequestAds,
              UIApplication.shared.applicationState == .active,
              root.presentedViewController == nil else { return false }
        _ = await ATTrackingManager.requestTrackingAuthorization()
        // The system prompt itself can make the scene inactive. The SDK must
        // still allow requests after the user's choice, including a denial.
        guard ConsentInformation.shared.canRequestAds else { return false }
        _ = await MobileAds.shared.start()
        canRequestAds = ConsentInformation.shared.canRequestAds
        return canRequestAds
    }
    var privacyOptionsRequired: Bool { ConsentInformation.shared.privacyOptionsRequirementStatus == .required }
    func presentPrivacyOptions() {
        guard let root = Self.topViewController() else { return }
        ConsentForm.presentPrivacyOptionsForm(from: root) { _ in }
    }
    static func topViewController() -> UIViewController? {
        let root = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }.first(where: { $0.isKeyWindow })?.rootViewController
        var top = root; while let p = top?.presentedViewController { top = p }; return top
    }
}
