import Actions
import Engine
import Kit
import Store
import SwiftUI

/// Food › Shopping: a field that adds a line, what the week still needs with a tick each and a search of the chosen
/// supermarket, this week or next, then the week's shops.
struct ShoppingScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(ConversationModel.self) private var conversation
    @Environment(\.openURL) private var openURL
    @State private var newLine = ""
    /// The Monday picked; nil until one is.
    @State private var picked: DayKey?
    private let shopsOpen: Bool

    /// `shopsOpen` lists the week's shops from the start, for renders.
    init(shopsOpen: Bool = false) { self.shopsOpen = shopsOpen }

    var body: some View {
        let monday = journal.today.monday, next = monday.adding(days: 7)
        let hasNext = journal.mealPlan(weekOf: next) != nil
        let shown = picked.flatMap { $0 == next && !hasNext ? nil : $0 } ?? (hasNext && journal.mealPlan(weekOf: monday) == nil ? next : monday)
        let list = journal.shoppingList(weekOf: shown)
        let plan = journal.mealPlan(weekOf: shown)
        let shop = journal.trainingProfile?.supermarket
        Page("Food", back: { navigator.back() }, trailing: { share(list) }) {
            Text("Shopping").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if hasNext { WeekChoice(weeks: [monday, next], shown: shown) { picked = $0 }.padding(.top, Space.l) }
            HStack(spacing: Space.s) {
                KitField("Add an item", text: $newLine).keepsTyping(add)
                if !newLine.isEmpty { QuietButton("Add", ink: .text) { _ = add() } }
            }
            .padding(.top, Space.xl)
            if list.isEmpty {
                if plan == nil {
                    EmptyPlace("No meals planned", art: .basket, action: ("Ask your coach for a plan", askForPlan))
                } else if list.covered == 0 {
                    EmptyPlace("Nothing left to cook this week", art: .basket, action: ("Ask your coach for next week", askForPlan))
                } else {
                    EmptyPlace("Everything is in", art: .basket)
                }
            }
            if !list.buy.isEmpty {
                VStack(spacing: ChoiceRow.gap) {
                    // What was just typed sits under the field it was typed in, newest first.
                    ForEach(list.buy.filter(\.byHand).reversed() + list.buy.filter { !$0.byHand }) { line in
                        row(line, amount: line.buyWords(journal.locale), detail: Self.needs(line, journal.locale), planID: plan?.id, shop: shop)
                            .contextMenu {
                                if line.byHand { Button("Remove", role: .destructive) { Task { await remove(line) } } }
                            }
                    }
                }
                .padding(.top, Space.xl)
            }
            if !list.check.isEmpty {
                SectionHeading("Check there is enough").padding(.top, Space.xxl)
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(list.check) { line in
                        row(
                            line, amount: line.needWords(journal.locale), detail: line.held.map { "Your kitchen has \($0)" } ?? "Not in your kitchen",
                            planID: plan?.id, shop: shop)
                    }
                }
                .padding(.top, Space.s)
            }
            if !list.isEmpty, let from = list.from, let to = list.to {
                Text(covers(from, to, covered: list.covered)).type(TypeScale.bodyS, .muted).padding(.top, Space.m)
            }
            VStack(alignment: .leading, spacing: 0) {
                if journal.trainingProfile != nil {
                    RowCard { LinkRow("Your supermarket", value: shop?.label ?? "None") { navigator.start(.supermarket) } }.padding(.bottom, Space.l)
                }
                ShopsLine(open: shopsOpen)
                QuietButton("Log a shop", ink: .text) { navigator.start(.shop(id: nil)) }
            }
            .padding(.top, Space.xxl)
        }
    }

    private func row(_ line: ShoppingLine, amount: String?, detail: String?, planID: String?, shop: Supermarket?) -> some View {
        ShopLineRow(
            name: line.name, amount: amount, detail: detail, ticked: line.ticked,
            search: shop.map { shop in
                ("Search \(shop.label) for \(line.name)", { if let url = shop.search(line.name) { openURL(url) } })
            }
        ) {
            Task { await toggle(line, planID: planID) }
        }
    }

    /// "needs 500 g, you have 200 g".
    private static func needs(_ line: ShoppingLine, _ locale: Locale) -> String? {
        guard !line.byHand, line.have > 0, let need = line.needWords(locale), let have = line.haveWords(locale) else { return nil }
        return "needs \(need), you have \(have)"
    }

    /// "For the meals from Thursday to Sunday. 3 more things are in your kitchen already."
    private func covers(_ from: DayKey, _ to: DayKey, covered: Int) -> String {
        let days = from == to ? "For \(DinnerWords.weekday(from, journal))’s meals."
            : "For the meals from \(DinnerWords.weekday(from, journal)) to \(DinnerWords.weekday(to, journal))."
        guard covered > 0 else { return days }
        return "\(days) \(covered) more \(covered == 1 ? "thing is" : "things are") in your kitchen already."
    }

    private func askForPlan() {
        conversation.draft = "Make me a meal plan for next week."
        navigator.openCoach(.typing)
    }

    @ViewBuilder private func share(_ list: ShoppingList) -> some View {
        if let from = list.from, list.buy.contains(where: { !$0.ticked }) || list.check.contains(where: { !$0.ticked }) {
            ShareLink(item: list.shareText(from: from, locale: journal.locale)) { shareWords }
        } else if list.from == nil, list.buy.contains(where: { !$0.ticked }) {
            ShareLink(item: list.buy.filter { !$0.ticked }.map { $0.shareWords(journal.locale) }.joined(separator: "\n")) { shareWords }
        }
    }

    private var shareWords: some View {
        Text("Share").underline().type(TypeScale.body, .muted).frame(minWidth: Sizes.hitTarget, minHeight: Sizes.hitTarget)
    }

    private func input(_ line: ShoppingLine, planID: String?) -> ShoppingTickInput {
        if line.byHand { return ShoppingTickInput(line: line.id) }
        return ShoppingTickInput(
            line: line.id, planId: planID, name: line.name, amount: line.tickAmount,
            unit: line.tickAmount == nil ? nil : line.measure?.kitchen?.rawValue)
    }

    private func toggle(_ line: ShoppingLine, planID: String?) async {
        let i = input(line, planID: planID)
        if line.ticked {
            if await applied(ShoppingUntick.self, i) { offerUndo("Unticked \(line.name).") { await applied(ShoppingTick.self, i) } }
        } else {
            if await applied(ShoppingTick.self, i) { offerUndo("Ticked \(line.name).") { await applied(ShoppingUntick.self, i) } }
        }
    }

    private func add() -> Bool {
        let name = newLine.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !name.isEmpty else { return false }
        newLine = ""
        let id = ActionContext.firestoreID()
        Task {
            if await applied(ShoppingAdd.self, .init(name: name, id: id)) {
                offerUndo("Added \(name).") { await applied(ShoppingRemove.self, .init(id: id)) }
            }
        }
        return true
    }

    private func remove(_ line: ShoppingLine) async {
        let back = ShoppingAdd.Input(name: line.name, amount: line.need, unit: line.measure?.kitchen?.rawValue, id: line.id)
        if await applied(ShoppingRemove.self, .init(id: line.id)) {
            offerUndo("Removed \(line.name).") { await applied(ShoppingAdd.self, back) }
        }
    }

    @discardableResult private func applied<A: Action>(_ a: A.Type, _ i: A.Input) async -> Bool {
        await journal.run(a, i)?.outcome == .applied
    }

    /// The Undo bar for a shelf change: an undo step cannot name a shelf yet, so Undo runs the inverse action.
    private func offerUndo(_ words: String, _ inverse: @escaping @MainActor () async -> Void) {
        journal.offer(SettingChange(changes: [:], previous: [:]), words: words) { Task { await inverse() } }
    }
}

