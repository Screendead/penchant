import SwiftUI

enum LogRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("log") { journal in FlowRoute.log(day: journal.day).page },
            RenderCase("log-habit") { journal in
                FlowRoute.logHabit(id: journal.habits.first { $0.name == "Wine" }?.id ?? "", day: journal.day).page
            },
            RenderCase("log-what-was-going-on") { journal in
                WhatWasGoingOn(entryID: journal.entries.last?.id ?? "", done: {})
            },
            RenderCase("entry-edit") { journal in FlowRoute.entryEdit(id: journal.entries.last?.id ?? "").page },
        ]
    }
}
