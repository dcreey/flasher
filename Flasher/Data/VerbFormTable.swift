import Foundation

/// Every conjugated form of every verb, read straight from the bundled verbforms.bin (generated ahead of time, see
/// VerbFormDataTests) instead of built at launch. The file is mapped into memory and searched in place, so nothing is parsed or
/// built: opening the table costs almost nothing and a lookup touches only the pages it needs. Reads like a dictionary:
/// `table["manches"]` gives the slots, `table.keys` lists the forms.
///
/// File layout, all numbers little-endian UInt32: magic, form count, slot count, verb count; then form offsets (count + 1),
/// slot starts (count + 1), slots, verb offsets (count + 1); then the text of the forms followed by the text of the verbs.
/// Forms are sorted by their UTF-8 bytes. A slot is verb << 16 | tense << 8 | person.
final class FormTable: @unchecked Sendable {
    static let magic: UInt32 = 0x3154_4656   // "VFT1"

    private let base: UnsafeRawPointer
    private let size: Int
    let count: Int
    private let slotCount: Int
    private let verbCount: Int
    private let formOffsets: UnsafePointer<UInt32>
    private let slotStarts: UnsafePointer<UInt32>
    private let slots: UnsafePointer<UInt32>
    private let verbOffsets: UnsafePointer<UInt32>
    private let text: UnsafePointer<UInt8>
    private let verbs: [String]
    private let tenses = Tense.allCases

    /// An empty table, for when the file is missing.
    private init() {
        base = UnsafeRawPointer(bitPattern: 1)!; size = 0; count = 0; slotCount = 0; verbCount = 0
        let empty = UnsafeMutablePointer<UInt32>.allocate(capacity: 2); empty.initialize(repeating: 0, count: 2)
        formOffsets = UnsafePointer(empty); slotStarts = UnsafePointer(empty); slots = UnsafePointer(empty); verbOffsets = UnsafePointer(empty)
        text = UnsafePointer(UnsafeMutablePointer<UInt8>.allocate(capacity: 1))
        verbs = []
    }

    init?(url: URL) {
        let fd = open(url.path, O_RDONLY)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_size >= 16 else { return nil }
        let length = Int(info.st_size)
        guard let map = mmap(nil, length, PROT_READ, MAP_PRIVATE, fd, 0), map != MAP_FAILED else { return nil }
        let start = UnsafeRawPointer(map)
        base = start
        size = length
        let header = start.assumingMemoryBound(to: UInt32.self)
        guard header[0] == Self.magic else { return nil }
        count = Int(header[1]); slotCount = Int(header[2]); verbCount = Int(header[3])
        var cursor = 16
        func section(_ n: Int) -> UnsafePointer<UInt32> {
            let pointer = (start + cursor).assumingMemoryBound(to: UInt32.self)
            cursor += n * 4
            return pointer
        }
        formOffsets = section(count + 1)
        slotStarts = section(count + 1)
        slots = section(slotCount)
        verbOffsets = section(verbCount + 1)
        guard cursor <= length else { return nil }
        text = (start + cursor).assumingMemoryBound(to: UInt8.self)
        var names: [String] = []
        names.reserveCapacity(verbCount)
        for i in 0..<verbCount {
            let start = Int(verbOffsets[i]), end = Int(verbOffsets[i + 1])
            names.append(String(decoding: UnsafeBufferPointer(start: text + start, count: end - start), as: UTF8.self))
        }
        verbs = names
    }

    static let shared: FormTable = {
        guard let url = Bundle.main.url(forResource: "verbforms", withExtension: "bin"), let table = FormTable(url: url) else { return FormTable() }
        return table
    }()

    private func form(at i: Int) -> UnsafeBufferPointer<UInt8> {
        UnsafeBufferPointer(start: text + Int(formOffsets[i]), count: Int(formOffsets[i + 1] - formOffsets[i]))
    }