/// One line of the list: its name, what to buy, a tick, and beside it a search of the chosen supermarket.
private struct ShopLineRow: View {
    let name: String
    let amount: String?
    let detail: String?
    let ticked: Bool
    let search: (says: String, run: () -> Void)?
    let action: () -> Void
    @Environment(\.look) private var look

    var body: some View {
        HStack(spacing: 0) {
            Button(action: action) {
                HStack(spacing: Space.s) {
                    look.dot
                        .fill(ticked ? look.palette.accent.color : .clear)
                        .overlay(look.dot.strokeBorder(ticked ? look.palette.accent.color : look.palette.line.color, lineWidth: 1.5))
                        .overlay {
                            if ticked {
                                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(look.palette.onAccent.color)
                            }
                        }
                        .frame(width: 22, height: 22)
                        .accessibilityHidden(true)
                    AdaptiveRow(spacing: Space.xs) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(name.capitalizedFirst).type(TypeScale.rowTitle, ticked ? .muted : .text).strikethrough(ticked)
                            if let detail { Text(detail).type(TypeScale.bodyS, .muted) }
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: Space.xs)
                        if let amount { Text(amount).type(TypeScale.body, .muted).multilineTextAlignment(.leading) }
                    }
                }
                .padding(.leading, Space.l)
                .padding(.trailing, search == nil ? Space.l : Space.xs)
                .padding(.vertical, Space.xs)
                .frame(maxWidth: .infinity, minHeight: ChoiceRow.height)
                .contentShape(Rectangle())
            }
            .buttonStyle(SkinPress(.linkRow))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(ticked ? .isSelected : [])
            if let search {
                Button(action: search.run) {
                    Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).foregroundStyle(look.palette.text.color)
                        .frame(width: Sizes.hitTarget).frame(maxHeight: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(SkinPress(.glyph))
                .padding(.trailing, Space.xxs)
                .accessibilityLabel(search.says)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .card(.tile)
        .changes(on: ticked)
    }
}

/// "Your supermarket": where each shopping line's search opens, in its app if it is on the phone.
struct SupermarketFlow: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var saving = false

