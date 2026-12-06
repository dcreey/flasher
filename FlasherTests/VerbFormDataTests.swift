import XCTest
@testable import Flasher

/// The app reads every conjugated form from Flasher/Data/verbforms.bin and verbforms-extra.tsv, generated ahead of time from the
/// word list and the conjugator. After changing the verbs or the conjugator, regenerate them:
///   TEST_RUNNER_GENERATE_VERBFORMS=1 xcodebuild test -only-testing:FlasherTests/VerbFormDataTests ...
final class VerbFormDataTests: XCTestCase {
    private static let dataDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Flasher/Data")

    typealias Built = (forms: [String: [(verb: String, tense: Tense, person: Int)]], extra: String)

    /// Builds the tables from the dictionary and the conjugator, as the app once did at launch. Slots of a form are in dictionary
    /// order of the verbs, then tense order, then person.
    static func buildFromSource() -> Built {
        var map: [String: [(verb: String, tense: Tense, person: Int)]] = [:]
        var gerunds: [String: String] = [:]
        var participles: Set<String> = []
        var owners: [String: String] = [:]
        let verbs = Lexicon.shared.allWords.filter { $0.partOfSpeech == .infinitive }
        let conjugations = parallelMap(verbs, minimumChunk: 200) { Conjugator.conjugate($0.spanish) }
        for (word, conjugation) in zip(verbs, conjugations) {
            guard let conjugation else { continue }
            participles.insert(conjugation.participle.lowercased())
            participles.insert(conjugation.gerund.lowercased())
            let participle = conjugation.participle.lowercased()
            if !word.spanish.contains(" "), let owner = owners[participle] {
                if owner.hasSuffix("se"), !word.spanish.hasSuffix("se") { owners[participle] = word.spanish }
            } else if !word.spanish.contains(" ") {
                owners[participle] = word.spanish
            }
            if !word.spanish.contains(" ") { gerunds[conjugation.gerund.searchKey] = gerunds[conjugation.gerund.searchKey] ?? word.spanish }
            for tense in Tense.allCases {
                for (person, form) in (conjugation.forms[tense] ?? []).enumerated() {
                    guard let form, !form.contains(" ") else { continue }
                    map[form.lowercased().precomposedStringWithCanonicalMapping, default: []].append((word.spanish, tense, person))
                }
            }
        }
        var extra = ""
        for p in participles.sorted() { extra += "P\t\(p)\n" }
        for (k, v) in owners.sorted(by: { $0.key < $1.key }) { extra += "O\t\(k)\t\(v)\n" }
        for (k, v) in gerunds.sorted(by: { $0.key < $1.key }) { extra += "G\t\(k)\t\(v)\n" }
        return (map, extra)
    }

    func testBundledVerbFormsMatchTheirSource() throws {
        let built = Self.buildFromSource()
        let binary = FormTable.encode(built.forms)
        let binURL = Self.dataDir.appendingPathComponent("verbforms.bin"), extraURL = Self.dataDir.appendingPathComponent("verbforms-extra.tsv")
        if ProcessInfo.processInfo.environment["GENERATE_VERBFORMS"] != nil {
            try binary.write(to: binURL)
            try built.extra.write(to: extraURL, atomically: true, encoding: .utf8)
            print("VERBFORMS written \(built.forms.count) forms, \(binary.count) bytes, extra \(built.extra.utf8.count) bytes")
            return
        }
        XCTAssertTrue(try Data(contentsOf: binURL) == binary, "Flasher/Data/verbforms.bin is out of date: regenerate it (see this file's header)")
        XCTAssertTrue(try String(contentsOf: extraURL, encoding: .utf8) == built.extra, "Flasher/Data/verbforms-extra.tsv is out of date: regenerate it")
    }

    func testTableServesEveryForm() {
        let built = Self.buildFromSource()
        let table = VerbForms.index
        XCTAssertEqual(table.count, built.forms.count)
        for (form, expected) in built.forms {
            let got = table[form]?.map { "\($0.infinitive)|\($0.tense.rawValue)|\($0.person)" }
            XCTAssertEqual(got, expected.map { "\($0.verb)|\($0.tense.rawValue)|\($0.person)" }, form)
        }
        XCTAssertNil(table["zzzzz"])
        XCTAssertNil(table["aaaaaaaaaaaaa"])
        // a form typed with a combining accent finds the composed one
        for form in table.accentedForms().prefix(200) {
            XCTAssertEqual(table[form.decomposedStringWithCanonicalMapping]?.count, table[form]?.count, form)
            XCTAssertNotNil(table[form])
        }
        XCTAssertEqual(Set(table.keys), Set(built.forms.keys))
    }

    /// The command and finite-form lookups the clitic code makes must give what building them from every form used to give.
    func testPronounLookupsMatchTablesBuiltFromEveryForm() {
        typealias Finite = (infinitive: String, tense: Tense, person: Int, shown: String)
        var imperatives: [String: [String]] = [:]
        var finite: [String: [String]] = [:]
        for (form, slots) in Self.buildFromSource().forms {
            for slot in slots {
                if slot.tense == .imperative { imperatives[form.searchKey, default: []].append("\(slot.verb)|\(slot.person)") }
                if slot.tense == .subjunctivePresent && slot.person == 3 { imperatives[form.searchKey, default: []].append("\(slot.verb)|3") }
                if slot.tense != .imperative { finite[form.searchKey, default: []].append("\(slot.verb)|\(slot.tense.rawValue)|\(slot.person)|\(form)") }
            }
        }
        for (key, expected) in imperatives {
            let got = (Clitics.imperatives[key] ?? []).map { "\($0.infinitive)|\($0.person)" }
            XCTAssertEqual(got.sorted(), expected.sorted(), key)
        }
        for (key, expected) in finite {
            let got = (Clitics.finiteForms[key] ?? []).map { "\($0.infinitive)|\($0.tense.rawValue)|\($0.person)|\($0.shown)" }
            XCTAssertEqual(got.sorted(), expected.sorted(), key)
        }
        XCTAssertNil(Clitics.finiteForms["zzzzz"])
        XCTAssertNil(Clitics.imperatives["zzzzz"])
    }
}
