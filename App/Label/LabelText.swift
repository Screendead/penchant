import Foundation

/// Picks a label's figures out of the lines Vision read. It never guesses: a figure is kept only when the label
/// states exactly one, beside the word that names it; anything less certain is left out. Characters are taken as
/// read (an O is never turned into a 0).
enum LabelText {
    /// A drink above this is not a drink: "100% recycled" falls out.
    static let maxAbv = 80.0
    /// Below this a volume is a dose or a typo, not a container.
    static let minMl = 5.0
    static let maxMl = 5000.0
    static let maxCaffeineMg = 1000.0
    static let maxNicotineMg = 100.0

    /// `name`: the line or lines printed largest, when the reader could tell.
    static func fields(_ lines: [String], name: String? = nil) -> LabelFields {
        let text = lines.map { line in
            raisedPoint.stringByReplacingMatches(in: line, range: NSRange(line.startIndex..., in: line), withTemplate: ".")
                .trimmingCharacters(in: .whitespaces)
        }.filter { !$0.isEmpty }
        let volume = sure(volumes(text))
        var fields = LabelFields(
            abv: sure(abvs(text)), volumeMl: volume, caffeineMg: sure(doses(text, word: caffeineWord, volume: volume, max: maxCaffeineMg)),
            nicotineMg: sure(doses(text, word: nicotineWord, volume: volume, max: maxNicotineMg)),
            name: name.map(tidyName), lines: text)
        let panel = nutrition(text)
        fields.per100 = panel.per100
        fields.perServing = panel.perServing
        fields.servingAmount = panel.serving
        if let mg = panel.per100["caffeineMg"] { fields.caffeineMg = volume.map { (mg * $0 / 10).rounded() / 10 } }
        return fields
    }

