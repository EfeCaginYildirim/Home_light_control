import XCTest
@testable import WiZKontrolCore

final class AppLanguageTests: XCTestCase {
    func testTranslatesKnownKeysPerLanguage() {
        XCTAssertEqual(L("Rahatla", .turkish), "Rahatla")
        XCTAssertEqual(L("Rahatla", .english), "Relax")
        XCTAssertEqual(L("Rahatla", .french), "Détente")
    }

    func testUnknownKeyFallsBackToKey() {
        XCTAssertEqual(L("no-such-key", .english), "no-such-key")
    }

    func testFormatUsesTranslatedTemplate() {
        XCTAssertEqual(LF("%d ampul bağlandı", .english, 3), "3 lights connected")
        XCTAssertEqual(AppLanguage.french.format("%d ampul bağlandı", 2), "2 lumières connectées")
    }

    func testFixedLanguagesResolveToThemselves() {
        for language in [AppLanguage.turkish, .english, .french] {
            XCTAssertEqual(language.resolved, language)
        }
        XCTAssertNotEqual(AppLanguage.system.resolved, .system)
    }

    func testSavedLanguageReadsDefaultsAndFallsBackToSystem() throws {
        let suite = "AppLanguageTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertEqual(AppLanguage.saved(in: defaults), .system)
        defaults.set("fr", forKey: AppLanguage.defaultsKey)
        XCTAssertEqual(AppLanguage.saved(in: defaults), .french)
        defaults.set("xx", forKey: AppLanguage.defaultsKey)
        XCTAssertEqual(AppLanguage.saved(in: defaults), .system)
    }

    func testDisplayNames() {
        XCTAssertEqual(AppLanguage.turkish.displayName, "Türkçe")
        XCTAssertEqual(AppLanguage.english.displayName, "English")
        XCTAssertEqual(AppLanguage.french.displayName, "Français")
        XCTAssertTrue(AppLanguage.system.displayName.contains("("))
    }
}
