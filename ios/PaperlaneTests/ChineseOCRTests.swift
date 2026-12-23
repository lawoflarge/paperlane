import PDFKit
import Vision
import XCTest
@testable import Paperlane

final class ChineseOCRTests: XCTestCase {
    func testMixedLanguageScanIsSearchableInVisionAndPDFKit() throws {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        let supported = try request.supportedRecognitionLanguages()
        try XCTSkipUnless(supported.contains("zh-Hans") && supported.contains("en-US"))

        let labels = ["电子发票金额合计", "发票金额 TAX 128", "RECEIPT TOTAL DUE"]
        let pages = labels.map { ImageFixtures.page($0, size: CGSize(width: 940, height: 320)) }
        let result = OCRService(language: "zh-Hans").makeSearchable(images: pages)
        let pdf = try XCTUnwrap(PDFDocument(data: result.data))

        XCTAssertEqual(pdf.pageCount, labels.count)
        for (index, label) in labels.enumerated() {
            XCTAssertTrue(result.text.contains(label))
            XCTAssertTrue(pdf.page(at: index)?.string?.contains(label) == true)
        }
        XCTAssertEqual(pdf.findString("金额合计", withOptions: []).count, 1)
    }
}
