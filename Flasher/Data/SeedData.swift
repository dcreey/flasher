import Foundation

enum SeedData {
    /// Number of sessions a word must be answered correctly to be "learned"
    static let neededSessions = 5

    // MARK: - Level helpers (10 levels, each = 10% of vocabulary)

    static func level(for word: Word) -> Int {
        guard !words.isEmpty else { return 0 }
        return min(word.order * 10 / words.count, 9)
    }

    static func wordsInLevel(_ level: Int) -> [Word] {
        words.filter { self.level(for: $0) == level }
    }

    // MARK: - Percentile (0–99)

    static func percentile(for word: Word) -> Int {
        guard !words.isEmpty else { return 0 }
        return min(word.order * 100 / words.count, 99)
    }

    // MARK: - Placement sampling

    /// Returns 10 words for the given level (0–9), one from each 1% sub-bucket within it.
    static func sampleForLevel(_ level: Int) -> [Word] {
        let total = words.count
        return (0..<10).compactMap { i -> Word? in
            let pct = level * 10 + i          // e.g. level 0 → percentiles 0–9
            let start = pct * total / 100
            let end   = min((pct + 1) * total / 100, total)
            guard start < end else { return nil }
            return Array(words[start..<end]).randomElement()
        }
    }

    /// Example sentences by word, read from the generated sentences.tsv the first time a word is asked for.
    static let sentencesByWord = SentenceIndex()

    // MARK: - Sentence lookup

    /// One word's sentences: its hand-written ones if any pass the checks, else template ones. Used to generate sentences.tsv.
    static func sentences(for word: Word, crafted: [String: [(String, String, String)]]) -> [VocabSentence] {
        if let sentences = crafted[word.spanish], !sentences.isEmpty {
            let valid = sentences.filter { isUsableSentence(full: $0.1, translation: $0.2) }
            if !valid.isEmpty {
                return valid.map { VocabSentence(wordID: word.spanish, template: $0.0, full: $0.1, translation: $0.2) }
            }
        }
        return templateSentences(for: word)
    }

    static func isUsableSentence(full: String, translation: String) -> Bool {
        let t = translation.trimmingCharacters(in: .whitespaces)
        let s = full.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, t != "-" else { return false }
        // Subtitle formatting artifacts
        if t.contains(">>") || t.contains("-->") { return false }
        // Timestamp pattern
        if t.range(of: #"\d{2}:\d{2}:\d{2}"#, options: .regularExpression) != nil { return false }
        // Subtitle number prefix in Spanish (e.g. "528 00:43:28")
        if s.range(of: #"^\d+ \d{2}:\d{2}"#, options: .regularExpression) != nil { return false }
        // Trailing noise artifacts from scrape
        if t.contains("hehehe") || t.hasSuffix(".he") { return false }
        // Encoding artifacts: mid-word ? means accented char got garbled (e.g. "opci?n", "cu?l")
        if s.range(of: #"[a-zA-Z]\?[a-zA-Z]"#, options: .regularExpression) != nil { return false }
        // Translation wildly out of proportion to Spanish
        let ratio = Double(t.count) / Double(max(s.count, 1))
        if ratio > 5 || ratio < 0.1 { return false }
        return true
    }
}

/// A word's example sentences, read from the bundled sentences.tsv: one row per sentence (word, blank-template, full, English),
/// the rows of a word together. The file is generated ahead of time (hand-written sentences that pass the quality checks, else
/// template ones; see SentenceDataTests), so the app does no checking or building: it notes where each word's rows start and
/// reads a word's rows the first time it is asked for. Reads like a dictionary: `index["casa"]`.
final class SentenceIndex: @unchecked Sendable {
    private let lock = NSLock()
    private var parsed: [String: [VocabSentence]] = [:]
    private lazy var file: Data = {
        guard let url = Bundle.main.url(forResource: "sentences", withExtension: "tsv"),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return Data() }
        return data
    }()
    /// Where each word's rows are in the file.
    private lazy var rows: [String: Range<Int>] = {
        var map: [String: Range<Int>] = [:]
        file.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard let base = raw.baseAddress else { return }
            var start = 0
            var currentKey: String?
            var keyStart = 0
            while start < raw.count {
                let lineEnd = memchr(base + start, 10, raw.count - start).map { base.distance(to: $0) } ?? raw.count
                if let tab = memchr(base + start, 9, lineEnd - start).map({ base.distance(to: $0) }) {
                    let key = String(decoding: UnsafeRawBufferPointer(start: base + start, count: tab - start), as: UTF8.self)
                    if key != currentKey {
                        if let currentKey { map[currentKey] = keyStart..<start }
                        currentKey = key
                        keyStart = start
                    }
                }
                start = lineEnd + 1
            }
            if let currentKey { map[currentKey] = keyStart..<min(start, raw.count) }
        }
        return map
    }()

    subscript(spanish: String) -> [VocabSentence]? {
        lock.lock(); defer { lock.unlock() }
        if let sentences = parsed[spanish] { return sentences.isEmpty ? nil : sentences }
        guard let range = rows[spanish] else { return nil }
        let text = String(decoding: file[range], as: UTF8.self)
        var sentences: [VocabSentence] = []
        for line in text.split(separator: "\n") {
            let cols = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard cols.count == 4 else { continue }
            sentences.append(VocabSentence(wordID: spanish, template: String(cols[1]), full: String(cols[2]), translation: String(cols[3])))
        }
        parsed[spanish] = sentences
        return sentences.isEmpty ? nil : sentences
    }
}
