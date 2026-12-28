import Foundation
import Testing
@testable import EVDesignSystem

@Suite("Source attribution and data-age localization")
struct SourceAttributionAndDataAgeTests {
    @Test(arguments: ["en", "de"])
    func everyComponentLocalizationExists(_ language: String) throws {
        let resourcePath = try #require(Bundle.module.path(forResource: language, ofType: "lproj"))
        let bundle = try #require(Bundle(path: resourcePath))
        let keys = [
            "sourceAttribution.source.format",
            "sourceAttribution.detailsLink.title",
            "sourceAttribution.detailsLink.accessibilityLabel.format",
            "sourceAttribution.detailsLink.hint",
            "sourceAttribution.detailsLink.unavailable",
            "dataAge.fetchedAt.format",
            "dataAge.accessibilityLabel",
            "dataAge.accessibilityHint",
        ]

        for key in keys {
            let value = bundle.localizedString(forKey: key, value: nil, table: nil)
            #expect(!value.isEmpty)
            #expect(value != key)
        }
    }
}
