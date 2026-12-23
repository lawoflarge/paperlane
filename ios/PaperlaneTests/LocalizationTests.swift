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

    @Test(arguments: ["Localizable", "InfoPlist"])
    func simplifiedChineseHasMatchingKeysAndArguments(_ table: String) throws {
        let english = try strings(table, language: "en")
        let chinese = try strings(table, language: "zh-Hans")
        #expect(!english.isEmpty)
        #expect(english.keys == chinese.keys)
        for (key, source) in english {
            let translation = try #require(chinese[key])
            #expect(!translation.isEmpty)
            let placeholders = /%(?:lld|@)/
            #expect(source.matches(of: placeholders).map(\.output) == translation.matches(of: placeholders).map(\.output))
        }
    }

    @Test func permissionPromptsMatchTheApp() throws {
        let prompts = try strings("InfoPlist", language: "zh-Hans")
        let keys = Bundle.main.infoDictionary?.keys.filter { $0.hasSuffix("UsageDescription") } ?? []
        #expect(Set(prompts.keys) == Set(keys))
        #expect(prompts.values.allSatisfy { $0.contains(/\p{Han}/) })
    }
}
