import Foundation

/// The mood vocabulary the wheel draws and `mood.log` checks ids against: `mood-vocabulary.json` in the app
/// bundle. Ids are permanent once sealed.
struct MoodVocabulary: Sendable {
    /// Every family and word id.
    let ids: Set<String>
    /// The resource as shipped, for the wheel to read its own shape from.
    let json: Data

    static let shared: MoodVocabulary = {
        let data = Bundle.main.url(forResource: "mood-vocabulary", withExtension: "json").flatMap { try? Data(contentsOf: $0) } ?? Data()
        return MoodVocabulary(ids: [], json: data)
    }()
}
