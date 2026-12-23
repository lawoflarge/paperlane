import Testing
@testable import Paperlane

/// Entitlement derivation requires the scheme's local StoreKit configuration.
@MainActor
@Suite(.serialized)
struct IAPManagerTests {

    @Test func freshManagerIsNotProAfterDerivingEntitlements() async {
        let manager = IAPManager()
        await manager.refreshEntitlements()
        // No entitlements present -> Pro is off (the default-locked state).
        #expect(manager.isPro == false)
    }

}

@MainActor
struct CheckoutTests {
    @Test func unavailableProductShowsOnlyAPriceCheck() {
        let manager = IAPManager(observeTransactions: false)
        #expect(manager.displayPrice == nil)
        #expect(manager.primaryAction == .checkPrice)
        #expect(!manager.purchaseInFlight)
    }

    @Test func missingProductCannotStartPayment() async {
        let manager = IAPManager(observeTransactions: false)
        let result = await manager.perform(.purchase)
        #expect(result == .priceUnavailable)
        #expect(!manager.isPro)
        #expect(manager.displayPrice == nil)
        #expect(manager.activity == nil)
    }
}
