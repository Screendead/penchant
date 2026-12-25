import Actions
import Store

/// "Does my wine go into Health?" and "stop writing coffee to Health": says whether it does and opens that habit's
/// page. It never turns the switch: Health asks the person itself.
extension PhoneTier {
    static func health(_ said: String, _ journal: JournalModel) -> [CoachBlock]? {
        var words = said
        for lead in AppGuide.leads where words.hasPrefix(lead) { words.removeFirst(lead.count) }
        guard
            let match = words.wholeMatch(
                of: /(?:(?:does|do|is|are|has) (?:my )?(.+?) (?:go|going|get written|written|sent|saved) (?:in|into|to)|(?:stop |start )?(?:write|writing|send|sending|save|saving|put|putting) (?:my )?(.+?) (?:in|into|to)) (?:apple )?health/
            ),
            let name = (match.1 ?? match.2).map(String.init),
            let habit = journal.activeHabits.first(where: { h in
                ([h.name] + (h.aliases ?? [])).contains { $0.lowercased() == name }
            })
        else { return nil }
        let body =
            if HealthWriteKind(habit.strength) == nil {
                "Only a habit with a strength can be written. \(habit.name) has none."
            } else if journal.habitHealth?.isOn(habit) == true {
                "Written. The switch is on \(habit.name)'s page, under Edit."
            } else {
                "Not written. The switch is on \(habit.name)'s page, under Edit."
            }
        return [CoachBlock(.guide(title: "\(habit.name) and Apple Health", body: body, target: .route(.habit(id: habit.id))))]
    }
}
