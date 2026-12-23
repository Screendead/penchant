import Foundation

/// The mood vocabulary the wheel draws and `mood.log` checks ids against: `mood-vocabulary.json` in the app
/// bundle. Ids are permanent once sealed: a word is only ever added, never renamed or renumbered.
struct MoodVocabulary: Sendable {
    struct Family: Sendable, Identifiable, Hashable {
        let id: String
        let label: String
        let synonyms: [String]
        /// How pleasant, -1 to 1.
        var valence: Double = 0

        var side: Side { valence >= Side.edge ? .pleasant : valence <= -Side.edge ? .unpleasant : .middle }
    }

    /// A part of the wheel by how pleasant its families are.
    enum Side: Sendable, Hashable {
        case pleasant, middle, unpleasant

        static let edge = 0.4

        /// A number out of `outOf` said for mood: 6 to 10 of 10 pleasant, 5 the middle, 1 to 4 unpleasant.
        init(said: Int, outOf: Int) {
            let tenths = Double(said) * 10 / Double(max(outOf, 1))
            self = tenths > 5.5 ? .pleasant : tenths >= 4.5 ? .middle : .unpleasant
        }
    }

    /// A word on the wheel. One with no parent is a feeling, the wheel's outer ring; the rest hang under one.
    struct Word: Sendable, Identifiable, Hashable {
        let id: String
        let label: String
        let family: String
        let parent: String?
        let synonyms: [String]
    }

    /// Every family and word id.
    let ids: Set<String>
    /// Stamped on each new mood as `vocab`.
    let version: Int64
    /// In the wheel's order, clockwise from the top.
    let families: [Family]
    /// In the file's order.
    let words: [Word]
    /// The resource as shipped.
    let json: Data
    private let byID: [String: Word]
    /// A family's synonyms find its feelings.
    private let familySynonyms: [String: [String]]

    static let shared: MoodVocabulary = {
        let data =
            Bundle.main.url(forResource: "mood-vocabulary", withExtension: "json").flatMap { try? Data(contentsOf: $0) }
            ?? Data()
        return MoodVocabulary(json: data)
    }()

    init(json: Data) {
        self.json = json
        let file = try? JSONDecoder().decode(File.self, from: json)
        families = (file?.families ?? []).sorted { $0.order < $1.order }.map {
            Family(id: $0.id, label: $0.label, synonyms: $0.synonyms ?? [], valence: $0.valence ?? 0)
        }
        words = (file?.words ?? []).map {
            Word(id: $0.id, label: $0.label, family: $0.family, parent: $0.parent, synonyms: $0.synonyms ?? [])
        }
        version = file?.version ?? 1
        ids = Set(families.map(\.id) + words.map(\.id))
        byID = Dictionary(words.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        familySynonyms = Dictionary(families.map { ($0.id, $0.synonyms) }, uniquingKeysWith: { a, _ in a })
    }

    func word(_ id: String) -> Word? { byID[id] }
    func family(_ id: String) -> Family? { families.first { $0.id == id } }

    /// The word's label, else its family's, else "A feeling", as the frozen app shows an unknown id.
    func label(word: String?, family: String?) -> String {
        if let word, let w = byID[word] { return w.label }
        if let family, let f = self.family(family) { return f.label }
        return "A feeling"
    }

    /// A family's feelings, the wheel's outer ring.
    func feelings(in family: String) -> [Word] { words.filter { $0.family == family && $0.parent == nil } }

    /// Every word of a family, each feeling followed by the words under it.
    func words(in family: String) -> [Word] { feelings(in: family).flatMap { words(under: $0.id) } }

    /// A feeling and every word under it, at any depth.
    func words(under feeling: String) -> [Word] {
        guard let top = byID[feeling] else { return [] }
        var out = [top]
        var i = 0
        while i < out.count {
            let id = out[i].id
            out += words.filter { $0.parent == id }
            i += 1
        }
        return out
    }

    /// Words whose label or a synonym matches what was typed: a label that starts with it first, then a synonym
    /// that does, then any that contain it.
    func find(_ typed: String, limit: Int = 9) -> [Word] {
        let q = Self.fold(typed)
        guard !q.isEmpty else { return [] }
        var ranked: [(rank: Int, word: Word)] = []
        for w in words {
            let label = Self.fold(w.label)
            let syns = (w.synonyms + (w.parent == nil ? familySynonyms[w.family] ?? [] : [])).map(Self.fold)
            let rank: Int? =
                if label.hasPrefix(q) { 0 }
                else if syns.contains(where: { $0.hasPrefix(q) }) { 1 }
                else if label.contains(q) { 2 }
                else if syns.contains(where: { $0.contains(q) }) { 3 }
                else { nil }
            if let rank { ranked.append((rank, w)) }
        }
        return ranked.sorted { ($0.rank, $0.word.label) < ($1.rank, $1.word.label) }.prefix(limit).map(\.word)
    }

    private static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Makes `mood.log` and `mood.edit` refuse ids outside this vocabulary and stamp its version.
    @MainActor func install(on journal: JournalModel) {
        guard !ids.isEmpty else { return }
        let ids = ids
        journal.knownMoodID = { ids.contains($0) }
        journal.moodVocabulary = version
    }

    private struct File: Decodable {
        struct F: Decodable {
            let id: String
            let label: String
            let order: Int
            let valence: Double?
            let synonyms: [String]?
        }
        struct W: Decodable {
            let id: String
            let label: String
            let family: String
            let parent: String?
            let synonyms: [String]?
        }
        let version: Int64
        let families: [F]
        let words: [W]
    }
}
