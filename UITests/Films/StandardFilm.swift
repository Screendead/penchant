import XCTest

/// What he uses every day, each main button pressed once: the +1 and its Undo, a meal from Log, every place in the bar,
/// the coach opened and closed, Settings. Filmed for a merge that brings no film of its own.
final class StandardFilm: FilmCase {
    func testFilm() {
        film {
            let coffee = app.buttons["today.row.Coffee"]
            tap("Log one Coffee")
            see(app.buttons["Undo"])
            XCTAssertTrue(coffee.label.hasPrefix("Coffee, 1"), "the +1 counted: \(coffee.label)")
            leaveFeelings()
            tap("Undo")
            pause()
            XCTAssertTrue(coffee.label.hasPrefix("Coffee, 0"), "Undo took it back: \(coffee.label)")

            tap("Log")
            see("What are you logging?")
            tap("A meal")
            see("What did you eat?")
            let meal = app.textFields.firstMatch
            tap(meal)
            meal.typeText("two eggs and toast")
            tap("Next")
            see("Save this meal?")
            tap("Save")
            gone(app.staticTexts["Save this meal?"])

            tap("bar.history")
            pause(2)
            tap("bar.training")
            pause(2)
            tap("bar.food")
            see(app.buttons["Log a meal"])
            pause(2)

            tap("bar.today")
            tap("coach.open")
            see(app.textFields["coach.input"])
            tap("coach.close")
            tap("place.settings")
            see("Settings")
            pause()
        }
    }
}
