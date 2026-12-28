import Engine
import Kit
import Store
import SwiftUI

/// The record: every medal, earned and still to earn, with its rule and how close the next ones are; the re-tests; and each
/// week's grade with the coach's words behind it.
struct RecordScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(ConversationModel.self) private var conversation
    @Environment(Navigator.self) private var navigator
    @State private var all: [SessionLog]?
    @State private var km: Double?
    @State private var opened: String?

    private struct Tile: Identifiable {
        let id: String
        let title: String
        let rule: String
        let award: CoachState.MedalAward?
        let near: MedalProgress?
    }

    private func tiles(_ report: RecordReport) -> [Tile] {
        let held = journal.coachState.medals
        return medalRules.flatMap { rule -> [Tile] in
            if rule.id.hasSuffix("-") {
                let mine = held.filter { $0.id.hasPrefix(rule.id) }
                if mine.isEmpty { return [Tile(id: rule.id + "0", title: rule.title, rule: rule.rule, award: nil, near: nil)] }
                return mine.map { Tile(id: $0.id, title: $0.detail ?? rule.title, rule: rule.rule, award: $0, near: nil) }
            }
            return [
                Tile(
                    id: rule.id, title: rule.title, rule: rule.rule, award: held.first { $0.id == rule.id },
                    near: report.nextMedals.first { $0.id == rule.id })
            ]
        }
    }

    var body: some View {
        let report = journal.record(all ?? journal.sessionLogs, km: km), tiles = tiles(report)
        Page("Your record", back: { navigator.back() }) {
            VStack(alignment: .leading, spacing: Space.xl) {
                retests
                VStack(alignment: .leading, spacing: Space.m) {
                    Text("\(tiles.count { $0.award != nil }) of \(tiles.count) medals").type(TypeScale.displayL).accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: Space.s, alignment: .top)], spacing: Space.l) {
                        ForEach(tiles) { tile in medal(tile) }
                    }
                }
                commendations
                grades
            }
            .padding(.top, Space.l)
        }
        .task {
            all = await journal.everySessionLog()
            km = await journal.workoutKm()
        }
    }

    private func medal(_ tile: Tile) -> some View {
        let open = opened == tile.id
        return Button { opened = open ? nil : tile.id } label: {
            VStack(spacing: Space.xxs) {
                MedalGlyph(face: MedalFace(id: tile.id), earned: tile.award != nil, size: 72)
                Text(tile.title).type(TypeScale.label, tile.award == nil ? .muted : .text)
                if let near = tile.near {
                    ShareBar(share: near.share).frame(width: 64)
                    Text("\(journal.number((near.have * 10).rounded() / 10)) of \(journal.number(near.need)) \(near.unit)").type(TypeScale.bodyS, .muted)
                }
                if open {
                    Text(tile.rule).type(TypeScale.bodyS)
                    if let at = tile.award?.atMs {
                        Text(journal.dayWords(journal.days.day(containing: Date(timeIntervalSince1970: Double(at) / 1000)))).type(TypeScale.bodyS, .muted)
                    }
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 132, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(SkinPress(.linkRow))
        .changes(on: open)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(tile.title), \(tile.award == nil ? "to earn" : "earned"). \(tile.rule)")
    }

    @ViewBuilder private var retests: some View {
        let results = journal.coachState.retestResults.reversed()
        if !results.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                GroupLabel("Re-tests")
                ForEach(Array(results.enumerated()), id: \.offset) { _, r in
                    ValueRow(r.title, value: "\(words(r)) \u{00B7} \(DayKey(parsing: r.day).map { journal.dayWords($0) } ?? r.day)")
                }
            }
        }
    }

    private func words(_ r: CoachState.RetestResult) -> String {
        switch r.measure {
        case .minutes: "\(journal.number(r.value)) min"
        case .reps: "\(journal.number(r.value)) reps"
        case .kg: journal.loadWords(r.value)
        case .km: "\(journal.number(r.value)) km"
        }
    }

    @ViewBuilder private var commendations: some View {
        let praised = journal.coachState.commendations.sorted { $0.atMs > $1.atMs }
        if !praised.isEmpty {
            VStack(alignment: .leading, spacing: Space.s) {
                GroupLabel("From your coach")
                ForEach(praised, id: \.week) { c in
                    HStack(spacing: Space.m) {
                        MedalGlyph(face: MedalFace(.commendation, 3), size: 48)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(c.title).type(TypeScale.rowTitle)
                            Text(journal.dayWords(journal.days.day(containing: Date(timeIntervalSince1970: Double(c.atMs) / 1000)))).type(TypeScale.bodyS, .muted)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    @ViewBuilder private var grades: some View {
        let verdicts = journal.coachState.verdicts.sorted { $0.week > $1.week }
        if !verdicts.isEmpty {
            VStack(alignment: .leading, spacing: Space.s) {
                GroupLabel("Weekly grades")
                ForEach(verdicts, id: \.week) { v in
                    HStack(alignment: .top, spacing: Space.m) {
                        Text(v.grade.rawValue).type(TrainType.numeralL).frame(width: 52)
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text("Week of \(DayKey(parsing: v.week).map { journal.dayWords($0) } ?? v.week)").type(TypeScale.label, .muted)
                            if let why = why(v) { Text(why).type(TypeScale.bodyL).fixedSize(horizontal: false, vertical: true) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(Space.m).card(.tile)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    /// The words the grade came with, while the conversation still holds them.
    private func why(_ v: CoachState.VerdictRecord) -> String? {
        let said = conversation.messages.first { $0.id == v.messageId || $0.id == "week-\(v.week)" }?.blocks.compactMap { block -> String? in
            if case .text(let words) = block.kind { return words }
            return block.did?.input["text"]?.string
        }
        return said?.first
    }
}
