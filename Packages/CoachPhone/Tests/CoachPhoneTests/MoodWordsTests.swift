import Testing

@testable import CoachPhone

// Feeling words from a full vocabulary collide with words people log with; a number needs "mood" beside it.

private let parser = WordsParser(
    habits: Bar.habits, model: Vectors.london,
    moodWords: [
        "down": MoodWord(family: "sadness", word: "down"), "ok": MoodWord(family: "flat", word: "ok"),
        "good": MoodWord(family: "joy", word: "good"), "low": MoodWord(family: "sadness", word: "low"),
        "coffee": MoodWord(family: "joy", word: "coffee"), "anxious": MoodWord(family: "fear", word: "anxious"),
    ])

private func read(_ text: String) -> WordsResult { parser.read(text, now: Words.now) }

@Test func everydayFeelingWordsNeedACue() {
    #expect(read("put me down for 2 coffees").moods.isEmpty)
    #expect(read("ok 2 coffees").moods.isEmpty)
    #expect(read("good, 2 coffees").moods.isEmpty)
    #expect(read("feeling down").moods == [MoodWord(family: "sadness", word: "down")])
    #expect(read("mood good").moods == [MoodWord(family: "joy", word: "good")])
    #expect(read("felt a bit low").moods == [MoodWord(family: "sadness", word: "low")])
    #expect(read("anxious, 2 coffees").moods == [MoodWord(family: "fear", word: "anxious")])
}

@Test func aHabitNameBeatsAFeelingWord() {
    let r = read("2 coffee")
    #expect(r.moods.isEmpty)
    guard case .handled(let lines, _) = r.outcome else { Issue.record("not whole"); return }
    #expect(lines.map(\.input.habitId) == ["coffee"])
}

@Test func aNumberForMoodIsReadOnlyBesideMood() {
    for text in ["two coffees and a 7 for mood", "2 coffees, mood 7", "2 coffees, mood is a 7", "2 coffees and 7/10 for my mood",
        "2 coffees and mood 7 out of 10"]
    {
        let r = read(text)
        #expect(r.ratings.map(\.said) == [7], "\(text)")
        guard case .handled(let lines, _) = r.outcome else { Issue.record("not whole: \(text)"); continue }
        #expect(lines.map(\.input.habitId) == ["coffee"])
        #expect(lines.map(\.input.quantity) == [2])
    }
    #expect(read("a 7").ratings.isEmpty)
    #expect(read("mood 12").ratings.isEmpty)
    #expect(read("mood 3 out of 7").ratings.isEmpty)
    #expect(read("mood 2 coffees").ratings.isEmpty)
}

@Test func unreadWordsComeBackAsSaid() {
    let text = "had 2 coffees this morning and like 3 cigs, plus maybe an hour on tiktok"
    let r = read(text)
    guard case .notRoutine(let hint?) = r.outcome else { Issue.record("read whole"); return }
    #expect(hint.heard == ["tiktok"])
    // With no habit counted in minutes, "hour tiktok" was once offered as a habit to add.
    let noMinutes = WordsParser(habits: Bar.habits.filter { $0.id != "social" }, model: Vectors.london)
    guard case .notRoutine(let other?) = noMinutes.read(text, now: Words.now).outcome else {
        Issue.record("read whole")
        return
    }
    #expect(other.heard == ["an hour on tiktok"], "\(other)")
}
