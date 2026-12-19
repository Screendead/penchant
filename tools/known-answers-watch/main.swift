import Foundation
import Wire

// Frozen types are this module's own (WatchContext, WatchMessage, WatchLog); the rebuild's are Wire.*.

func plist(_ d: [String: Any]) -> String {
    try! PropertyListSerialization.data(fromPropertyList: d, format: .binary, options: 0).base64EncodedString()
}

func trip(_ d: [String: Any]) -> [String: Any] {
    let data = try! PropertyListSerialization.data(fromPropertyList: d, format: .binary, options: 0)
    return try! PropertyListSerialization.propertyList(from: data, format: nil) as! [String: Any]
}

func frozenRead(_ c: WatchContext?) -> Any {
    guard let c else { return NSNull() }
    return [
        "uid": c.uid as Any? ?? NSNull(), "day": c.day, "received": c.received,
        "habits": c.habits.map {
            ["id": $0.id, "name": $0.name, "unitOne": $0.unitOne, "unitOther": $0.unitOther, "slot": $0.slot,
             "style": $0.style, "today": $0.today] as [String: Any]
        },
    ] as [String: Any]
}

func frozenRead(_ m: WatchMessage?) -> Any {
    guard let m else { return NSNull() }
    return ["op": m.op.rawValue, "id": m.id, "uid": m.uid, "viceID": m.viceID, "atMs": m.at] as [String: Any]
}

let habits = [
    Wire.WatchContext.Habit(id: "wine", name: "Wine", unitOne: "glass", unitOther: "glasses", slot: 1, style: "ring", today: 2),
    Wire.WatchContext.Habit(id: "coffee", name: "Coffee", unitOne: "cup", unitOther: "cups", slot: 0, style: "filled", today: 0.5),
]
let phoneContext = Wire.WatchContext(uid: "owner-uid", day: "2026-01-20", habits: habits, received: ["AbCdEfGhIjKlMnOpQrSt"])
let extras = WatchExtras(
    caps: [WatchExtras.checkInCap], checkIn: DueCheckIn(id: "checkin-1", promptedAt: 1_768_904_100, closesAt: 1_768_911_300),
    theme: "terminal")
let phoneSends = trip(phoneContext.dictionary.merging(extras.dictionary) { kept, _ in kept })
let phoneOld = trip(phoneContext.dictionary)

let frozenContext = WatchContext(
    uid: "owner-uid", day: "2026-01-20",
    habits: [WatchContext.Habit(id: "wine", name: "Wine", unitOne: "glass", unitOther: "glasses", slot: 1, style: "ring", today: 2)],
    received: [])
let frozenContextData = frozenContext.dictionary["context"] as! Data

let log = try! JSONDecoder().decode(
    WatchLog.self,
    from: Data(#"{"id":"AbCdEfGhIjKlMnOpQrSt","uid":"owner-uid","viceID":"wine","at":1768904100250,"undone":false,"handed":true,"undoHanded":false}"#.utf8))
let frozenLog = trip(WatchMessage(op: .log, log: log).dictionary)
let frozenUndo = trip(WatchMessage(op: .undo, log: log).dictionary)

let newLog = trip(Wire.WatchMessage(op: .log, id: "AbCdEfGhIjKlMnOpQrSt", uid: "owner-uid", viceID: "wine", at: 1_768_904_100.25).dictionary)
let answer = trip(WatchCheckInAnswer(id: "checkin-1", uid: "owner-uid", answer: 3, at: 1_768_904_200).dictionary)

let out: [String: Any] = [
    "generator": "tools/known-answers-watch/generate.sh",
    "frozen": "origin/master:ios/PenchantWatch/WatchModel.swift, compiled as is",
    "pins": "The iPhone-Watch contract across the frozen app and the rebuild: what the frozen Watch reads from the context the rebuild's phone sends (new keys beside context v1), what the frozen Watch sends (at in milliseconds), and what the frozen phone makes of the rebuild Watch's messages. Plists are binary, base64.",
    "cases": [
        ["name": "phone context with the new keys", "kind": "context", "plistB64": plist(phoneSends),
         "keys": phoneSends.keys.sorted(), "frozenWatchReads": frozenRead(WatchContext(dictionary: phoneSends))],
        ["name": "phone context with no new keys", "kind": "context", "plistB64": plist(phoneOld),
         "keys": phoneOld.keys.sorted(), "frozenWatchReads": frozenRead(WatchContext(dictionary: phoneOld))],
        ["name": "frozen phone's context", "kind": "frozenContext", "contextB64": frozenContextData.base64EncodedString(),
         "frozenWatchReads": frozenRead(frozenContext)],
        ["name": "frozen watch's log", "kind": "frozenMessage", "plistB64": plist(frozenLog), "frozenPhoneReads": frozenRead(WatchMessage(dictionary: frozenLog))],
        ["name": "frozen watch's undo", "kind": "frozenMessage", "plistB64": plist(frozenUndo), "frozenPhoneReads": frozenRead(WatchMessage(dictionary: frozenUndo))],
        ["name": "rebuild watch's log", "kind": "message", "plistB64": plist(newLog), "frozenPhoneReads": frozenRead(WatchMessage(dictionary: newLog))],
        ["name": "rebuild watch's check-in answer", "kind": "message", "plistB64": plist(answer), "frozenPhoneReads": frozenRead(WatchMessage(dictionary: answer))],
    ] as [[String: Any]],
]
let json = try! JSONSerialization.data(withJSONObject: out, options: [.prettyPrinted, .sortedKeys])
FileHandle.standardOutput.write(json)
FileHandle.standardOutput.write(Data("\n".utf8))