    /// "13·5%": British labels set the decimal point high, and Vision reads it as a bullet.
    private static let raisedPoint = try! NSRegularExpression(pattern: #"(?<=\d)\s?[·•‧∙⋅]\s?(?=\d)"#)

    // MARK: Nutrition panel

    /// A line of the panel itself, never the product's name.
    static func isPanel(_ line: String) -> Bool { has(panelWord, line) || rows.contains { has($0.word, line) } }

    private static let panelWord = try! NSRegularExpression(
        pattern: "nutrition|typical values|of which|per (100|pack|serving|portion)|reference intake", options: .caseInsensitive)

    /// A panel row's words, most specific first: "of which saturates" is not fat, "of which sugars" is not
    /// carbohydrate.
    private static let rows: [(word: NSRegularExpression, key: String)] = [
        ("saturate", "satFatG"), ("sugar", "sugarG"), (#"\benergy\b"#, "kcal"), (#"\bfat\b"#, "fatG"),
        ("carbohydrate", "carbG"), ("fib(re|er)", "fibreG"), ("protein", "proteinG"), (#"\bsalt\b"#, "saltG"),
    ].map { (try! NSRegularExpression(pattern: $0.0, options: .caseInsensitive), $0.1) }

    /// "Per 100g", and "Per 100gPer pack" where two headings are printed close.
    private static let per100 = try! NSRegularExpression(pattern: #"(?<!\d)100\s*(?:g|ml)(?:(?![a-z])|(?=per))"#, options: .caseInsensitive)
    private static let serving = try! NSRegularExpression(
        pattern: #"(?:per|/)\s*(?:serving|portion|pack)?\s*\(?\s*(\d{1,4}(?:[.,]\d)?)\s*(g|ml)\b|(\d{1,4}(?:[.,]\d)?)\s*(g|ml)\s*(?:serving|portion)"#,
        options: .caseInsensitive)
    private static let servingWord = try! NSRegularExpression(pattern: "serving|portion|per pack", options: .caseInsensitive)
    private static let gram = try! NSRegularExpression(pattern: number + #"\s*(g|mg)?\b(?!\s*%)"#, options: .caseInsensitive)
    private static let kcal = try! NSRegularExpression(pattern: number + #"\s*kcal\b"#, options: .caseInsensitive)
    private static let kj = try! NSRegularExpression(pattern: #"\bkj\b"#, options: .caseInsensitive)

    /// The panel's columns, read row by row: the first figure on a row is per 100 g or ml when the panel says so,
    /// the next per serving when it names one. A row with no figure, or a panel with neither heading, gives nothing.
    static func nutrition(_ text: [String]) -> (per100: [String: Double], perServing: [String: Double], serving: Double?) {
        let has100 = text.contains { has(per100, $0) }
        var servingAmount: Double?
        for line in text where servingAmount == nil {
            for m in matches(serving, line) where servingAmount == nil {
                let digits = group(m, 1, line) ?? group(m, 3, line)
                if let v = parse(digits), v > 0, v != 100 || !has100 { servingAmount = v }
            }
        }
        let hasServing = servingAmount != nil || text.contains { has(servingWord, $0) }
        guard has100 || hasServing else { return ([:], [:], servingAmount) }
        var hundred: [String: Double] = [:]
        var each: [String: Double] = [:]
        for (i, line) in text.enumerated() {
            guard let row = rows.first(where: { has($0.word, line) }) else { continue }
            if hundred[row.key] != nil || each[row.key] != nil { continue }
            var found = figures(row.key, line)
            if found.isEmpty, i + 1 < text.count, !rows.contains(where: { has($0.word, text[i + 1]) }) {
                found = figures(row.key, text[i + 1])
            }
            guard !found.isEmpty else { continue }
            if has100 {
                hundred[row.key] = found[0]
                if hasServing, found.count > 1 { each[row.key] = found[1] }
            } else {
                each[row.key] = found[0]
            }
        }
        // Caffeine as a row under the others is in their columns; "160 mg per can" beside the table is not.
        if has100, let first = text.firstIndex(where: { line in rows.contains { has($0.word, line) } }) {
            for i in text.indices where i > first && has(caffeineWord, text[i]) {
                var found = column(text[i])
                if found.isEmpty, bare(text[i], caffeineRow), i + 1 < text.count { found = column(text[i + 1]) }
                guard let mg = found.first else { continue }
                hundred["caffeineMg"] = mg
                if hasServing, found.count > 1 { each["caffeineMg"] = found[1] }
                break
            }
        }
        return (hundred, each, servingAmount)
    }

    /// The figures on one row, left to right: kcal for energy (kJ beside it is skipped), else grams, with an mg
    /// figure of salt read as grams.
    private static func figures(_ key: String, _ line: String) -> [Double] {
        if key == "kcal" { return matches(kcal, line).compactMap { parse(group($0, 1, line)) }.filter { $0 <= 900 } }
        // Words on the row, such as "of which", are not figures; nor is a kJ figure that sits on a fat row.
        let clean = has(kj, line) ? "" : line
        return matches(gram, clean).compactMap { m in
            guard let v = parse(group(m, 1, clean)) else { return nil }
            let mg = group(m, 2, clean)?.lowercased() == "mg"
            let g = mg ? v / 1000 : v
            return g <= 100 ? g : nil
        }
    }

    /// The mg figures of a caffeine row that holds nothing else.
    private static func column(_ line: String) -> [Double] {
        let figures = matches(mg, line)
        let rest = mg.stringByReplacingMatches(in: line, range: NSRange(line.startIndex..., in: line), withTemplate: "")
        guard bare(rest, caffeineRow), figures.allSatisfy({ group($0, 3, line) == nil }) else { return [] }
        return figures.compactMap { parse(group($0, 1, line)) }.filter { $0 > 0 && $0 <= maxCaffeineMg }
    }

    /// "RIOJA Reserva" -> "Rioja Reserva".
    static func tidyName(_ s: String) -> String {
        s.split(separator: " ").map { w in
            w.uppercased() == w ? w.prefix(1) + w.dropFirst().lowercased() : Substring(w)
        }.joined(separator: " ")
    }

    // MARK: Patterns

    /// Digits with at most one decimal mark. A comma before three digits is grouping, which no figure on a drink
    /// needs, so such a number is not read.
    private static let number = #"(?<![\d.,])(\d{1,4}(?:[.,]\d{1,2})?)(?![.,]?\d)"#
    private static let percent = try! NSRegularExpression(pattern: number + #"\s*%"#)
    private static let volume = try! NSRegularExpression(
        pattern: number + #"\s*(ml|cl|l|litres?|liters?)\b"#, options: .caseInsensitive)
    private static let mg = try! NSRegularExpression(
        pattern: number + #"\s*mg\b(?:\s*(?:/|per)\s*(\d{1,4})?\s*(ml|cl|l)\b)?"#, options: .caseInsensitive)
    private static let abvWord = try! NSRegularExpression(
        pattern: #"\b(alc|alcohol|abv|vol|volume)\b"#, options: .caseInsensitive)
    private static let caffeineWord = try! NSRegularExpression(pattern: "caff?ein", options: .caseInsensitive)
    private static let caffeineRow = try! NSRegularExpression(pattern: #"\bcaff?eine?\b"#, options: .caseInsensitive)
    private static let nicotineWord = try! NSRegularExpression(pattern: "nicotin", options: .caseInsensitive)
    /// A volume after "per" or "/" is what a figure is given against, not the container.
    private static let perBefore = try! NSRegularExpression(pattern: #"(?:per|/)\s*$"#, options: .caseInsensitive)
    private static let letter = try! NSRegularExpression(pattern: "[a-z]", options: .caseInsensitive)

    // MARK: Fields

    private static func abvs(_ text: [String]) -> [Double] {
        func anchoredLine(_ j: Int) -> Bool {
            j >= 0 && j < text.count && has(abvWord, text[j]) && !has(percent, text[j]) && !has(volume, text[j])
        }
        var found: [Double] = []
        for (i, line) in text.enumerated() {
            let ms = matches(percent, line)
            guard !ms.isEmpty else { continue }
            let anchored = has(abvWord, line) || (bare(line, percent) && (anchoredLine(i - 1) || anchoredLine(i + 1)))
            guard anchored else { continue }
            for m in ms {
                if let v = parse(group(m, 1, line)), v > 0, v <= maxAbv { found.append(v) }
            }
        }
        return found
    }

    private static func volumes(_ text: [String]) -> [Double] {
        var found: [Double] = []
        for line in text {
            for m in matches(volume, line) {
                guard let whole = Range(m.range, in: line) else { continue }
                if has(perBefore, String(line[..<whole.lowerBound])) { continue }
                guard let amount = parse(group(m, 1, line)), amount > 0 else { continue }
                let unit = (group(m, 2, line) ?? "").lowercased()
                let ml = unit == "ml" ? amount : unit == "cl" ? amount * 10 : amount * 1000
                if ml >= minMl, ml <= maxMl { found.append(ml) }
            }
        }
        return found
    }

    /// An mg figure that `word` labels, on its line or alone on the line after; a per-volume figure only times the
    /// one container volume found.
    private static func doses(_ text: [String], word: NSRegularExpression, volume: Double?, max: Double) -> [Double] {
        var found: [Double] = []
        for (i, line) in text.enumerated() {
            let labelled =
                has(word, line) || (i > 0 && has(word, text[i - 1]) && !has(mg, text[i - 1]) && bare(line, mg))
            guard labelled else { continue }
            for m in matches(mg, line) {
                guard let dose = parse(group(m, 1, line)), dose > 0 else { continue }
                if let perUnit = group(m, 3, line)?.lowercased() {
                    guard let volume else { continue }
                    let per = (parse(group(m, 2, line)) ?? 1) * (perUnit == "cl" ? 10 : perUnit == "l" ? 1000 : 1)
                    let total = dose * volume / per
                    if total > 0, total <= max { found.append(total) }
                } else if dose <= max {
                    found.append(dose)
                }
            }
        }
        return found
    }

    // MARK: Helpers

    /// The one value stated, or nil when there were none or several that differ.
    private static func sure(_ values: [Double]) -> Double? {
        var kept: [Double] = []
        for v in values where !kept.contains(where: { abs($0 - v) <= 0.001 * Swift.max($0, v) }) { kept.append(v) }
        return kept.count == 1 ? (kept[0] * 10).rounded() / 10 : nil
    }

    /// The line holds nothing but the value and its unit, so a word on the line beside it can name it.
    private static func bare(_ line: String, _ value: NSRegularExpression) -> Bool {
        let rest = value.stringByReplacingMatches(
            in: line, range: NSRange(line.startIndex..., in: line), withTemplate: "")
        return !has(letter, rest)
    }

    private static func has(_ re: NSRegularExpression, _ s: String) -> Bool {
        re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }

    private static func matches(_ re: NSRegularExpression, _ s: String) -> [NSTextCheckingResult] {
        re.matches(in: s, range: NSRange(s.startIndex..., in: s))
    }

    private static func group(_ m: NSTextCheckingResult, _ i: Int, _ s: String) -> String? {
        Range(m.range(at: i), in: s).map { String(s[$0]) }
    }

    private static func parse(_ digits: String?) -> Double? {
        digits.flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) }
    }
}
