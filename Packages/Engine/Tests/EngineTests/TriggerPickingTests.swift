import Testing

@testable import Engine

@Suite struct TriggerPickingTests {
    @Test func usualGoesByUseThenByWhatWasUsedLast() {
        let recent = [["work/break"], ["social/friends", "Sunday roast"], ["social/friends"], ["work/break"], ["body/tired"]]
        #expect(TriggerTree.usual(recent) == ["work/break", "social/friends", "Sunday roast", "body/tired"])
        #expect(TriggerTree.usual(recent, most: 1) == ["work/break"])
    }

    @Test func ownWordsAreOfferedFromTheThirdUse() {
        #expect(TriggerTree.own([["Sunday roast", "work/break"], ["Sunday roast"], ["Sunday roast"], ["Pub quiz"]]) == ["Sunday roast"])
    }

    @Test func searchPutsATagsOwnLabelFirst() {
        #expect(TriggerTree.search("fri").first == "social/friends")
        #expect(TriggerTree.search("work").first == "work")
        #expect(TriggerTree.search("work brea") == ["work/break"])
        #expect(TriggerTree.search("  ").isEmpty)
        #expect(TriggerTree.names("With friends", "with  FRIENDS"))
    }

    @Test func aTagInsideAnAreaReplacesTheBareArea() {
        #expect(TriggerTree.toggled("social/friends", in: ["social", "body/tired"], most: 10) == ["body/tired", "social/friends"])
        #expect(TriggerTree.toggled("social/friends", in: ["social/friends"], most: 10).isEmpty)
        #expect(TriggerTree.toggled("work/break", in: ["social/friends"], most: 1) == ["social/friends"])
        #expect(TriggerTree.toggled("social/friends", in: ["social"], most: 1) == ["social/friends"])
    }

    @Test func aStoredPathReadsAsItsLabel() {
        #expect(TriggerTree.short("social/friends") == "With friends")
        #expect(TriggerTree.short("Pub quiz") == "Pub quiz")
        #expect(TriggerTree.area("social/friends") == "social")
        #expect(TriggerTree.area("Pub quiz") == nil)
    }
}