    private func slots(at i: Int) -> [VerbForms.Slot] {
        (Int(slotStarts[i])..<Int(slotStarts[i + 1])).map { n in
            let packed = slots[n]
            return VerbForms.Slot(infinitive: verbs[Int(packed >> 16)], tense: tenses[Int((packed >> 8) & 0xFF)], person: Int(packed & 0xFF))
        }
    }

    subscript(key: String) -> [VerbForms.Slot]? {
        // Strings that look alike but are spelled with combining accents are the same key, as in a dictionary
        var key = key.utf8.allSatisfy { $0 < 128 } ? key : key.precomposedStringWithCanonicalMapping
        return key.withUTF8 { needle -> [VerbForms.Slot]? in
            var low = 0, high = count
            while low < high {
                let mid = (low + high) / 2
                let candidate = form(at: mid)
                let common = min(candidate.count, needle.count)
                var order = common == 0 ? 0 : Int(memcmp(candidate.baseAddress!, needle.baseAddress!, common))
                if order == 0 { order = candidate.count - needle.count }
                if order == 0 { return slots(at: mid) }
                if order < 0 { low = mid + 1 } else { high = mid }
            }
            return nil
        }
    }

    /// Every form, in sorted order.
    var keys: LazyMapSequence<Range<Int>, String> {
        (0..<count).lazy.map { String(decoding: self.form(at: $0), as: UTF8.self) }
    }

    /// The forms with an accent or ñ, found without making strings of the rest.
    func accentedForms() -> [String] {
        (0..<count).compactMap { i in
            let bytes = form(at: i)
            return bytes.contains(where: { $0 > 127 }) ? String(decoding: bytes, as: UTF8.self) : nil
        }
    }

    /// Every form with its slots.
    func forEachForm(_ body: (String, [VerbForms.Slot]) -> Void) {
        for i in 0..<count { body(String(decoding: form(at: i), as: UTF8.self), slots(at: i)) }
    }

    /// The bytes of a table: `forms` maps each (lowercased) form to its slots as (verb, tense, person).
    static func encode(_ forms: [String: [(verb: String, tense: Tense, person: Int)]]) -> Data {
        let keys = forms.keys.map { $0.precomposedStringWithCanonicalMapping }.sorted { Array($0.utf8).lexicographicallyPrecedes(Array($1.utf8)) }
        var verbIDs: [String: Int] = [:]
        var verbNames: [String] = []
        var slotWords: [UInt32] = []
        var starts: [UInt32] = []
        let tenseIndex = Dictionary(uniqueKeysWithValues: Tense.allCases.enumerated().map { ($1, $0) })
        let lookup = Dictionary(uniqueKeysWithValues: forms.map { ($0.key.precomposedStringWithCanonicalMapping, $0.value) })
        for key in keys {
            starts.append(UInt32(slotWords.count))
            for slot in lookup[key] ?? [] {
                let id: Int
                if let known = verbIDs[slot.verb] { id = known } else { id = verbNames.count; verbIDs[slot.verb] = id; verbNames.append(slot.verb) }
                slotWords.append(UInt32(id) << 16 | UInt32(tenseIndex[slot.tense]!) << 8 | UInt32(slot.person))
            }
        }
        starts.append(UInt32(slotWords.count))
        var text = Data()
        var formOffsets: [UInt32] = []
        for key in keys { formOffsets.append(UInt32(text.count)); text.append(contentsOf: Array(key.utf8)) }
        formOffsets.append(UInt32(text.count))
        var verbOffsets: [UInt32] = []
        for name in verbNames { verbOffsets.append(UInt32(text.count)); text.append(contentsOf: Array(name.utf8)) }
        verbOffsets.append(UInt32(text.count))
        var out = Data()
        func put(_ numbers: [UInt32]) { for n in numbers { withUnsafeBytes(of: n.littleEndian) { out.append(contentsOf: $0) } } }
        put([magic, UInt32(keys.count), UInt32(slotWords.count), UInt32(verbNames.count)])
        put(formOffsets); put(starts); put(slotWords); put(verbOffsets)
        out.append(text)
        return out
    }
}
