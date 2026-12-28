import Foundation

/// What the tag picker offers and finds, as the frozen app's `trigger_usage.dart` and `trigger_tree.dart` do.
extension TriggerTree {
    /// "Feeling": the mood wheel asks this, so the picker leaves it out.
    public static let feelings = "feeling"

    /// A tag's own label, for a chip: "With friends", or the person's words as written.
    public static func short(_ trigger: String) -> String { labels(trigger)?.last ?? trigger }

    /// The area a tag sits under: "social" for `social/friends`; nil for the person's own words.
    public static func area(_ trigger: String) -> String? {
        labels(trigger) == nil ? nil : trigger.split(separator: separator).first.map(String.init)
    }

    /// The tags used most, first; a tie goes to the one used most recently. `recent` is each entry's tags, newest
    /// entry first.
    public static func usual(_ recent: [[String]], most: Int = 6) -> [String] {
        Array(ranked(recent).prefix(most).map(\.tag))
    }

    /// The person's own words, once used `uses` times.
    public static func own(_ recent: [[String]], uses: Int = 3) -> [String] {
        ranked(recent.map { $0.filter(isFreeText) }).filter { $0.count >= uses }.map(\.tag)
    }

    private static func ranked(_ recent: [[String]]) -> [(tag: String, count: Int)] {
        var counts: [String: Int] = [:]
        var last: [String: Int] = [:]
        for (i, tags) in recent.enumerated() {
            for tag in Set(tags) {
                counts[tag, default: 0] += 1
                if last[tag] == nil { last[tag] = i }
            }
        }
        return counts.map { ($0.key, $0.value) }.sorted {
            $0.1 != $1.1 ? $0.1 > $1.1 : (last[$0.0]!, $0.0) < (last[$1.0]!, $1.0)
        }
    }

    /// The paths whose labels hold every word of `query` as the start of a word, an area's label counting for its
    /// tags: those matched on their own label first, then the rest, each in tree order, areas before their tags.
    public static func search(_ query: String, in roots: [Node] = roots) -> [String] {
        let terms = words(query)
        guard !terms.isEmpty else { return [] }
        func holds(_ words: [String]) -> Bool { terms.allSatisfy { t in words.contains { $0.hasPrefix(t) } } }
        var own: [String] = []
        var byArea: [String] = []
        for area in roots {
            let areaWords = words(area.label)
            if holds(areaWords) { own.append(area.id) }
            for tag in area.children {
                let tagWords = words(tag.label)
                let path = "\(area.id)\(separator)\(tag.id)"
                if holds(tagWords) { own.append(path) } else if holds(areaWords + tagWords) { byArea.append(path) }
            }
        }
        return own + byArea
    }

    /// Whether `query` names `label` exactly, ignoring case, accents and spacing.
    public static func names(_ label: String, _ query: String) -> Bool { words(label) == words(query) }

    private static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en"))
            .replacing("'", with: "").replacing("\u{2019}", with: "")
            .split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.map(String.init)
    }

    /// `tags` with `path` put on or taken off. Inside an area a tag replaces the bare area, as the old picker did; at
    /// `most` nothing more goes on.
    public static func toggled(_ path: String, in tags: [String], most: Int) -> [String] {
        if tags.contains(path) { return tags.filter { $0 != path } }
        let parent = area(path).flatMap { $0 != path && tags.contains($0) ? $0 : nil }
        guard parent != nil || tags.count < most else { return tags }
        return tags.filter { $0 != parent } + [path]
    }
}
