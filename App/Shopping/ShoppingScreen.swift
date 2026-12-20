import Actions
import Engine
import Kit
import Store
import SwiftUI

/// Food › Shopping: what the week still needs, lines added by hand, a tick each.
struct ShoppingScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var adding = false
    @State private var newLine = ""
    @FocusState private var typing: Bool

    var body: some View {
        let list = journal.shoppingList
        let plan = journal.mealPlan(weekOf: journal.today)
        let toCheck = list.check
        Page("Week", back: { navigator.back() }, trailing: { share(list) }) {
            Text("Shopping").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader).padding(.top, Space.l)
            if list.isEmpty {
                Text(plan == nil ? "Nothing to buy." : "Everything's in.").type(TypeScale.bodyL, .muted).padding(.top, Space.l)
            }
            if !list.buy.isEmpty {
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(list.buy) { line in
                        ShopLineRow(name: line.name, amount: line.buyWords(journal.locale), ticked: line.ticked) {
                            Task { await toggle(line, planID: plan?.id) }
                        }
                        .contextMenu {
                            if line.byHand { Button("Remove", role: .destructive) { Task { await remove(line) } } }
                        }
                    }
                }
                .padding(.top, Space.xl)
            }
            if !toCheck.isEmpty {
                Text("Check there's enough").type(TypeScale.label, .muted).padding(.top, Space.xxl)
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(toCheck) { line in
                        ShopLineRow(name: line.name, amount: line.held.map { "have \($0)" }, ticked: line.ticked) {
                            Task { await toggle(line, planID: plan?.id) }
                        }
                    }
                }
                .padding(.top, Space.s)
            }
            if adding {
                HStack(spacing: Space.s) {
                    KitField("Bin bags", text: $newLine)
                        .focused($typing)
                        .submitLabel(.done)
                        .onSubmit { Task { await add() } }
                    QuietButton("Add", ink: .text) { Task { await add() } }
                }
                .padding(.top, Space.xxl)
                .onAppear { typing = true }
            } else {
                LinkRow("Add a line") { adding = true }.padding(.top, Space.xxl)
            }
        }
    }

    @ViewBuilder private func share(_ list: ShoppingList) -> some View {
        if let from = list.from, list.buy.contains(where: { !$0.ticked }) || list.check.contains(where: { !$0.ticked }) {
            ShareLink(item: list.shareText(from: from, locale: journal.locale)) {
                Image(systemName: "square.and.arrow.up").frame(width: Sizes.hitTarget, height: Sizes.hitTarget)
            }
            .accessibilityLabel("Share the list")
        } else if list.from == nil, list.buy.contains(where: { !$0.ticked }) {
            ShareLink(item: list.buy.filter { !$0.ticked }.map { $0.shareWords(journal.locale) }.joined(separator: "\n")) {
                Image(systemName: "square.and.arrow.up").frame(width: Sizes.hitTarget, height: Sizes.hitTarget)
            }
            .accessibilityLabel("Share the list")
        }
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

    private func add() async {
        let name = newLine.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !name.isEmpty else {
            adding = false
            return
        }
        newLine = ""
        let id = ActionContext.firestoreID()
        if await applied(ShoppingAdd.self, .init(name: name, id: id)) {
            offerUndo("Added \(name).") { await applied(ShoppingRemove.self, .init(id: id)) }
        }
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

/// One line of the list: its name, what to buy, and a tick.
private struct ShopLineRow: View {
    let name: String
    let amount: String?
    let ticked: Bool
    let action: () -> Void
    @Environment(\.look) private var look

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s) {
                AdaptiveRow(spacing: Space.xs) {
                    Text(name).type(TypeScale.rowTitle, ticked ? .muted : .text).strikethrough(ticked)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: Space.xs)
                    if let amount { Text(amount).type(TypeScale.body, .muted).multilineTextAlignment(.leading) }
                }
                Circle()
                    .fill(ticked ? look.palette.accent.color : .clear)
                    .overlay(Circle().strokeBorder(ticked ? look.palette.accent.color : look.palette.line.color, lineWidth: 1.5))
                    .overlay {
                        if ticked {
                            Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(look.palette.onAccent.color)
                        }
                    }
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.xs)
            .frame(maxWidth: .infinity, minHeight: ChoiceRow.height)
            .background(look.palette.surface.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
            .overlay(RoundedRectangle(cornerRadius: look.corner(Radius.tile)).strokeBorder(look.palette.line.color, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
        }
        .buttonStyle(SkinPress(.choiceRow))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(ticked ? .isSelected : [])
        .changes(on: ticked)
    }
}

/// The week's shops as one line: how many, and their total so far. Drawn on the Week; a tap lists them, each one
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
                    Text("Shops this week: \(week.shops), \(money(week.total, currency)) so far")
                        .type(TypeScale.body, .muted)
                        .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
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
        if journal.shelfHome.shared {
            // A household's shelves keep no shops until the spine routes them to the person's own collection.
            FlowPage("Shops can't be saved while you share a kitchen yet", leave: FlowAction("Close") { navigator.endFlow() })
        } else {
            flow
        }
    }

    private var flow: some View {
        ZStack {
            switch step {
            case .total: totalPage.transition(look.transition(.move(edge: .leading)))
            case .receipt:
                ReceiptPage(back: { step = .total }, leave: { navigator.endFlow() }) { got in
                    reading = got
                    if let proposed = got.proposed {
                        use(proposed)
                    } else {
                        step = .pick
                    }
                }
                .transition(look.transition(.move(edge: .trailing)))
            case .pick: pickPage.transition(look.transition(.move(edge: .trailing)))
            }
        }
        .animation(look.change(), value: step)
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
                KitField("0.00", text: $total).keyboardType(.decimalPad)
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
        let at = shop?.entry.atMs ?? Int64(journal.clock().timeIntervalSince1970 * 1000)
        let from = fromReceipt ? "receipt" : (shop?.entry.via.rawValue ?? "typed")
        if let shop {
            let was = SpendLog.Input(id: shop.id, total: shop.entry.total, at: shop.entry.atMs, from: shop.entry.via.rawValue)
            guard await journal.run(SpendLog.self, .init(id: shop.id, total: amount, at: at, from: from))?.outcome == .applied else { return }
            navigator.endFlow()
            offerUndo("Shop changed: \(money(amount)).") { await journal.run(SpendLog.self, was) }
        } else {
            let id = ActionContext.firestoreID()
            guard await journal.run(SpendLog.self, .init(total: amount, at: at, from: from), id: id)?.outcome == .applied else { return }
            navigator.endFlow()
            offerUndo("Shop logged: \(money(amount)).") { await journal.run(SpendDelete.self, .init(id: id)) }
        }
    }

    private func delete() async {
        guard let shop else { return }
        let was = SpendLog.Input(id: nil, total: shop.entry.total, at: shop.entry.atMs, from: shop.entry.via.rawValue)
        guard await journal.run(SpendDelete.self, .init(id: shop.id))?.outcome == .applied else { return }
        navigator.endFlow()
        let id = shop.id
        offerUndo("Shop deleted.") { await journal.run(SpendLog.self, was, id: id) }
    }

    private func offerUndo(_ words: String, _ inverse: @escaping @MainActor () async -> Void) {
        journal.offer(SettingChange(changes: [:], previous: [:]), words: words) { Task { await inverse() } }
    }
}
