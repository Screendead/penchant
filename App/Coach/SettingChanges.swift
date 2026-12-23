import CoachPhone

/// Settings changed by talk: made at once, a receipt each with its Undo. One that sends more off the phone asks first.
@MainActor enum SettingChanges {
    static let tool = "setting.set"

    static func make(_ changes: [SettingKey: SettingValue], _ settings: SettingsModel, confirmed: Bool = false) -> [CoachBlock] {
        var out: [CoachBlock] = []
        for key in SettingKey.allCases {
            guard let to = changes[key] else { continue }
            let was = settings[key]
            if !confirmed, key == .crashReports, to == .on(true) {
                out.append(CoachBlock(.confirm(.settings(SettingProposal(key: key, value: to, line: SettingWords.line(key, from: was, to: to))))))
                continue
            }
            settings.set(key, to)
            let did = ProposedAction(tool: tool, input: .object(["key": .string(key.rawValue), "value": wire(to), "was": wire(was)]))
            out.append(CoachBlock(.receipt(words: SettingWords.now(key, to), undo: nil, refused: false), change: .route(key.route), did: did))
        }
        return out
    }

    /// What Undo sets back; nil once the setting has changed again.
    static func undo(_ block: CoachBlock, _ settings: SettingsModel) -> (key: SettingKey, was: SettingValue)? {
        guard let did = block.did, did.tool == tool, let key = did.input["key"]?.string.flatMap(SettingKey.init(rawValue:)),
            let was = value(did.input["was"]), settings[key] == value(did.input["value"])
        else { return nil }
        return (key, was)
    }

    private static func wire(_ value: SettingValue) -> WireValue {
        switch value {
        case .on(let on): .bool(on)
        case .number(let n): .number(Double(n))
        case .name(let name): .string(name)
        }
    }

    private static func value(_ wire: WireValue?) -> SettingValue? {
        switch wire {
        case .bool(let on)?: .on(on)
        case .number(let n)?: .number(Int(n))
        case .string(let name)?: .name(name)
        default: nil
        }
    }
}
