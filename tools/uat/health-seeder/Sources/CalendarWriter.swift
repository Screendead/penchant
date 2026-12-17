import EventKit
import Foundation

final class CalendarWriter {
  let store = EKEventStore()
  var count = 0
  static let titles = ["Work", "Home"]

  func authorize() async throws {
    let status = EKEventStore.authorizationStatus(for: .event)
    print("calendar authorization: \(status.rawValue) (3 = fullAccess)")
    if status == .fullAccess { return }
    guard try await store.requestFullAccessToEvents() else { throw SeedError("calendar access denied") }
  }

  private func source() throws -> EKSource {
    if let local = store.sources.first(where: { $0.sourceType == .local }) { return local }
    if let s = store.defaultCalendarForNewEvents?.source { return s }
    throw SeedError("no calendar source")
  }

  private func calendar(_ title: String, _ color: CGColor) throws -> EKCalendar {
    let c = EKCalendar(for: .event, eventStore: store)
    c.title = title
    c.cgColor = color
    c.source = try source()
    try store.saveCalendar(c, commit: true)
    return c
  }

  // Removing a calendar removes its events, so a re-run starts clean.
  func wipe() throws {
    for c in store.calendars(for: .event) where Self.titles.contains(c.title) && c.allowsContentModifications {
      try store.removeCalendar(c, commit: true)
    }
  }

  func seed(_ p: Persona, now: Date) throws {
    guard p.calendar != .none else { return }
    let work = try calendar("Work", CGColor(red: 0.2, green: 0.45, blue: 0.9, alpha: 1))
    let home = try calendar("Home", CGColor(red: 0.3, green: 0.7, blue: 0.4, alpha: 1))
    for plan in dayPlans(p, from: p.days - 1, to: -14, now: now) {
      var r = Rng("\(p.id)/calendar/\(plan.daysAgo)")
      for e in events(p, plan, &r) {
        let ev = EKEvent(eventStore: store)
        ev.calendar = e.work ? work : home
        ev.title = e.title
        ev.startDate = plan.midnight.addingTimeInterval(e.start * 3600)
        ev.endDate = ev.startDate.addingTimeInterval(e.minutes * 60)
        ev.location = e.location
        ev.notes = e.notes
        try store.save(ev, span: .thisEvent, commit: false)
        count += 1
      }
      if count % 200 == 0 { try store.commit() }
    }
    try store.commit()
  }

  struct Ev {
    var title: String
    var start: Double  // hour of the day
    var minutes: Double
    var work = true
    var location: String? = nil
    var notes: String? = nil
  }

  private static let people = ["Aisha", "Ben", "Chloe", "Dev", "Fran", "Gus", "Hana", "Iain", "Jess", "Kofi", "Lou", "Mo", "Nina", "Ollie", "Rosa", "Theo"]
  private static let meetingTitles = [
    "Weekly planning", "Roadmap review", "Budget sync", "Hiring panel", "Vendor call", "Quarterly business review",
    "Incident retro", "Project kickoff", "Steering group", "Customer call", "Architecture review", "Ops review",
  ]

  // Weekday meetings: `count` slots between 09:00 and 17:30 on a half-hour
  // grid, some meeting back to back.
  private func meetings(_ r: inout Rng, _ count: Int, titles: [String] = meetingTitles) -> [Ev] {
    var taken = Set<Int>()
    var out: [Ev] = []
    var slot = r.int(18, 22)  // half-hours from midnight: 09:00-11:00
    for _ in 0..<count {
      let len = r.chance(0.6) ? 2 : (r.chance(0.5) ? 1 : 3)
      if (slot..<slot + len).contains(where: taken.contains) || slot + len > 35 || (24...26).contains(slot) {
        slot = r.int(18, 33)
        continue
      }
      for s in slot..<slot + len { taken.insert(s) }
      let attendees = r.chance(0.35) ? r.int(5, 12) : r.int(2, 4)
      out.append(Ev(title: r.pick(titles), start: Double(slot) / 2, minutes: Double(len) * 30,
                    location: r.chance(0.5) ? "Video call" : "Room \(r.pick(["Oak", "Birch", "Elm", "Cedar"]))",
                    notes: "Attendees: \(attendees)"))
      // Back to back about half the time, else a gap.
      slot += len + (r.chance(0.5) ? 0 : r.int(1, 4))
    }
    return out
  }

