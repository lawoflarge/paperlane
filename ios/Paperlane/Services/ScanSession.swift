import UIKit

/// Carry only the outcome of the current draft across the sheet dismissal.
enum ScanSaveReview {
    case inactive, editing, saved, waitingForConsent

    mutating func begin(sample: Bool) {
        self = sample ? .inactive : .editing
    }

    mutating func confirmSave() {
        if self == .editing { self = .saved }
    }

    mutating func finish(inLibrary: Bool, consentSettled: Bool) -> Bool {
        guard inLibrary, self == .saved || self == .waitingForConsent else {
            self = .inactive
            return false
        }
        self = consentSettled ? .inactive : .waitingForConsent
        return consentSettled
    }

    mutating func cancelPending() {
        if self == .waitingForConsent { self = .inactive }
    }
}

/// Advance only after VisionKit has dismissed the previous camera.
enum ScanSession {
    case document
    case cardFront
    case cardBack(UIImage)

    enum Result {
        case canceled
        case failed
        case pages([UIImage])
    }

    enum Next {
        case idle
        case captureBack
        case review([UIImage])
        case showError
    }

    mutating func finish(_ result: Result) -> Next {
        let step = self
        self = .document
        switch result {
        case .canceled: return .idle
        case .failed: return .showError
        case .pages(let images):
            guard let first = images.first else { return .showError }
            switch step {
            case .document:
                return .review(images)
            case .cardFront:
                guard images.count > 1 else {
                    self = .cardBack(first)
                    return .captureBack
                }
                return .review([IDCardComposer().compose(front: first, back: images[1])] + images.dropFirst(2))
            case .cardBack(let front):
                return .review([IDCardComposer().compose(front: front, back: first)] + images.dropFirst())
            }
        }
    }
}

/// The selection follows the same page after moving or cropping it.
struct ScanPages {
    private(set) var images: [UIImage]
    private(set) var index = 0

    init(_ images: [UIImage]) { self.images = images }

    var current: UIImage? { images.indices.contains(index) ? images[index] : nil }
    var hasPrevious: Bool { index > 0 }
    var hasNext: Bool { index + 1 < images.count }

    mutating func select(_ target: Int) {
        guard images.indices.contains(target) else { return }
        index = target
    }

    mutating func move(by offset: Int) {
        let target = index + offset
        guard images.indices.contains(target) else { return }
        images.swapAt(index, target)
        index = target
    }

    mutating func replaceCurrent(with image: UIImage) {
        guard images.indices.contains(index) else { return }
        images[index] = image
    }

    mutating func removeCurrent() {
        guard images.count > 1 else { return }
        images.remove(at: index)
        index = min(index, images.count - 1)
    }
}
