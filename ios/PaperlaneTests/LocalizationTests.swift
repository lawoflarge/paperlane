import Foundation
import Testing
@testable import Paperlane

struct LocalizationTests {
    private func strings(_ table: String, language: String) throws -> [String: String] {
        let url = try #require(Bundle.main.url(forResource: table, withExtension: "strings",
                                              subdirectory: nil, localization: language))
        #expect(url.deletingLastPathComponent().lastPathComponent == "\(language).lproj")
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        return try #require(plist as? [String: String])
    }

    @Test(arguments: [
        "ar", "bn", "ca", "cs", "da", "de", "el", "es", "es-MX", "fi", "fr", "fr-CA",
        "gu", "he", "hi", "hr", "hu", "id", "it", "ja", "kn", "ko", "ml", "mr", "ms",
        "nb", "nl", "or", "pa", "pl", "pt-BR", "pt-PT", "ro", "ru", "sk", "sl", "sv",
        "ta", "te", "th", "tr", "uk", "ur", "vi", "zh-Hans", "zh-Hant"
    ])
    func translationsMatchTheApp(_ language: String) throws {
        for table in ["Localizable", "InfoPlist"] {
            let english = try strings(table, language: "en")
            let localized = try strings(table, language: language)
            #expect(!english.isEmpty)
            #expect(english.keys == localized.keys)
            for (key, source) in english {
                let translation = try #require(localized[key])
                #expect(!translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(key)")
                #expect(arguments(in: source) == arguments(in: translation), "\(key)")
                #expect(source.components(separatedBy: "%%").count == translation.components(separatedBy: "%%").count, "\(key)")
            }
        }
        let prompts = try strings("InfoPlist", language: language)
        let keys = Bundle.main.infoDictionary?.keys.filter { $0.hasSuffix("UsageDescription") } ?? []
        #expect(Set(prompts.keys) == Set(keys))
        if language.hasPrefix("zh-") {
            #expect(prompts.values.allSatisfy { $0.contains(/\p{Han}/) })
        }
        let controls = try strings("Localizable", language: language)
        #expect(controls["Move left"] != controls["Move right"])
        #expect(controls["Move up"] != controls["Move down"])
        for key in ["%@ (compressed).pdf", "%@ (locked).pdf"] {
            let filename = try #require(controls[key])
            #expect(filename.hasSuffix(".pdf"))
            #expect(!filename.contains("/"))
        }
    }

    private func arguments(in value: String) -> [String] {
        // A literal percent sign precedes the number in Turkish.
        value.replacingOccurrences(of: "%%", with: "").matches(of: /%(?:lld|@)/).map { String($0.output) }
    }
}
