import Actions
import Engine
import Kit
import Store
import SwiftUI

/// Food › Kitchen: what to use first when no plan carries it, then each place's items with what is opened and when to use
/// it by; each opens its page. Photos of the shelves go to the coach, who keeps the list from them.
struct KitchenScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let kitchen = journal.kitchen
        Page(
            "Food", back: { navigator.back() },
            trailing: { if !kitchen.isEmpty { FoodAddButton("Add an item") { navigator.start(.kitchenItem(id: nil)) } } }
        ) {
            Text("Kitchen").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if kitchen.isEmpty {
                EmptyPlace("Nothing in the kitchen yet", art: .shelf, action: ("Send photos to your coach", { navigator.openCoach(.photo) }))
                SecondButton("Add an item") { navigator.start(.kitchenItem(id: nil)) }
            }
            // With a dinner planned tonight, use-first rides in it instead (food-and-household.md section 12).
            let soon = journal.tonight == nil ? KitchenTake.useFirst(kitchen, today: journal.today) : []
            if !soon.isEmpty { section("Use first", soon) }
            ForEach([KitchenPlace.fridge, .freezer, .cupboard], id: \.self) { place in
                let items = kitchen.filter { $0.item.place == place }
                if !items.isEmpty { section(KitchenWords.places(place), items, count: true) }
            }
            if !kitchen.isEmpty { SecondButton("Send photos to your coach") { navigator.openCoach(.photo) }.padding(.top, Space.xl) }
        }
    }

    private func section(_ title: String, _ items: [KitchenEntry], count: Bool = false) -> some View {
        RowGroup(title, value: count ? "\(items.count)" : nil) {
            ForEach(items) { entry in KitchenRow(item: entry.item) { navigator.start(.kitchenItem(id: entry.id)) } }
        }
    }
}

