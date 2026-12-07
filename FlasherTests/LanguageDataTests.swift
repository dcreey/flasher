import XCTest
@testable import Flasher

/// Spot checks of the conjugation engine on verbs every Spanish learner knows, plus the shape of the word data.
final class ConjugatorTests: XCTestCase {
    private func form(_ verb: String, _ tense: Tense, _ person: Int, file: StaticString = #filePath, line: UInt = #line) -> String? {
        guard let c = Conjugator.conjugate(verb) else { XCTFail("no conjugation for \(verb)", file: file, line: line); return nil }
        return c.form(tense, person)
    }

    func testRegularVerbsInTheCommonTenses() {
        XCTAssertEqual(form("hablar", .present, 0), "hablo")
        XCTAssertEqual(form("hablar", .present, 3), "hablamos")
        XCTAssertEqual(form("comer", .preterite, 2), "comió")
        XCTAssertEqual(form("vivir", .imperfect, 5), "vivían")
        XCTAssertEqual(form("hablar", .future, 0), "hablaré")
        XCTAssertEqual(form("comer", .conditional, 1), "comerías")
        XCTAssertEqual(form("hablar", .subjunctivePresent, 0), "hable")
    }

    func testIrregularVerbsEveryLearnerMeets() {
        XCTAssertEqual(form("ser", .present, 0), "soy")
        XCTAssertEqual(form("ser", .preterite, 0), "fui")
        XCTAssertEqual(form("ir", .preterite, 2), "fue")
        XCTAssertEqual(form("ir", .imperfect, 0), "iba")
        XCTAssertEqual(form("tener", .present, 0), "tengo")
        XCTAssertEqual(form("tener", .future, 0), "tendré")
        XCTAssertEqual(form("hacer", .preterite, 0), "hice")
        XCTAssertEqual(form("estar", .present, 0), "estoy")
        XCTAssertEqual(form("poder", .preterite, 0), "pude")
        XCTAssertEqual(form("decir", .future, 0), "diré")
    }

    func testStemChangesAndSpellingChanges() {
        XCTAssertEqual(form("pensar", .present, 0), "pienso")
        XCTAssertEqual(form("pensar", .present, 3), "pensamos")
        XCTAssertEqual(form("dormir", .present, 0), "duermo")
        XCTAssertEqual(form("pedir", .preterite, 2), "pidió")
        XCTAssertEqual(form("buscar", .preterite, 0), "busqué")
        XCTAssertEqual(form("llegar", .preterite, 0), "llegué")
        XCTAssertEqual(form("empezar", .preterite, 0), "empecé")
    }

    func testParticiplesAndGerunds() {
        XCTAssertEqual(Conjugator.conjugate("hablar")?.participle, "hablado")
        XCTAssertEqual(Conjugator.conjugate("hablar")?.gerund, "hablando")
        XCTAssertEqual(Conjugator.conjugate("escribir")?.participle, "escrito")
        XCTAssertEqual(Conjugator.conjugate("ver")?.participle, "visto")
        XCTAssertEqual(Conjugator.conjugate("leer")?.gerund, "leyendo")
        XCTAssertEqual(Conjugator.conjugate("dormir")?.gerund, "durmiendo")
    }

    func testReflexiveVerbsKeepTheirPronounAndAttachToCommands() throws {
        let c = try XCTUnwrap(Conjugator.conjugate("lavarse"))
        XCTAssertTrue(c.reflexive)
        XCTAssertEqual(c.form(.present, 0), "lavo")
        XCTAssertEqual(c.attachedImperativeOrForm(.imperative, 1), "lávate")
    }

    func testImperativeHasNoYoForm() throws {
        let c = try XCTUnwrap(Conjugator.conjugate("hablar"))
        XCTAssertNil(c.form(.imperative, 0))
        XCTAssertEqual(c.form(.imperative, 1), "habla")
    }

    func testEveryTenseHasSixPersonsForARegularVerb() throws {
        let c = try XCTUnwrap(Conjugator.conjugate("hablar"))
        for tense in Tense.allCases {
            XCTAssertEqual(c.forms[tense]?.count, 6, "\(tense)")
            if tense != .imperative { XCTAssertFalse(c.forms[tense]!.contains(where: { $0 == nil || $0 == "" }), "\(tense)") }
        }
    }

    func testNotAVerbDoesNotConjugate() {
        XCTAssertNil(Conjugator.conjugate("casa"))
        XCTAssertNil(Conjugator.conjugate(""))
    }