  private func social(_ r: inout Rng) -> Ev {
    let kind = r.pick(["Dinner with", "Drinks with", "Cinema with", "Birthday drinks:"])
    return Ev(title: "\(kind) \(r.pick(Self.people))", start: r.pick([19.0, 19.5, 20.0]), minutes: r.pick([120, 150, 180]), work: false,
              location: r.pick(["The Crown", "Dishoom", "Picturehouse", "Nando's", "Home"]))
  }

  private func events(_ p: Persona, _ plan: DayPlan, _ r: inout Rng) -> [Ev] {
    let weekday = !(plan.weekday == 1 || plan.weekday == 7)
    var out: [Ev] = []
    let fri = plan.weekday == 6
    switch p.calendar {
    case .none:
      return []
    case .sparse:
      if !weekday && r.chance(0.35) || r.chance(0.08) { out.append(social(&r)) }
    case .shift:
      // Retail shifts on a rota keyed to the day, two days off in seven.
      let rota = ((plan.daysAgo % 7) + 7) % 7
      if rota != 2 && rota != 5 {
        let early = (plan.daysAgo / 7) % 2 == 0
        out.append(Ev(title: early ? "Shift (early)" : "Shift (late)", start: early ? 7.5 : 13.5, minutes: 480, work: true, location: "Store"))
      } else if r.chance(0.4) { out.append(social(&r)) }
    case .gig:
      if r.chance(weekday ? 0.2 : 0.55) {
        out.append(Ev(title: "Gig: \(r.pick(["The Lexington", "Oslo", "Night & Day", "The Windmill"]))", start: 20.5, minutes: 210, work: false))
      }
      if weekday && r.chance(0.3) { out.append(Ev(title: "Rehearsal", start: 14, minutes: 180, work: false, location: "Studio 2")) }
    case .student:
      if weekday {
        let slots: [(String, Double, Double)] = [("Lecture: Statistics", 10, 60), ("Seminar: Research methods", 13, 90), ("Lab", 14, 120), ("Lecture: Cognitive psychology", 11, 60), ("Tutorial", 15, 60)]
        let today = slots.filter { _ in r.chance(0.45) }
        for s in today { out.append(Ev(title: s.0, start: s.1, minutes: s.2, work: true, location: "Campus")) }
        if r.chance(0.25) { out.append(Ev(title: "Society social", start: 19.5, minutes: 180, work: false)) }
      } else if r.chance(0.4) { out.append(social(&r)) }
    case .light:
      if weekday {
        out += meetings(&r, r.int(0, 2))
        if r.chance(0.15) { out.append(Ev(title: "Lunch with \(r.pick(Self.people))", start: 12.5, minutes: 60, work: false)) }
      } else if r.chance(0.25) { out.append(social(&r)) }
    case .moderate:
      if weekday {
        out.append(Ev(title: "Stand-up", start: 9.5, minutes: 15, notes: "Attendees: \(r.int(4, 8))"))
        out += meetings(&r, r.int(1, 4))
        if r.chance(0.25) { out.append(Ev(title: "Lunch with \(r.pick(Self.people))", start: 12.5, minutes: 60, work: false)) }
        if fri && r.chance(0.5) { out.append(social(&r)) }
      } else {
        if r.chance(0.4) { out.append(social(&r)) }
        if r.chance(0.2) { out.append(Ev(title: r.pick(["Food shop", "Haircut", "Car service"]), start: 10.5, minutes: 60, work: false)) }
      }
    case .meetingHeavy:
      if weekday {
        out.append(Ev(title: "Stand-up", start: 9.0, minutes: 15, notes: "Attendees: \(r.int(6, 10))"))
        out += meetings(&r, r.int(5, 8))
        if r.chance(0.2) { out.append(Ev(title: "Lunch with \(r.pick(Self.people))", start: 12.5, minutes: 60, work: false)) }
        // Sam's heavy evenings: late calls the evening before a broken night.
        if p.id == "sam" && plan.bad {
          out.append(Ev(title: r.pick(["US sync", "Escalation call", "West Coast review"]), start: r.pick([18.5, 19.0, 19.5]),
                        minutes: r.pick([60, 90, 120]), location: "Video call", notes: "Attendees: \(r.int(5, 9))"))
        }
        if fri && r.chance(0.4) { out.append(social(&r)) }
      } else if r.chance(0.35) { out.append(social(&r)) }
    case .designer:
      if weekday {
        out.append(Ev(title: "Stand-up", start: 9.75, minutes: 15, notes: "Attendees: \(r.int(5, 8))"))
        if plan.weekday == 3 || plan.weekday == 5 {
          out.append(Ev(title: "Design review", start: 14, minutes: 90, location: "Room Elm", notes: "Attendees: \(r.int(6, 10))"))
        }
        out += meetings(&r, r.int(1, 3), titles: ["Design critique", "1:1 with Lou", "User research readout", "Figma pairing", "Product sync"])
        if fri && r.chance(0.5) { out.append(social(&r)) }
      } else if r.chance(0.35) { out.append(social(&r)) }
    case .retiree:
      // Almost empty: a GP or pharmacy visit every few weeks, lunch now and then.
      if plan.daysAgo % 23 == 5 { out.append(Ev(title: "GP appointment", start: 10.17, minutes: 15, work: false, location: "Riverside Surgery")) }
      if plan.daysAgo % 23 == 7 { out.append(Ev(title: "Pick up prescription", start: 11, minutes: 15, work: false, location: "Boots")) }
      if plan.daysAgo % 31 == 12 { out.append(Ev(title: "Lunch with Sue", start: 12.5, minutes: 90, work: false)) }
    case .family:
      if weekday {
        out.append(Ev(title: "School run", start: 8.25, minutes: 30, work: false))
        out.append(Ev(title: "School pick-up", start: 15.25, minutes: 30, work: false))
        out += meetings(&r, r.int(1, 3))
        if r.chance(0.35) { out.append(Ev(title: "Family dinner", start: 18.5, minutes: 75, work: false)) }
        if p.id == "rosa" && [2, 4].contains(plan.weekday) {
          out.append(Ev(title: plan.weekday == 2 ? "Football practice (kids)" : "Piano lesson (kids)", start: 16.5, minutes: 60, work: false))
        }
      } else {
        if plan.weekday == 7 { out.append(Ev(title: "Swimming lessons", start: 9, minutes: 45, work: false, location: "Leisure centre")) }
        if r.chance(0.5) { out.append(Ev(title: "Family dinner", start: 17.5, minutes: 90, work: false, location: r.pick(["Grandma's", "Home"]))) }
      }
    case .gym:
      if weekday {
        out += meetings(&r, r.int(1, 3))
        if [2, 3, 5, 6].contains(plan.weekday) {
          out.append(Ev(title: r.pick(["Gym: push", "Gym: pull", "Gym: legs", "Body pump class"]), start: 18, minutes: 60, work: false, location: "PureGym"))
        }
        if fri && r.chance(0.4) { out.append(social(&r)) }
      } else if r.chance(0.3) { out.append(social(&r)) }
    case .travel:
      if plan.travel {
        out.append(Ev(title: r.pick(["Flight LHR → AMS", "Flight LHR → FRA", "Train to Manchester"]), start: 7.17, minutes: 140, location: "Terminal 5"))
        out.append(Ev(title: "Client workshop", start: 11, minutes: 300, location: "Client office", notes: "Attendees: \(r.int(6, 14))"))
        out.append(Ev(title: "Team dinner", start: 19.5, minutes: 150, location: "Hotel restaurant", notes: "Attendees: \(r.int(5, 8))"))
      } else if weekday {
        out.append(Ev(title: "Stand-up", start: 9.5, minutes: 15, notes: "Attendees: \(r.int(4, 8))"))
        out += meetings(&r, r.int(2, 5))
      } else if r.chance(0.3) { out.append(social(&r)) }
    case .therapy:
      if weekday {
        out += meetings(&r, r.int(1, 3))
        // Every other Wednesday.
        let weekNumber = Calendar.current.component(.weekOfYear, from: plan.midnight)
        if plan.weekday == 4 && weekNumber % 2 == 0 {
          out.append(Ev(title: "Therapy", start: 17.25, minutes: 50, work: false, location: "Video call"))
        }
      } else if r.chance(0.4) { out.append(social(&r)) }
    }
    return out
  }
}