    var body: some View {
        let now = journal.trainingProfile?.supermarket
        FlowPage("Your supermarket", leave: FlowAction("Close") { navigator.endFlow() }) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(Supermarket.allCases, id: \.self) { shop in ChoiceRow(shop.label, selected: now == shop) { pick(shop) } }
                ChoiceRow("None", selected: now == nil) { pick(nil) }
            }
            .disabled(saving)
        }
    }

    private func pick(_ shop: Supermarket?) {
        saving = true
        Task {
            defer { saving = false }
            if await journal.run(ShoppingSetShop.self, .init(shop: shop))?.outcome == .applied { navigator.endFlow() }
        }
    }
}

/// The week's shops as one line: how many, and their total so far. Drawn on Shopping; a tap lists them, each one
/// opening to change or delete it.
struct ShopsLine: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var open: Bool

    init(open: Bool = false) { _open = State(initialValue: open) }

    var body: some View {
        let shops = journal.shops
        let currency = SpendFigures.currency(shops, fallback: journal.locale.currency?.identifier ?? "GBP")
        let monday = journal.today.adding(days: -journal.today.weekdayIndex)
        let thisWeek = shops.filter { journal.days.day(containing: date($0.entry.atMs)) >= monday && $0.entry.currency == currency }
        if let week = SpendFigures(zone: journal.timeZone).weeks(shops, today: journal.today, currency: currency, weeks: 1).last, week.shops > 0 {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    open.toggle()
                } label: {
                    Text("This week: \(week.shops) \(week.shops == 1 ? "shop" : "shops"), \(money(week.total, currency))")
                        .type(TypeScale.body, .muted)
                        .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SkinPress(.glyph))
                .accessibilityHint(open ? "" : "Lists them")
                if open {
                    ForEach(thisWeek, id: \.id) { shop in
                        LinkRow(
                            money(shop.entry.total, shop.entry.currency), lead: weekday(shop.entry.atMs),
                            value: shop.entry.via == .receipt ? "Receipt" : nil
                        ) { navigator.start(.shop(id: shop.id)) }
                    }
                }
            }
        }
    }

    private func date(_ ms: Int64) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }

    private func money(_ v: Double, _ code: String) -> String { v.formatted(.currency(code: code).locale(journal.locale)) }

    private func weekday(_ ms: Int64) -> String {
        date(ms).formatted(Date.FormatStyle(locale: journal.locale, timeZone: journal.timeZone).weekday(.abbreviated))
    }
}

