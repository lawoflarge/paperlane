import Testing
import Foundation
import SwiftUI
@testable import Paperlane

@MainActor
struct AppLockTests {
    private func freshDefaults() -> UserDefaults {
        let name = "applock-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func defaultsToUnlockedWhenDisabled() {
        let lock = AppLock(defaults: freshDefaults())
        #expect(lock.isEnabled == false)
        #expect(lock.state == .unlocked)
    }

    @Test func enablingThenBackgroundingLocks() {
        let lock = AppLock(defaults: freshDefaults())
        lock.setEnabled(true)
        #expect(lock.isEnabled)
        lock.lockIfEnabled()
        #expect(lock.state == .locked)
        lock.unlock()
        #expect(lock.state == .unlocked)
    }

    @Test func lockHidesEditedReviewAndPreservesItThroughSheetDismissal() throws {
        let lock = AppLock(defaults: freshDefaults())
        lock.setEnabled(true)
        let first = ImageFixtures.page("One"), second = ImageFixtures.page("Two")
        var batch: CapturedBatch? = CapturedBatch(images: [first, second])
        let review = CapturedBatch.presentation(Binding(get: { batch }, set: { batch = $0 }), appLock: lock)
        let draft = try #require(review.wrappedValue)
        draft.pages.move(by: 1)
        draft.mode = .grayscale
        draft.saving = true
        lock.lockIfEnabled()
        #expect(review.wrappedValue == nil)
        review.wrappedValue = nil
        draft.saving = false
        draft.saveFailed = true
        lock.unlock()
        let restored = try #require(review.wrappedValue)
        #expect(restored === draft)
        #expect(restored.pages.current === first)
        #expect(restored.pages.index == 1)
        #expect(restored.mode == .grayscale)
        #expect(restored.saveFailed && !restored.saving)
        review.wrappedValue = nil
        #expect(batch == nil)
    }

    @Test func disablingUnlocks() {
        let lock = AppLock(defaults: freshDefaults())
        lock.setEnabled(true)
        lock.lockIfEnabled()
        lock.setEnabled(false)
        #expect(lock.state == .unlocked)
        #expect(lock.isEnabled == false)
    }
}
