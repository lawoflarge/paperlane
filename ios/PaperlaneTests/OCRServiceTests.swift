import Testing
import PDFKit
import UIKit
@testable import Paperlane

struct OCRServiceTests {
    @Test func recognitionRespectsLanguageAndSupportedRegionalVariants() {
        let supported = ["de-DE", "fr-FR", "fr-CA", "es-ES", "pt-BR", "zh-Hant", "zh-Hans", "en-US"]
        #expect(OCRService(language: "fr-CA").recognitionLanguages(supported) == ["fr-CA", "en-US"])
        #expect(OCRService(language: "es-MX").recognitionLanguages(supported) == ["es-ES", "en-US"])
        #expect(OCRService(language: "pt-PT").recognitionLanguages(supported) == ["pt-BR", "en-US"])
        #expect(OCRService(language: "de").recognitionLanguages(supported) == ["de-DE", "en-US"])
        #expect(OCRService(language: "zh-Hant").recognitionLanguages(supported) == ["zh-Hant", "en-US"])
        #expect(OCRService(language: "zh-Hans").recognitionLanguages(supported) == ["zh-Hans", "en-US"])
    }

    @Test func recognitionKeepsTheDefaultForUnsupportedLanguagesAndScripts() {
        let supported = ["en-US", "zh-Hans", "de-DE"]
        for language in [nil, "en", "en-GB", "zh-Hant", "nl", "he", "ar", "ta", "bn", "unknown"] {
            #expect(OCRService(language: language).recognitionLanguages(supported) == nil)
        }
        #expect(OCRService(language: "de").recognitionLanguages(["de-DE"]) == nil)
    }

    @Test func interfaceTranslationAloneDoesNotEnableTextRecognition() {
        let ocr = OCRService(language: "ar")
        #expect(ocr.recognitionLanguages(["en-US", "fr-FR"]) == nil)
        #expect(ocr.recognitionLanguages(["en-US", "ar-SA"]) == ["ar-SA", "en-US"])
    }

    @Test func searchablePDFContainsSelectableText() {
        let image = ImageFixtures.page("INVOICE TOTAL DUE", size: CGSize(width: 800, height: 400))
        let data = OCRService().makeSearchablePDF(images: [image])
        let pdf = PDFDocument(data: data)
        #expect(pdf != nil)
        #expect(pdf?.pageCount == 1)
        let text = pdf?.string ?? ""
        // A searchable text layer must be present (Vision recognizes the drawn text).
        #expect(!text.isEmpty)
    }

    @Test func recognizeTextReturnsContent() {
        let image = ImageFixtures.page("HELLO", size: CGSize(width: 600, height: 300))
        let recognized = OCRService().recognizeText(in: image)
        #expect(!recognized.isEmpty)
    }

    @Test func makeSearchableReturnsPdfAndText() {
        let image = ImageFixtures.page("RECEIPT TOTAL DUE", size: CGSize(width: 800, height: 400))
        let result = OCRService().makeSearchable(images: [image])
        #expect(PDFDocument(data: result.data)?.pageCount == 1)
        #expect(!result.text.isEmpty)   // single pass yields the indexable text
    }
}
