import Testing

@testable import Kit

/// What a drag writes: whole steps with no binary dust, and both ends of a range that is not on the step.
@Test func draggedAmountsAreWholeSteps() {
    let kilos = AmountScale(range: 20...400, step: 0.1)
    #expect(kilos.value(at: kilos.stop(near: 823.7)) == 82.4)
    #expect(kilos.value(at: kilos.next(from: kilos.position(82.4), up: true)) == 82.5)
    let grams = AmountScale(range: 10...430, step: 50)
    #expect(grams.value(at: grams.stop(near: 0)) == 10)
    #expect(grams.value(at: grams.stop(near: 1.1)) == 50)
    #expect(grams.value(at: grams.stop(near: 9)) == 430)
}

@MainActor @Test func typedFiguresAndTimes() {
    #expect(AmountStepper.number("82,4") == 82.4)
    #expect(TimeDial.minute("912") == 552)
    #expect(TimeDial.minute("0912") == 552)
    #expect(TimeDial.minute("9") == 540)
    #expect(TimeDial.minute("2575") == nil)
}
