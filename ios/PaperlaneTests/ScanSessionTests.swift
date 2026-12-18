import Testing
import UIKit
import PDFKit
import ImageIO
import UniformTypeIdentifiers
@testable import Paperlane

struct ScanSessionTests {
    @Test func onlyConfirmedSavesCountOnceAtDismissal() {
        var review = ScanSaveReview.inactive
        review.begin(sample: false)
        let unconfirmed = review.finish(inLibrary: true, consentSettled: true)
        #expect(!unconfirmed)
        review.begin(sample: false)
        review.confirmSave()
        let saved = review.finish(inLibrary: true, consentSettled: true)
        #expect(saved)
        let repeated = review.finish(inLibrary: true, consentSettled: true)
        #expect(!repeated)
    }

    @Test func samplesAndInterruptedSavesDoNotCount() {
        var review = ScanSaveReview.inactive
        review.begin(sample: true)
        review.confirmSave()
        let sample = review.finish(inLibrary: true, consentSettled: true)
        #expect(!sample)
        review.begin(sample: false)
        review = .inactive
        review.confirmSave()
        let interrupted = review.finish(inLibrary: true, consentSettled: true)
        #expect(!interrupted)
    }

    @Test func lockedOrBusyDismissalDoesNotCarryOver() {
        var review = ScanSaveReview.inactive
        review.begin(sample: false)
        review.confirmSave()
        let locked = review.finish(inLibrary: false, consentSettled: true)
        #expect(!locked)
        let stale = review.finish(inLibrary: true, consentSettled: true)
        #expect(!stale)
    }

    @Test func eachSaveWaitsForItsOwnConsentAttemptRegardlessOfAdPermission() {
        var review = ScanSaveReview.inactive
        for _ in 0..<2 {
            review.begin(sample: false)
            review.confirmSave()
            let waiting = review.finish(inLibrary: true, consentSettled: false)
            #expect(!waiting)
            let confirmed = review.finish(inLibrary: true, consentSettled: true)
            #expect(confirmed)
            let repeated = review.finish(inLibrary: true, consentSettled: true)
            #expect(!repeated)
        }
    }

    @Test func interruptionDuringConsentDropsThePendingRequest() {
        var review = ScanSaveReview.inactive
        review.begin(sample: false)
        review.confirmSave()
        let waiting = review.finish(inLibrary: true, consentSettled: false)
        #expect(!waiting)
        review.cancelPending()
        let canceled = review.finish(inLibrary: true, consentSettled: true)
        #expect(!canceled)
    }

    private func page(_ text: String) -> UIImage {
        ImageFixtures.page(text, size: CGSize(width: 480, height: 220))
    }

    @Test func cancellationClearsFrontAndReturnsToDocumentMode() {
        var session = ScanSession.cardFront
        guard case .captureBack = session.finish(.pages([page("FRONT")])),
              case .idle = session.finish(.canceled) else {
            Issue.record("Expected cancellation while waiting for the back")
            return
        }
        let next = page("RECEIPT")
        guard case .review(let pages) = session.finish(.pages([next])) else {
            Issue.record("Ordinary scans must still work")
            return
        }
        #expect(pages.count == 1)
        #expect(pages.first === next)
    }

    @Test func cameraFailuresDoNotLeaveCardModeActive() {
        for event in [ScanSession.Result.failed, .pages([])] {
            var session = ScanSession.cardFront
            _ = session.finish(.pages([page("FRONT")]))
            guard case .showError = session.finish(event), case .document = session else {
                Issue.record("Expected a fresh session after camera failure")
                return
            }
        }
    }

    @Test func cardCanArriveInOneOrTwoCapturesWithoutLosingExtraPages() {
        let front = page("FRONT"), back = page("BACK"), extra = page("OTHER")
        for split in [true, false] {
            var session = ScanSession.cardFront
            if split { _ = session.finish(.pages([front])) }
            guard case .review(let images) = session.finish(.pages(split ? [back, extra] : [front, back, extra])),
                  case .document = session else {
                Issue.record("Expected a completed card")
                return
            }
            #expect(images.count == 2)
            #expect(images.first?.cgImage?.width == 1240)
            #expect(images.last === extra)
        }
    }

    @Test func editOperationsFollowTheSelectedPage() {
        let a = page("A"), b = page("B"), c = page("C"), crop = page("CROP")
        var pages = ScanPages([a, b, c])
        pages.select(1)
        pages.replaceCurrent(with: crop)
        pages.move(by: 1)
        pages.move(by: 1)
        #expect(pages.index == 2)
        #expect(pages.current === crop)
        #expect(pages.images.first === a)
        pages.removeCurrent()
        #expect(pages.current === c)
        pages.move(by: -1)
        #expect(pages.index == 0)
        #expect(pages.current === c)
        pages.removeCurrent()
        pages.removeCurrent()
        pages.select(3)
        #expect(pages.images.count == 1)
        #expect(pages.current === a)
        #expect(!pages.hasPrevious && !pages.hasNext)
    }

    @Test func invalidPhotoIsRejected() {
        #expect(throws: PhotoImport.Failure.self) {
            try PhotoImport.decode(Data("not image data".utf8))
        }
    }

    @Test func photoDecodeBoundsDimensionsAndAppliesOrientation() throws {
        let image = ImageFixtures.page("SIDEWAYS", size: CGSize(width: 2400, height: 200))
        let data = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, try #require(image.cgImage), [kCGImagePropertyOrientation: 6] as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        let result = try PhotoImport.decode(data as Data)
        #expect(result.imageOrientation == .up)
        #expect(result.size.width < result.size.height)
        #expect(result.size.height <= 2200)
    }

    @Test func compressedCameraPhotoRemainsSearchable() throws {
        let jpeg = try #require(page("RECEIPT").jpegData(compressionQuality: 0.95))
        let photo = try PhotoImport.decode(jpeg)
        let result = OCRService().makeSearchable(images: [photo])
        let pdf = try #require(PDFDocument(data: result.data))
        #expect(pdf.string?.contains("RECEIPT") == true)
        #expect(result.text.contains("RECEIPT"))
        #expect(result.data.range(of: Data("DCTDecode".utf8)) != nil)
    }

    @Test func editedOrderReachesBothPDFAndSearchIndex() throws {
        var pages = ScanPages([page("ALPHA"), page("BRAVO"), page("REMOVED")])
        pages.select(2)
        pages.removeCurrent()
        pages.move(by: -1)
        let result = OCRService().makeSearchable(images: pages.images, filter: .grayscale)
        let pdf = try #require(PDFDocument(data: result.data))
        #expect(pdf.pageCount == 2)
        #expect(pdf.page(at: 0)?.string?.contains("BRAVO") == true)
        #expect(pdf.page(at: 1)?.string?.contains("ALPHA") == true)
        #expect(result.text.hasPrefix("BRAVO"))
        #expect(result.text.contains("ALPHA"))
        #expect(!result.text.contains("REMOVED"))
    }
}