/// "Log a shop": one page for a total, typed or read from a receipt on the phone. `shopID` changes one, with Delete.
struct ShopFlow: View {
    enum Step: Hashable { case total, receipt, pick }

    let shopID: String?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look
    @State private var step: Step
    @State private var total: String
    @State private var fromReceipt: Bool
    @State private var reading: ReceiptReading?
    @State private var loaded = false
    @State private var saving = false

    /// `start`, `total` and `reading` open on a later page, for renders.
    init(shopID: String?, start: Step = .total, total: String = "", reading: ReceiptReading? = nil) {
        self.shopID = shopID
        _step = State(initialValue: start)
        _total = State(initialValue: total)
        _fromReceipt = State(initialValue: reading != nil)
        _reading = State(initialValue: reading)
    }

    private var shop: LoggedFoodSpend? { shopID.flatMap { id in journal.shops.first { $0.id == id } } }

    /// "12.34", "12,34" and "£12.34" all read as 12.34.
    private var amount: Double? {
        let kept = total.filter { $0.isNumber || $0 == "." || $0 == "," }
        let text = kept.contains(".") ? kept.replacingOccurrences(of: ",", with: "") : kept.replacingOccurrences(of: ",", with: ".")
        return Double(text).flatMap { FoodSpend.boundedTotal(.double($0)) }
    }

    private var currency: String { shop?.entry.currency ?? journal.locale.currency?.identifier ?? "GBP" }

    var body: some View {
        FlowSteps(step) { shown in
            switch shown {
            case .total: totalPage
            case .receipt:
                ReceiptPage(back: { step = .total }, leave: { navigator.endFlow() }) { got in
                    reading = got
                    if let proposed = got.proposed {
                        use(proposed)
                    } else {
                        step = .pick
                    }
                }
            case .pick: pickPage
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let shop, total.isEmpty { total = plain(shop.entry.total) }
        }
    }

    private var totalPage: some View {
        FlowPage(
            shop == nil ? "How much was the shop?" : "Change this shop",
            eyebrow: fromReceipt ? "From the receipt" : nil,
            leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Save", enabled: amount != nil && !saving) { Task { await save() } },
            secondary: shop == nil
                ? FlowAction("Read a receipt") { step = .receipt }
                : FlowAction("Delete", ink: .danger) { Task { await delete() } }
        ) {
            HStack(spacing: Space.s) {
                Text(currencySymbol).type(TypeScale.displayXL, .muted)
                KitField("0.00", text: $total).startsTyping().keyboardType(.decimalPad)
                    .onChange(of: total) { _, _ in if reading?.choices.contains(amount ?? -1) != true { fromReceipt = false } }
            }
        }
    }

    private var pickPage: some View {
        let choices = reading?.choices ?? []
        return FlowPage(
            choices.isEmpty ? "No total on that receipt" : "Which is the total?",
            back: { step = .total }, leave: FlowAction("Close") { navigator.endFlow() },
            primary: choices.isEmpty ? FlowAction("Read it again") { step = .receipt } : nil,
            secondary: FlowAction("Type it") { step = .total }
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(choices, id: \.self) { v in ChoiceRow(money(v)) { use(v) } }
            }
        }
    }

    private var currencySymbol: String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = journal.locale
        f.currencyCode = currency
        return f.currencySymbol ?? currency
    }

    private func money(_ v: Double) -> String { v.formatted(.currency(code: currency).locale(journal.locale)) }

    private func plain(_ v: Double) -> String { String(format: "%.2f", v) }

    private func use(_ v: Double) {
        total = plain(v)
        fromReceipt = true
        step = .total
    }

    private func save() async {
        guard let amount else { return }
        saving = true
        defer { saving = false }
        let from = fromReceipt ? "receipt" : nil
        guard await journal.run(SpendLog.self, .init(id: shop?.id, total: amount, from: from))?.outcome == .applied else { return }
        navigator.endFlow()
    }

    private func delete() async {
        guard let shop else { return }
        guard await journal.run(SpendDelete.self, .init(id: shop.id), confirmed: true)?.outcome == .applied else { return }
        navigator.endFlow()
    }
}
