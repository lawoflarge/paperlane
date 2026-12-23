import Testing
import Foundation
@testable import Paperlane

struct TextDocumentExporterTests {
    @Test func txtRoundTrips() {
        let text = "Line one\nLine two\n发票金额 TAX 128"
        let data = TextDocumentExporter().txtData(text)
        #expect(String(data: data, encoding: .utf8) == text)
    }

    @Test func docxIsAZipContainingDocumentAndText() {
        let data = TextDocumentExporter().docxData("Hello world\nSecond line\n电子发票金额合计")
        #expect(Array(data.prefix(4)) == [0x50, 0x4B, 0x03, 0x04])
        #expect(data.range(of: Data("word/document.xml".utf8)) != nil)
        #expect(data.range(of: Data("Hello world".utf8)) != nil)   // STORED → verbatim
        #expect(data.range(of: Data("电子发票金额合计".utf8)) != nil)
    }

    @Test func docxEscapesXmlSpecials() {
        let data = TextDocumentExporter().docxData("a < b & c")
        #expect(data.range(of: Data("&lt;".utf8)) != nil)
        #expect(data.range(of: Data("&amp;".utf8)) != nil)
    }
}
