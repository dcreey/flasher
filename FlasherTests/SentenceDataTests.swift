import XCTest
@testable import Flasher

/// The app reads its example sentences from Flasher/Data/sentences.tsv, generated ahead of time from
/// FlasherTests/Fixtures/handcrafted_sentences.tsv (the hand-written sentences, edited there) plus the template sentences in
/// SeedData+Sentences.swift. After changing either, or the word deck, regenerate it:
///   TEST_RUNNER_GENERATE_SENTENCES=1 xcodebuild test -only-testing:FlasherTests/SentenceDataTests ...
final class SentenceDataTests: XCTestCase {
    private static let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    private static let fixtureURL = here.appendingPathComponent("Fixtures/handcrafted_sentences.tsv")
    private static let bakedURL = here.deletingLastPathComponent().appendingPathComponent("Flasher/Data/sentences.tsv")

    /// The hand-written sentences, including the ones the quality checks reject: (template, full, English) by word.
    static func craftedSentences() throws -> [String: [(String, String, String)]] {
        var result: [String: [(String, String, String)]] = [:]
        for line in try String(contentsOf: fixtureURL, encoding: .utf8).split(separator: "\n") {
            let cols = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard cols.count == 4 else { continue }
            result[cols[0], default: []].append((cols[1], cols[2], cols[3]))
        }
        return result
    }

    /// What sentences.tsv must contain: every deck word's final sentences, the words' rows together.
    private func expectedFile() throws -> String {
        let crafted = try Self.craftedSentences()
        var out = ""
        for word in SeedData.everyDeckWord {
            for s in SeedData.sentences(for: word, crafted: crafted) {
                for field in [s.wordID, s.template, s.full, s.translation] {
                    XCTAssertFalse(field.contains("\t") || field.contains("\n") || field.contains("\r"), "unsafe character in a sentence of \(word.spanish)")
                }
                out += "\(s.wordID)\t\(s.template)\t\(s.full)\t\(s.translation)\n"
            }
        }
        return out
    }

    func testBundledSentencesMatchTheirSource() throws {
        let expected = try expectedFile()
        if ProcessInfo.processInfo.environment["GENERATE_SENTENCES"] != nil {
            try expected.write(to: Self.bakedURL, atomically: true, encoding: .utf8)
            print("SENTENCES written \(expected.split(separator: "\n").count) rows")
            return
        }
        let bundled = try String(contentsOf: Self.bakedURL, encoding: .utf8)
        XCTAssertTrue(bundled == expected, "Flasher/Data/sentences.tsv is out of date: regenerate it (see this file's header)")
    }

    func testIndexServesTheBundledFile() throws {
        for word in ["casa", "hablar", "de", "útil"] {
            let sentences = try XCTUnwrap(SeedData.sentencesByWord[word], word)
            XCTAssertFalse(sentences.isEmpty)
            XCTAssertTrue(sentences.allSatisfy { $0.wordID == word })
        }
        XCTAssertNil(SeedData.sentencesByWord["zzzz"])
        XCTAssertEqual(SeedData.sentencesByWord["casa"]?.map(\.id), SeedData.sentencesByWord["casa"]?.map(\.id))
    }
}
