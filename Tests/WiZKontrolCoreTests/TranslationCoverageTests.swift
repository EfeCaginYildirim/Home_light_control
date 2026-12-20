import XCTest
@testable import WiZKontrolCore

/// Every literal key passed to L()/LF() in the app must have TR/EN/FR text;
/// a missing key silently shows the Turkish source string to every user.
final class TranslationCoverageTests: XCTestCase {
    func testEveryUsedKeyIsTranslated() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty)

        let pattern = try NSRegularExpression(pattern: #"\bLF?\(\s*"((?:[^"\\]|\\.)*)""#)
        var missing: [String] = []
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                let key = String(text[Range(match.range(at: 1), in: text)!])
                    .replacingOccurrences(of: #"\""#, with: "\"")
                if !AppLanguage.hasTranslation(for: key) {
                    missing.append("\(file.lastPathComponent): \(key)")
                }
            }
        }
        XCTAssertEqual(missing, [])
    }
}
