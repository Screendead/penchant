import Actions
import CoachPhone
import Engine
import Foundation
import Store

/// A `CoachMessage` as the `coachThread` envelope holds it, and back. Every block kind has a type; a block this
/// build cannot read again shows as its `alt` sentence.
enum ThreadCoding {
    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .millisecondsSince1970
        e.outputFormatting = .sortedKeys
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .millisecondsSince1970
        return d
    }()

    // MARK: Message

    static func envelope(_ m: CoachMessage) -> ThreadMessage {
        let blocks = m.blocks.map(block)
        let said = m.blocks.compactMap { if case .text(let s) = $0.kind { s } else { nil } }
        var text = said.isEmpty ? blocks.map(\.alt).filter { !$0.isEmpty }.joined(separator: " ") : said.joined(separator: "\n")
        if text.isEmpty, !m.photos.isEmpty { text = m.photos.count == 1 ? "A photo." : "\(m.photos.count) photos." }
        var ability: String?
        var by = "phone"
        if case .claude(let a) = m.answeredBy {
            by = "claude"
            ability = a?.rawValue
        }
        return ThreadMessage(
            role: m.from == .person ? .person : .coach, text: text, answeredBy: by, ability: ability,
            read: m.read.flatMap(value), blocks: blocks, spoken: m.spoken, answers: m.answers, photos: m.photos)
    }

    /// The envelope's JSON as `thread.add` and `thread.change` take it; nil when it cannot fit the bound.
    static func text(of m: CoachMessage) -> String? {
        envelope(m).fitted().map { String(decoding: JSON.encode($0.json), as: UTF8.self) }
    }

    static func message(_ r: SealedRecord) -> CoachMessage? {
        guard let o = r.opened, let t = ThreadMessage.read(o) else { return nil }
        return message(t, id: r.id, at: r.createdAt.date)
    }

    static func message(_ t: ThreadMessage, id: String, at: Date) -> CoachMessage? {
        var blocks = t.blocks.compactMap(block)
        if blocks.isEmpty, t.photos.isEmpty, !t.text.isEmpty { blocks = [CoachBlock(.text(t.text))] }
        guard !blocks.isEmpty || !t.photos.isEmpty else { return nil }
        let answered: CoachMessage.Answerer =
            t.answeredBy == "claude" ? .claude(t.ability.flatMap(Ability.init(rawValue:))) : .phone
        return CoachMessage(
            id: id, from: t.role == .person ? .person : .coach, at: at, blocks: blocks, spoken: t.spoken,
            answeredBy: answered, read: t.read.flatMap { decode(ReadLine.self, $0) }, answers: t.answers, photos: t.photos)
    }

    // MARK: Blocks

    static func block(_ b: CoachBlock) -> ThreadMessage.Block {
        var f = JSONObject()
        let type: String
        let alt: String
        switch b.kind {
        case .text(let s):
            (type, alt) = ("text", s)
        case .receipt(let words, let undo, let refused):
            (type, alt) = ("receipt", words)
            f["words"] = .string(words)
            if let undo { f["undo"] = .string(undo) }
            if refused { f["refused"] = .bool(true) }
        case .review(let heard, let items):
            (type, alt) = ("review", "Read from what you said: \(heard)")
            f["heard"] = .string(heard)
            f["items"] = .array(items.map(review))
        case .moodWheel(let said, let outOf):
            (type, alt) = ("moodWheel", "A mood of \(said) out of \(outOf).")
            f["said"] = .int(Int64(said))
            f["outOf"] = .int(Int64(outOf))
        case .confirm(let proposal):
            (type, alt) = ("confirm", proposal.line)
            f["line"] = .string(proposal.line)
            switch proposal {
            case .settings(let p):
                f["changes"] = .array(
                    SettingKey.allCases.compactMap { k in
                        p.changes[k].flatMap(value).map { .object(JSONObject(["key": .string(k.rawValue), "value": $0])) }
                    })
            case .action(let p):
                f["tool"] = .string(p.action.tool)
                f["input"] = value(p.action.input)
                f["button"] = .string(p.button)
            }
        case .link(let label, let target, let button):
            (type, alt) = ("link", label)
            f["label"] = .string(label)
            if let t = self.target(target) { f["target"] = t }
            if button { f["style"] = .string("button") }
        case .stat(let s):
            (type, alt) = ("stat", s)
            f["text"] = .string(s)
        case .replies(let options):
            (type, alt) = ("replies", options.joined(separator: " / "))
            f["options"] = .array(options.map(JSONValue.string))
        case .flow(let label, let route):
            (type, alt) = ("flow", label)
            f["label"] = .string(label)
            if let t = self.target(.flow(route)) { f["target"] = t }
        case .checkIn(let promptID, let closesAt):
            (type, alt) = ("checkIn", "A check-in.")
            f["promptId"] = .string(promptID)
            f["closesAt"] = .int(ms(closesAt))
        case .day(let day):
            (type, alt) = ("day", "The day \(day.text).")
            f["day"] = .string(day.text)
        case .needs:
            (type, alt) = ("needs", "Today's things.")
        case .guide(let title, let body, let target):
            (type, alt) = ("guide", title)
            f["title"] = .string(title)
            f["body"] = .string(body)
            if let t = target.flatMap(self.target) { f["target"] = t }
        case .notice(let s):
            (type, alt) = ("notice", s)
            f["text"] = .string(s)
        case .consent:
            (type, alt) = ("consent", "Your coach asked to read your journal.")
        case .gate(let g):
            (type, alt) = ("notice", "Claude didn't answer this one.")
            f["gate"] = gate(g)
        case .clarify(let question, let options, let messageID):
            (type, alt) = ("clarify", question)
            f["question"] = .string(question)
            f["options"] = .array(options.map { .string($0.rawValue) })
            f["messageId"] = .string(messageID)
        case .chart(let spec):
            (type, alt) = ("chart", "A chart.")
            if let v = value(spec) { f["spec"] = v }
        case .table(let t):
            (type, alt) = ("table", "A table of \(t.rows.count) rows.")
            f["columns"] = .array(t.columns.map(JSONValue.string))
            f["rows"] = .array(t.rows.map { .array($0.map(JSONValue.string)) })
            if !t.opens.isEmpty { f["opens"] = .array(t.opens.map { $0.flatMap(self.target) ?? .null }) }
            if let chart = t.chart.flatMap(value) { f["chart"] = chart }
        case .note(let n):
            (type, alt) = ("note", n.quote)
            f["note"] = note(n)
        case .question(let q):
            (type, alt) = ("question", q.question)
            f["note"] = note(q.note)
            f["question"] = .string(q.question)
            if let a = q.answer { f["answer"] = .string(a) }
        case .meal(let id):
            (type, alt) = ("meal", "A meal.")
            f["mealId"] = .string(id)
        case .aim:
            (type, alt) = ("aim", "The protein aim.")
        case .planPreview(let week):
            (type, alt) = ("planPreview", "The week of \(week.text).")
            f["week"] = .string(week.text)
        case .sessionPreview(let ref):
            (type, alt) = ("sessionPreview", "A session.")
            f["sessionRef"] = .string(ref)
        case .progress:
            (type, alt) = ("progress", "Week streaks and medals.")
        case .medal(let id, let detail):
            (type, alt) = ("moment", "Medal: \(medalRule(id)?.title ?? id).")
            f["kind"] = .string("medal")
            f["medal"] = .string(id)
            if let detail { f["detail"] = .string(detail) }
        case .pattern(let kind):
            (type, alt) = (kind.stored.type, kind.alt)
            for (k, v) in kind.stored.fields { f[k] = v }
        }
        if let change = b.change.flatMap(target) { f["change"] = change }
        if let did = b.did, let input = value(did.input) { f["did"] = .object(JSONObject(["tool": .string(did.tool), "input": input])) }
        if let plan = b.plan.flatMap(value) { f["plan"] = plan }
        if let query = b.query { f["query"] = .string(query) }
        return ThreadMessage.Block(type: type, id: b.id, alt: alt, fields: f)
    }

    static func block(_ b: ThreadMessage.Block) -> CoachBlock? {
        let f = b.fields
        let change = f["change"].flatMap(target)
        let did = f["did"]?.object.flatMap { o in
            o["tool"]?.string.flatMap { tool in
                o["input"].flatMap { decode(WireValue.self, $0) }.map { ProposedAction(tool: tool, input: $0) }
            }
        }
        let plan = f["plan"].flatMap { decode(PlanChange.self, $0) }
        func made(_ kind: CoachBlock.Kind) -> CoachBlock { CoachBlock(kind, id: b.id, change: change, did: did, plan: plan, query: f["query"]?.string) }
        let kind: CoachBlock.Kind? =
            switch b.type {
            case "text": .text(f["text"]?.string ?? b.alt)
            case "receipt":
                f["words"]?.string.map { .receipt(words: $0, undo: f["undo"]?.string, refused: f["refused"]?.bool ?? false) }
            case "review":
                f["heard"]?.string.map { .review(heard: $0, items: (f["items"]?.array ?? []).compactMap(review)) }
            case "moodWheel":
                f["said"]?.int.flatMap { s in f["outOf"]?.int.map { .moodWheel(said: Int(s), outOf: Int($0)) } }
            case "confirm": confirm(f)
            case "link":
                f["label"]?.string.flatMap { l in
                    f["target"].flatMap(target).map { .link(label: l, target: $0, button: f["style"]?.string == "button") }
                }
            case "stat": f["text"]?.string.map { .stat($0) }
            case "replies": f["options"]?.array.map { .replies($0.compactMap(\.string)) }
            case "flow":
                f["label"]?.string.flatMap { l in f["target"].flatMap(flowRoute).map { .flow(label: l, route: $0) } }
            case "checkIn":
                f["promptId"]?.string.flatMap { p in f["closesAt"]?.int.map { .checkIn(promptID: p, closesAt: date($0)) } }
            case "day": f["day"]?.string.flatMap(DayKey.init(parsing:)).map { .day($0) }
            case "needs": .needs
            case "guide":
                f["title"]?.string.map { .guide(title: $0, body: f["body"]?.string ?? "", target: f["target"].flatMap(target)) }
            case "notice":
                if let g = f["gate"] { gate(g).map { .gate($0) } } else { f["text"]?.string.map { .notice($0) } }
            case "consent": .consent
            case "clarify":
                f["question"]?.string.flatMap { q in
                    f["messageId"]?.string.map {
                        .clarify(
                            question: q, options: (f["options"]?.array ?? []).compactMap { $0.string.flatMap(Ability.init) },
                            messageID: $0)
                    }
                }
            case "chart": f["spec"].flatMap { decode(ChartSpec.self, $0) }.map { .chart($0) }
            case "table":
                f["columns"]?.array.map { c in
                    .table(
                        AnswerTable(
                            columns: c.compactMap(\.string),
                            rows: (f["rows"]?.array ?? []).map { ($0.array ?? []).compactMap(\.string) },
                            opens: (f["opens"]?.array ?? []).map(target), chart: f["chart"].flatMap { decode(AnswerChart.self, $0) }))
                }
            case "note": f["note"].flatMap(note).map { .note($0) }
            case "question":
                f["note"].flatMap(note).flatMap { n in
                    f["question"]?.string.map { .question(FollowUp(note: n, question: $0, answer: f["answer"]?.string)) }
                }
            case "meal": f["mealId"]?.string.map { .meal(id: $0) }
            case "aim": .aim
            case "planPreview": f["week"]?.string.flatMap(DayKey.init(parsing:)).map { .planPreview(weekStart: $0) }
            case "sessionPreview": f["sessionRef"]?.string.map { .sessionPreview(ref: $0) }
            case "progress": .progress
            case "moment" where f["kind"]?.string == "medal":
                f["medal"]?.string.flatMap { Medals.known($0) ? .medal(id: $0, detail: f["detail"]?.string) : nil }
            case "moment", "finding", "description", "letter", "lookOffer": PatternBlock.stored(type: b.type, f, blockID: b.id).map { .pattern($0) }
            default: nil
            }
        if let kind { return made(kind) }
        return b.alt.isEmpty ? nil : made(.text(b.alt))
    }

    // MARK: Parts

    static func review(_ i: ReviewItem) -> JSONValue {
        var o = JSONObject(["id": .string(i.id), "ticked": .bool(i.ticked), "line": .string(i.line)])
        if let learn = i.learn { o["learn"] = .string(learn) }
        switch i.kind {
        case .entry(let x): o["kind"] = .string("entry"); o["input"] = value(x)
        case .mood(let x): o["kind"] = .string("mood"); o["input"] = value(x)
        case .urge(let x): o["kind"] = .string("urge"); o["input"] = value(x)
        case .weight(let x): o["kind"] = .string("weight"); o["input"] = value(x)
        case .note(let x): o["kind"] = .string("note"); o["input"] = value(x)
        case .meal(let x): o["kind"] = .string("meal"); o["input"] = value(x)
        case .unread(let words, let pick):
            o["kind"] = .string("unread")
            o["words"] = .string(words)
            if let pick { o["pick"] = .string(pick) }
        }
        return .object(o)
    }

    static func review(_ v: JSONValue) -> ReviewItem? {
        guard let o = v.object, let id = o["id"]?.string, let line = o["line"]?.string else { return nil }
        let input = o["input"] ?? .null
        let kind: ReviewItem.Kind? =
            switch o["kind"]?.string {
            case "entry": decode(EntryLog.Input.self, input).map { .entry($0) }
            case "mood": decode(MoodNew.Input.self, input).map { .mood($0) }
            case "urge": decode(UrgeLog.Input.self, input).map { .urge($0) }
            case "weight": decode(WeightLog.Input.self, input).map { .weight($0) }
            case "note": decode(DayNoteSet.Input.self, input).map { .note($0) }
            case "meal": decode(MealLog.Input.self, input).map { .meal($0) }
            case "unread": o["words"]?.string.map { .unread($0, pick: o["pick"]?.string) }
            default: nil
            }
        guard let kind else { return nil }
        return ReviewItem(id: id, kind: kind, ticked: o["ticked"]?.bool ?? false, line: line, learn: o["learn"]?.string)
    }

    /// A card stored before actions could wait has no `tool`: a settings change.
    static func confirm(_ f: JSONObject) -> CoachBlock.Kind? {
        guard let line = f["line"]?.string else { return nil }
        if let tool = f["tool"]?.string {
            guard let input = f["input"].flatMap({ decode(WireValue.self, $0) }), let button = f["button"]?.string else {
                return nil
            }
            return .confirm(.action(ActionProposal(action: ProposedAction(tool: tool, input: input), line: line, button: button)))
        }
        var changes: [SettingKey: SettingValue] = [:]
        for c in f["changes"]?.array ?? [] {
            guard let o = c.object, let key = o["key"]?.string.flatMap(SettingKey.init(rawValue:)),
                let v = o["value"].flatMap({ decode(SettingValue.self, $0) })
            else { continue }
            changes[key] = v
        }
        return SettingProposal(changes: changes, line: line).map { .confirm(.settings($0)) }
    }

    static func note(_ n: NoteRef) -> JSONValue {
        var o = JSONObject(["quote": .string(n.quote)])
        if let d = n.day { o["day"] = .string(d.text) }
        if let e = n.entryID { o["entryId"] = .string(e) }
        return .object(o)
    }

    static func note(_ v: JSONValue) -> NoteRef? {
        guard let o = v.object, let quote = o["quote"]?.string else { return nil }
        return NoteRef(day: o["day"]?.string.flatMap(DayKey.init(parsing:)), entryID: o["entryId"]?.string, quote: quote)
    }

    static func gate(_ g: GateNotice) -> JSONValue {
        let o: JSONObject =
            switch g {
            case .verify: JSONObject(["kind": .string("verify")])
            case .area(let areas, let m):
                JSONObject([
                    "kind": .string("area"),
                    "areas": .array(CoachArea.allCases.filter(areas.contains).map { .string($0.rawValue) }),
                    "messageId": .string(m),
                ])
            case .spent(let returns, let m):
                JSONObject(["kind": .string("spent"), "returns": returns.map { .int(ms($0)) } ?? .null, "messageId": .string(m)])
            case .failed(let reason, let m):
                JSONObject(["kind": .string("failed"), "code": .string(reason.rawValue), "messageId": .string(m)])
            }
        return .object(o)
    }

    static func gate(_ v: JSONValue) -> GateNotice? {
        guard let o = v.object else { return nil }
        let m = o["messageId"]?.string
        switch o["kind"]?.string {
        case "verify": return .verify
        case "area":
            guard let m else { return nil }
            return .area(Set((o["areas"]?.array ?? []).compactMap { $0.string.flatMap(CoachArea.init) }), messageID: m)
        case "spent":
            guard let m else { return nil }
            return .spent(returns: o["returns"]?.int.map(date), messageID: m)
        case "failed":
            guard let m, let r = o["code"]?.string.flatMap(Reason.init(rawValue:)) else { return nil }
            return .failed(r, messageID: m)
        default: return nil
        }
    }

    // MARK: Values

    static func ms(_ d: Date) -> Int64 { Int64((d.timeIntervalSince1970 * 1000).rounded(.down)) }
    static func date(_ ms: Int64) -> Date { Date(timeIntervalSince1970: TimeInterval(ms) / 1000) }

    static func value<T: Encodable>(_ x: T) -> JSONValue? {
        (try? encoder.encode(x)).flatMap { try? JSON.decode($0) }
    }

    static func decode<T: Decodable>(_ type: T.Type, _ v: JSONValue) -> T? {
        try? decoder.decode(type, from: JSON.encode(v))
    }
}