/// An item: its name, "opened · use by 11 Dec" under it, and how much there is.
private struct KitchenRow: View {
    let item: KitchenItem
    let action: () -> Void
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let passed = item.useBy.map { $0 < journal.today.text } ?? false
        Button(action: action) {
            HStack(spacing: Space.s) {
                AdaptiveRow(spacing: Space.s) {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(item.name.capitalizedFirst).type(TypeScale.cardRow)
                        if let detail = KitchenWords.detail(item, journal) { Text(detail).type(TypeScale.bodyS, passed ? .danger : .muted) }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Text(KitchenWords.amount(item, journal) ?? "some").type(TypeScale.body, .muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Chevron()
            }
            .padding(.vertical, Space.m)
            .frame(maxWidth: .infinity, minHeight: Sizes.cardRow, alignment: .leading)
        }
        .rowPress()
        .rowRule()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

enum KitchenWords {
    static func place(_ place: KitchenPlace) -> String {
        switch place {
        case .fridge: "Fridge"
        case .freezer: "Freezer"
        case .cupboard: "Cupboard"
        }
    }

    /// Over a place's items.
    static func places(_ place: KitchenPlace) -> String { place == .cupboard ? "Cupboards" : Self.place(place) }

    /// "opened · use by 11 Dec", and that the day has passed.
    @MainActor static func detail(_ item: KitchenItem, _ journal: JournalModel) -> String? {
        let by = item.useBy.flatMap(DayKey.init(parsing:)).map { day in
            "use by \(day == journal.today ? "today" : day == journal.today.adding(days: 1) ? "tomorrow" : journal.dayWords(day))\(day < journal.today ? ", passed" : "")"
        }
        let parts = [item.opened ? "opened" : nil, by].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    static func unit(_ unit: KitchenUnit) -> String {
        switch unit {
        case .g: "Grams"
        case .ml: "Millilitres"
        case .item: "Items"
        }
    }

    /// One thing typed for the kitchen, with the amount it starts with.
    struct Typed: Equatable {
        var name: String
        var amount: Double?
        var unit: KitchenUnit?
        /// As typed.
        var words: String
    }

    /// "2 onions, 500 g rice, milk": one thing to a comma or a line.
    static func read(_ text: String) -> [Typed] {
        text.split(whereSeparator: { ",;\n".contains($0) }).compactMap { part in
            let words = part.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard !words.isEmpty else { return nil }
            guard let m = words.wholeMatch(of: /(\d+(?:\.\d+)?) ?(kg|g|ml|litres?|liters?|l|x)? (.+)/.ignoresCase()), let n = Double(m.1), n > 0
            else { return Typed(name: words, words: words) }
            return switch m.2?.lowercased() {
            case "kg": Typed(name: String(m.3), amount: n * 1000, unit: .g, words: words)
            case "g": Typed(name: String(m.3), amount: n, unit: .g, words: words)
            case "ml": Typed(name: String(m.3), amount: n, unit: .ml, words: words)
            case nil, "x": Typed(name: String(m.3), amount: n, unit: .item, words: words)
            default: Typed(name: String(m.3), amount: n * 1000, unit: .ml, words: words)
            }
        }
    }

    /// "200 g", "2", or nothing for an item with no amount.
    @MainActor static func amount(_ item: KitchenItem, _ journal: JournalModel) -> String? {
        guard let amount = item.amount, let unit = item.unit else { return nil }
        return unit == .item ? journal.number(amount) : "\(journal.number(amount)) \(unit.rawValue)"
    }

    /// "Today", "Tomorrow", "Thu 10 Dec".
    @MainActor static func useBy(_ item: KitchenItem, _ journal: JournalModel) -> String? {
        guard let day = item.useBy.flatMap(DayKey.init(parsing:)) else { return nil }
        if day == journal.today { return "Today" }
        if day == journal.today.adding(days: 1) { return "Tomorrow" }
        return journal.dayWords(day)
    }
}

/// A kitchen item: with `itemID` nil, a new one by hand over three pages (what, where, how much); else the item's
/// own page, from which each of those pages corrects it, and where it is used or removed.
struct KitchenItemFlow: View {
    enum Step: Hashable { case item, name, place, amount, use }

    let itemID: String?
    @State private var step: Step
    @State private var name = ""
    @State private var place: KitchenPlace?
    @State private var unit: KitchenUnit?
    @State private var amountText = ""
    @State private var useBy: Date?
    @State private var used: Double = 1
    @State private var seeded = false
    @State private var saving = false
    @FocusState private var focused: Bool
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    /// `start` opens on another page and `draft` fills it, for renders.
    init(itemID: String?, start: Step? = nil, draft: (name: String, place: KitchenPlace?, unit: KitchenUnit?, amount: String)? = nil) {
        self.itemID = itemID
        _step = State(initialValue: start ?? (itemID == nil ? .name : .item))
        if let draft {
            _name = State(initialValue: draft.name)
            _place = State(initialValue: draft.place)
            _unit = State(initialValue: draft.unit)
            _amountText = State(initialValue: draft.amount)
        }
    }

    private var entry: KitchenEntry? { itemID.flatMap { id in journal.kitchen.first { $0.id == id } } }
    private var adding: Bool { itemID == nil }
    private var trimmed: String { name.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
    private var amount: Double? {
        let f = NumberFormatter()
        f.locale = journal.locale
        f.numberStyle = .decimal
        let text = amountText.trimmingCharacters(in: .whitespaces)
        let n = f.number(from: text)?.doubleValue ?? Double(text.replacingOccurrences(of: ",", with: "."))
        return n.flatMap { $0 > 0 && $0 <= 100_000 ? $0 : nil }
    }

    /// An amount as the field holds it: the person's decimal mark, no grouping, so it reads back as written.
    private func fieldText(_ v: Double) -> String {
        v.formatted(.number.grouping(.never).precision(.fractionLength(0...3)).locale(journal.locale))
    }
    private var leave: FlowAction { FlowAction("Close") { navigator.endFlow() } }
    private var nameValid: Bool { !trimmed.isEmpty && trimmed.utf16.count <= 60 }
    /// What is being added: several at once go in with the amounts they were typed with, one asks for its own.
    private var typed: [KitchenWords.Typed] { KitchenWords.read(name) }
    private var several: Bool { adding && typed.count > 1 }
    private var typedValid: Bool { !typed.isEmpty && typed.allSatisfy { $0.name.utf16.count <= 60 } }
    private var amountValid: Bool { unit == nil || amount != nil }
    private var useByText: String? { useBy.map { journal.days.day(containing: $0).text } }

    var body: some View {
        FlowSteps(step) { shown in
            switch shown {
            case .item: itemPage
            case .name: namePage
            case .place: placePage
            case .amount: amountPage
            case .use: usePage
            }
        }
        .onChange(of: entry, initial: true) { _, entry in
            var quiet = Transaction()
            quiet.disablesAnimations = true
            withTransaction(quiet) { seed(entry) }
        }
    }

    // MARK: Pages

    private var itemPage: some View {
        FlowPage(
            entry?.item.name.capitalizedFirst ?? "No longer in the kitchen", eyebrow: entry.map { KitchenWords.place($0.item.place) },
            leave: leave,
            primary: entry.map { _ in FlowAction("Used it up", enabled: !saving) { Task { await useAll() } } },
            secondary: entry.map { _ in FlowAction("Remove", enabled: !saving, ink: .danger) { Task { await remove() } } }
        ) {
            if let item = entry?.item {
                VStack(alignment: .leading, spacing: Space.xl) {
                    RowCard {
                        LinkRow("Name", value: item.name) { step = .name }
                        LinkRow("Where", value: KitchenWords.place(item.place)) { step = .place }
                        LinkRow("How much", value: KitchenWords.amount(item, journal) ?? "Some") { step = .amount }
                        LinkRow("Use by", value: KitchenWords.useBy(item, journal) ?? "None") { step = .amount }
                    }
                    if let held = item.amount {
                        RowCard {
                            LinkRow("Use some") {
                                used = min(held, item.unit == .item ? 1 : 100)
                                step = .use
                            }
                        }
                    }
                }
            }
        }
    }

    private var namePage: some View {
        FlowPage(
            adding ? "What have you got?" : "What is it?", page: 0, of: pages, back: adding ? nil : { step = .item }, leave: leave,
            primary: adding
                ? FlowAction("Next", enabled: typedValid, action: named)
                : FlowAction("Save", enabled: nameValid && !saving && trimmed != entry?.item.name) {
                    Task { await edit { $0.name = trimmed } }
                }
        ) {
            KitField(adding ? "Oat milk, 6 eggs, 500 g rice" : "Oat milk", text: $name)
                .startsTyping()
                .submitLabel(adding ? .next : .done)
                .onSubmit { if adding, typedValid { named() } }
        }
    }

    private var pages: Int { !adding ? 1 : several ? 2 : 3 }

    private func named() {
        if let one = typed.first, typed.count == 1, one.amount != nil {
            name = one.name
            unit = one.unit
            amountText = one.amount.map(fieldText) ?? ""
        }
        step = .place
    }

    private var placePage: some View {
        FlowPage(
            several ? "Where are they?" : "Where is it?", lead: several ? typed.map(\.words).formatted(.list(type: .and).locale(journal.locale)) : nil,
            page: adding ? 1 : 0, of: pages, back: { step = adding ? .name : .item }, leave: leave
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach([KitchenPlace.fridge, .freezer, .cupboard], id: \.self) { p in
                    ChoiceRow(KitchenWords.place(p), selected: place == p) {
                        place = p
                        if several {
                            Task { await add() }
                        } else if adding {
                            step = .amount
                        } else if p != entry?.item.place {
                            Task { await edit { $0.place = p.rawValue } }
                        } else {
                            step = .item
                        }
                    }
                }
            }
        }
    }

    private var amountPage: some View {
        FlowPage(
            "How much?", page: adding ? 2 : 0, of: pages, back: { step = adding ? .place : .item }, leave: leave,
            primary: adding
                ? FlowAction("Add \(trimmed)", enabled: amountValid && !saving) { Task { await add() } }
                : FlowAction("Save", enabled: amountValid && !saving) { Task { await saveAmount() } }
        ) {
            VStack(alignment: .leading, spacing: Space.l) {
                WordFlow(spacing: Space.xs) {
                    WordChip("Some", selected: unit == nil) { unit = nil }
                    ForEach([KitchenUnit.g, .ml, .item], id: \.self) { u in
                        WordChip(KitchenWords.unit(u), selected: unit == u) {
                            unit = u
                            focused = true
                        }
                    }
                }
                if let unit {
                    KitField(unit == .item ? "2" : unit == .g ? "500" : "1000", text: $amountText)
                        .keyboardType(.decimalPad)
                        .focused($focused)
                        .accessibilityLabel(KitchenWords.unit(unit))
                }
                useByRow.padding(.top, Space.s)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var useByRow: some View {
        RowCard {
            if let date = useBy {
                HStack {
                    Text("Use by").type(TypeScale.cardRow)
                    Spacer(minLength: Space.s)
                    DayPill(label: "Use by", day: journal.day(of: Binding(get: { date }, set: { useBy = $0 })))
                }
                .frame(minHeight: Sizes.cardRow)
                LinkRow("No use-by", ink: .muted, chevron: false) { useBy = nil }
            } else {
                LinkRow("Add a use-by", chevron: false) { useBy = journal.days.start(of: journal.today.adding(days: 3)) }
            }
        }
    }

    private var usePage: some View {
        let item = entry?.item
        let most = max(item?.amount ?? 1, 1)
        let whole = item?.unit == .item
        let words = item?.unit.map { KitchenRules.amountWords(used, $0, locale: journal.locale) } ?? journal.number(used)
        return FlowPage(
            "How much did you use?", back: { step = .item }, leave: leave,
            primary: FlowAction("Use \(words)", enabled: !saving && used > 0) { Task { await use(used) } }
        ) {
            AmountStepper(
                value: $used, unit: item?.unit.map { $0 == .item ? "items" : $0.rawValue } ?? "",
                in: (whole ? 1 : min(10, most))...most, step: whole ? 1 : 50, whole: whole, text: journal.number)
        }
    }

    // MARK: Saving

    private func seed(_ entry: KitchenEntry?) {
        guard !seeded, let item = entry?.item else { return }
        seeded = true
        name = item.name
        place = item.place
        unit = item.unit
        amountText = item.amount.map(fieldText) ?? ""
        useBy = item.useBy.flatMap(DayKey.init(parsing:)).map(journal.days.start(of:))
        if let held = item.amount { used = min(held, item.unit == .item ? 1 : 100) }
    }

    private func add() async {
        guard let place else { return }
        saving = true
        defer { saving = false }
        let items =
            several
            ? typed.map { KitchenRules.ItemInput(name: $0.name, place: place, amount: $0.amount, unit: $0.unit) }
            : [KitchenRules.ItemInput(name: trimmed, place: place, amount: unit == nil ? nil : amount, unit: unit, useBy: useByText)]
        if await journal.run(KitchenAdd.self, .init(items: items))?.outcome == .applied { navigator.endFlow() }
    }

    /// Sends only what changed, so a use-by alone never rewrites the amount.
    private func saveAmount() async {
        guard let item = entry?.item else { return }
        let newAmount = unit == nil ? nil : amount
        await edit { e in
            if newAmount != item.amount || unit != item.unit {
                e.amount = newAmount.map(Patch.set) ?? .clear
                e.unit = unit.map { .set($0.rawValue) } ?? .clear
            }
            if useByText != item.useBy { e.useBy = useByText.map(Patch.set) ?? .clear }
        }
    }

    private func edit(_ change: (inout KitchenEdit.Input) -> Void) async {
        guard let itemID else { return }
        saving = true
        defer { saving = false }
        var input = KitchenEdit.Input(itemId: itemID)
        change(&input)
        if await journal.run(KitchenEdit.self, input)?.outcome == .applied { step = .item }
    }

    private func useAll() async {
        guard let itemID else { return }
        saving = true
        defer { saving = false }
        if await journal.run(KitchenUse.self, .init(items: [.init(itemId: itemID)]))?.outcome == .applied { navigator.endFlow() }
    }

    private func use(_ amount: Double) async {
        guard let itemID else { return }
        saving = true
        defer { saving = false }
        let all = amount >= (entry?.item.amount ?? 0) - 1e-9
        if await journal.run(KitchenUse.self, .init(items: [.init(itemId: itemID, amount: amount)]))?.outcome == .applied {
            if all { navigator.endFlow() } else { step = .item }
        }
    }

    private func remove() async {
        guard let itemID else { return }
        saving = true
        defer { saving = false }
        if await journal.run(KitchenRemove.self, .init(itemIds: [itemID]))?.outcome == .applied { navigator.endFlow() }
    }
}
