import XCTest
@testable import Flasher

/// Every Mexican wording the app knows (MexicoWords) must pass the Spanish checker and be findable in the dictionary.
final class MexicanWordsAuditTests: XCTestCase {
    /// What Mexico says, once per word: the replacement for each Spain headword, without articles or glosses.
    private var headwords: [String] {
        var out = Set<String>()
        for instead in MexicoWords.insteadOf.values {
            var word = (instead.split(separator: ";").first.map(String.init) ?? instead).trimmingCharacters(in: .whitespaces)
            if word.hasPrefix("as a noun: ") { word.removeFirst("as a noun: ".count) }
            for article in ["el ", "la ", "los ", "las "] where word.hasPrefix(article) { word.removeFirst(article.count) }
            if !word.contains("("), !word.contains(":"), !word.isEmpty { out.insert(word) }
        }
        return out.sorted()
    }

    func testEveryMexicanWordingPassesTheChecker() {
        var flagged: [String] = []
        for mexican in headwords {
            let found = SpanishChecker.check(mexican).filter { $0.kind == .spelling }
            if !found.isEmpty { flagged.append("\(mexican) → \(found.map(\.message).first ?? "")") }
        }
        XCTAssertTrue(flagged.isEmpty, "\(flagged.count) flagged: \(flagged.prefix(40))")
    }

    func testEveryMexicanSingleWordIsFoundBySearch() {
        UserDefaults.standard.set("mexico", forKey: AppSettings.countryKey)
        var missing: [String] = []
        var seen = Set<String>()
        for mexican in headwords where !mexican.contains(" ") && seen.insert(mexican).inserted {
            let hits = DictionaryIndex.search(mexican, scope: .all).prefix(3).map(\.word.spanish)
            let key = mexican.searchKey
            if !hits.contains(where: { $0.searchKey == key }) && MexicoWords.spokenAs[key] == nil { missing.append("\(mexican) → \(hits)") }
        }
        XCTAssertTrue(missing.isEmpty, "\(missing.count) not found: \(missing.prefix(40))")
    }

    /// Every Mexican replacement in the swap table, form by form (all the conjugations), is accepted as a word.
    func testNoMexicanFormIsCalledAMisspelling() {
        var flagged: [String] = []
        var seen = Set<String>()
        for (_, mexican) in MexicoWords.pairs where seen.insert(mexican).inserted {
            let found = SpanishChecker.check(mexican).filter { $0.kind == .spelling }
            if !found.isEmpty { flagged.append("\(mexican) → \(found.first!.message)") }
        }
        XCTAssertTrue(flagged.isEmpty, "\(flagged.count) flagged: \(flagged.prefix(30))")
    }
}
