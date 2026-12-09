import XCTest
@testable import Flasher

/// The dictionary ranks the strongest relationship first: exact matches (weighted by how early the meaning comes and
/// how common the word is), then a word inside a longer meaning, then prefixes and substrings, then misspellings.
final class SearchRankingTests: XCTestCase {
    private func top(_ query: String, _ n: Int, scope: SearchScope = .all) -> [String] {
        DictionaryIndex.search(query, scope: scope).prefix(n).map(\.word.spanish)
    }

    private func assertTop(_ query: String, _ n: Int, contains expected: [String], scope: SearchScope = .all, line: UInt = #line) {
        let found = top(query, n, scope: scope)
        for word in expected { XCTAssertTrue(found.contains(word), "\(query): \(word) not in top \(n): \(found)", line: line) }
    }

    func testCommonEnglishWordsFindTheirEverydaySpanish() {
        assertTop("test", 5, contains: ["prueba", "examen"])
        assertTop("exam", 3, contains: ["examen"])
        assertTop("house", 3, contains: ["casa"])
        assertTop("dog", 3, contains: ["perro"])
        assertTop("run", 5, contains: ["correr"])
        assertTop("eat", 3, contains: ["comer"])
        assertTop("to eat", 3, contains: ["comer"])
        assertTop("red", 5, contains: ["rojo"])
        assertTop("owner", 3, contains: ["dueño"])
        assertTop("landlord", 5, contains: ["dueño"])
        assertTop("proof", 3, contains: ["prueba"])
        assertTop("teacher", 5, contains: ["maestro", "profesor"])
    }

    func testSpanishWordsComeFirstForThemselves() {
        XCTAssertEqual(top("casa", 1).first, "casa")
        XCTAssertEqual(top("prueba", 1).first, "prueba")
        XCTAssertEqual(top("el profesor", 1).first, "profesor")
        XCTAssertEqual(top("profesoras", 1).first, "profesor")
        XCTAssertEqual(top("duena", 1).first, "dueño")
    }

    /// Exact matches outrank prefixes, which outrank misspellings.
    func testBandsStayInOrder() {
        let results = top("test", 40)
        let testament = results.firstIndex(of: "testamento")
        if let testament, let prueba = results.firstIndex(of: "prueba") { XCTAssertLessThan(prueba, testament) }
        // A misspelling still finds the word when nothing matches directly
        assertTop("perrro", 3, contains: ["perro"], scope: .spanish)
        assertTop("hablr", 3, contains: ["hablar"], scope: .spanish)
        assertTop("hosue", 5, contains: ["casa"], scope: .english)
    }

    func testSearchIsQuickOnceBuilt() {
        DictionaryIndex.warmUp()
        let start = Date()
        for q in ["test", "casa", "landlord", "profesora", "hablar", "run", "perro"] { _ = DictionaryIndex.search(q, scope: .all) }
        let average = Date().timeIntervalSince(start) / 7
        XCTAssertLessThan(average, 0.25, "average search took \(Int(average * 1000)) ms")
        print("SEARCH_AVERAGE_MS \(Int(average * 1000))")
    }

    /// A conjugated form that isn't a word of its own leads to its verb, with or without the accents.
    func testConjugatedFormsFindTheirVerbFirst() {
        XCTAssertEqual(top("apuñaló", 1).first, "apuñalar")
        XCTAssertEqual(top("apunalo", 1).first, "apuñalar")
        let note = DictionaryIndex.search("apuñaló", scope: .all).first?.senseNote ?? ""
        XCTAssertTrue(note.contains("Pretérito, él / ella / usted"), note)
        XCTAssertEqual(top("apuñalaron", 1).first, "apuñalar")
        XCTAssertEqual(top("hablamos", 1).first, "hablar")
        // A word that is also a form keeps its own entry first
        XCTAssertEqual(top("casa", 1).first, "casa")
        XCTAssertEqual(top("año", 1).first, "año")
    }

    func testMexicanWordsAreInTheDictionary() {
        XCTAssertEqual(top("besada", 1).first, "besada")
        XCTAssertEqual(top("besadas", 1).first, "besada")
        XCTAssertEqual(top("gamuza", 1).first, "gamuza")
        XCTAssertEqual(DictionaryIndex.search("suede", scope: .english).prefix(3).map(\.word.spanish).contains("gamuza"), true)
        XCTAssertTrue(Lexicon.shared.meanings(for: "gamuza").first?.senses.first?.fromMexico == true)
    }

    func testVerbPagesNameTheirNoun() {
        func nouns(_ verb: String) -> [String] { VerbNouns.nouns(for: Lexicon.shared.wordsByID[verb]!).map(\.spanish) }
        XCTAssertEqual(nouns("cobrar").first, "cobro")
        XCTAssertEqual(nouns("beber").first, "bebida")
        XCTAssertEqual(nouns("trabajar").first, "trabajo")
        XCTAssertEqual(nouns("amar").first, "amor")
        XCTAssertEqual(nouns("ayudar").first, "ayuda")
        XCTAssertEqual(nouns("apuñalar").first, "apuñalamiento")
        XCTAssertEqual(nouns("viajar").first, "viaje")
        XCTAssertEqual(nouns("correr").first, "carrera")
        // No noun of its own, or not a verb: nothing
        XCTAssertTrue(nouns("ser").isEmpty)
        XCTAssertTrue(VerbNouns.nouns(for: Lexicon.shared.wordsByID["casa"]!).isEmpty)
        // Most verbs get a noun with a page to open
        let verbs = Lexicon.shared.allWords.filter { $0.partOfSpeech == .infinitive && !$0.spanish.contains(" ") }
        let withNoun = verbs.filter { !VerbNouns.nouns(for: $0).isEmpty }.count
        print("VERBS_WITH_NOUN \(withNoun) of \(verbs.count)")
        XCTAssertGreaterThan(Double(withNoun) / Double(verbs.count), 0.7)
    }
}

/// Mexican wording that has no entry of its own still finds the word it replaces.
final class MexicanAliasSearchTests: XCTestCase {
    func testChecarFindsChequearAheadOfLookAlikes() {
        UserDefaults.standard.set("mexico", forKey: AppSettings.countryKey)
        let hits = DictionaryIndex.search("checar", scope: .all).map(\.word.spanish)
        XCTAssertEqual(hits.first, "chequear", "got \(hits.prefix(5))")
    }
}
