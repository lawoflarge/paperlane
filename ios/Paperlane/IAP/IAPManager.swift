import Foundation
import StoreKit
import Observation

/// StoreKit 2 entitlement manager for the single non-consumable Pro unlock.
/// `isPro` is recomputed from `Transaction.currentEntitlements` (the source of
/// truth) — never persisted to disk — so it self-heals on refund/restore and
/// persists across reinstalls/devices.
@MainActor
@Observable
final class IAPManager {
    static let productID = "de.levinschwab.scanlite.pro.lifetime"

    private(set) var isPro = false
    private(set) var product: Product?
    enum Action { case checkPrice, purchase, restore }

    enum Notice: Identifiable {
        case priceUnavailable, pending, purchaseFailed, unverified, restoreFailed, nothingToRestore
        var id: Self { self }

        var message: String {
            switch self {
            case .priceUnavailable: String(localized: "The App Store price is unavailable. Check your connection, then try again.")
            case .pending: String(localized: "Your purchase is pending approval. Pro will unlock when the App Store confirms it.")
            case .purchaseFailed: String(localized: "The purchase couldn’t be completed. Please try again.")
            case .unverified: String(localized: "We couldn’t verify the purchase. Try restoring your purchases.")
            case .restoreFailed: String(localized: "Couldn’t restore purchases. Check your connection and try again.")
            case .nothingToRestore: String(localized: "No Paperlane Pro purchase was found for this Apple Account.")
            }
        }
    }

    private(set) var activity: Action?
    var purchaseInFlight: Bool { activity != nil }
    var displayPrice: String? {
        guard let price = product?.displayPrice, !price.isEmpty else { return nil }
        return price
    }
    var primaryAction: Action { displayPrice == nil ? .checkPrice : .purchase }

    init(observeTransactions: Bool = true) {
        // App-lifetime listener for out-of-band transactions (Ask-to-Buy, refunds,
        // family sharing). Unstructured task; not stored — it lives with the app.
        if observeTransactions { _ = listenForTransactions() }
    }

    /// Load the product and derive entitlement. Call at launch.
    func start() async {
        _ = await perform(.checkPrice)
        await refreshEntitlements()
    }

    /// Honor the action the user saw, even if a product loads before the task starts.
    func perform(_ action: Action) async -> Notice? {
        guard activity == nil, !isPro else { return nil }
        activity = action
        defer { activity = nil }
        do {
            switch action {
            case .checkPrice:
                product = try await Product.products(for: [Self.productID]).first
                return displayPrice == nil ? .priceUnavailable : nil
            case .purchase:
                guard let product, displayPrice != nil else { return .priceUnavailable }
                switch try await product.purchase() {
                case .success(.verified(let transaction)):
                    await transaction.finish()
                    await refreshEntitlements()
                    return isPro ? nil : .unverified
                case .success(.unverified): return .unverified
                case .pending: return .pending
                case .userCancelled: return nil
                @unknown default: return .purchaseFailed
                }
            case .restore:
                try await AppStore.sync()
                await refreshEntitlements()
                return isPro ? nil : .nothingToRestore
            }
        } catch StoreKitError.userCancelled {
            return nil
        } catch {
            switch action {
            case .checkPrice:
                product = nil
                return .priceUnavailable
            case .purchase: return .purchaseFailed
            case .restore: return .restoreFailed
            }
        }
    }

    func refreshEntitlements() async {
        var entitled = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == Self.productID,
               transaction.revocationDate == nil {
                entitled = true
            }
        }
        isPro = entitled
    }

    private func listenForTransactions() -> Task<Void, Never> {
        Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    await transaction.finish()
                    await self?.refreshEntitlements()
                }
            }
        }
    }
}