    func testEveryVerbInTheDictionaryConjugatesIntoAFullTable() {
        var broken: [String] = []
        // Known: a verb with a pronoun glued to a fixed phrase has no table
        let knownGaps: Set<String> = ["ponerle ganas"]
        for verb in Lexicon.shared.allWords where verb.partOfSpeech == .infinitive && !knownGaps.contains(verb.spanish) {
            guard let c = Conjugator.conjugate(verb.spanish) else { broken.append(verb.spanish); continue }
            for tense in Tense.allCases where tense != .imperative {
                if (c.forms[tense] ?? []).contains(where: { ($0 ?? "").isEmpty }) { broken.append("\(verb.spanish) \(tense)"); break }
            }
        }
        XCTAssertTrue(broken.isEmpty, "verbs that do not conjugate: \(broken.prefix(30))")
    }

    func testTensesBelongToTheRightMood() {
        XCTAssertEqual(Tense.present.mood, .indicative)
        XCTAssertEqual(Tense.subjunctiveImperfect.mood, .subjunctive)
        XCTAssertEqual(Tense.imperative.mood, .imperative)
        XCTAssertEqual(Set(Tense.tenses(in: .indicative)), [.present, .preterite, .imperfect, .future, .conditional])
    }
}

final class DiminutiveTests: XCTestCase {
    func testRegularDiminutivesPointBackToTheirWord() throws {
        let d = try XCTUnwrap(DiminutiveResolver.resolve("casita"))
        XCTAssertEqual(d.base.spanish, "casa")
        XCTAssertEqual(d.kind, .diminutive)
        XCTAssertEqual(d.meaning, "little house")
    }

    func testAccentsAndCaseDoNotMatter() {
        XCTAssertEqual(DiminutiveResolver.resolve("CASITA")?.base.spanish, "casa")
    }

    func testOrdinaryWordsAreNotDiminutives() {
        for word in ["casa", "perro", "hablar", "mesa", "zzzzz"] { XCTAssertNil(DiminutiveResolver.resolve(word), word) }
    }

    func testSearchKeyIgnoresAccentsAndCase() {
        XCTAssertEqual("Canción".searchKey, "cancion")
        XCTAssertEqual("  ÑANDÚ ".searchKey, "nandu")
    }
}

final class LexiconIntegrityTests: XCTestCase {
    /// Flashcard words need a meaning to show; a few dictionary-only slang entries are explained by a parenthetical alone.
    func testEveryWordHasASpanishAndEnglishMeaning() {
        let blank: (String) -> Bool = { $0.trimmingCharacters(in: .whitespaces).isEmpty }
        let badCards = SeedData.words.filter { blank($0.spanish) || blank($0.english) }
        XCTAssertTrue(badCards.isEmpty, "flashcards without a meaning: \(badCards.prefix(10).map(\.spanish))")
        let badEntries = Lexicon.shared.allWords.filter { blank($0.spanish) }
        XCTAssertTrue(badEntries.isEmpty)
    }

    func testWordIDsAreUniqueAndLookupMatches() {
        var seen = Set<String>(); var dupes: [String] = []
        for w in SeedData.words { if !seen.insert(w.id).inserted { dupes.append(w.id) } }
        XCTAssertTrue(dupes.isEmpty, "duplicate flashcard words: \(dupes.prefix(10))")
        for w in SeedData.words.prefix(500) { XCTAssertEqual(Lexicon.shared.wordsByID[w.id]?.spanish, w.spanish) }
    }

    func testFlashcardOrderIsSequentialAndSplitsIntoTenLevels() {
        // Orders rise through the deck (country swaps leave gaps, so they are not exactly 0, 1, 2...)
        let orders = SeedData.words.map(\.order)
        XCTAssertEqual(orders, orders.sorted())
        XCTAssertEqual((0..<10).map { SeedData.wordsInLevel($0).count }.reduce(0, +), SeedData.words.count)
        XCTAssertEqual(SeedData.sampleForLevel(3).count, 10)
    }

    func testNoWordKeepsStrayMarkupOrEdgeSpaces() {
        for w in SeedData.words {
            XCTAssertEqual(w.spanish, w.spanish.trimmingCharacters(in: .whitespaces), w.spanish)
            XCTAssertFalse(w.spanish.contains("<") || w.english.contains("<"), w.spanish)
            XCTAssertFalse(w.english.contains("&amp;") || w.english.contains("&quot;"), w.spanish)
        }
    }

    func testSentenceTextIsCleanedOfEntitiesAndTags() {
        let s = VocabSentence(wordID: "x", template: "Me gusta &amp; <i>eso</i>", full: "A &quot;b&quot;", translation: "I &lt;3 it")
        XCTAssertEqual(s.template, "Me gusta & eso")
        XCTAssertEqual(s.full, "A \"b\"")
        XCTAssertEqual(s.translation, "I <3 it")
    }

    func testEveryAchievementIsDefinedWithATitle() {
        for t in AchievementTrigger.allCases { XCTAssertFalse(t.rawValue.isEmpty) }
        XCTAssertFalse(AchievementTrigger.allCases.isEmpty)
    }
}
