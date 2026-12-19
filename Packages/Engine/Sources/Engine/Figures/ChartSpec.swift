import Foundation

/// What a `chart` block or Trends draws (`coach-kit-and-actions.md` 5.2). A reply names a spec; the phone fills it
/// from the figure functions, so the model never writes a number.
public struct ChartSpec: Codable, Hashable, Sendable {
    public struct Series: Codable, Hashable, Sendable {
        public enum Kind: String, Codable, Sendable { case habit, category, mood, weight }
        public enum Measure: String, Codable, Sendable { case count, units, spend }

        public var kind: Kind
        /// The habit's id or the category's name; nil for mood and weight.
        public var id: String?
        public var measure: Measure

        public init(_ kind: Kind, id: String? = nil, measure: Measure = .count) {
            self.kind = kind
            self.id = id
            self.measure = measure
        }
    }

    public enum View: String, Codable, Sendable { case line, hours, weekdays }

    public var series: [Series]
    /// Days back from today; nil is the whole journal.
    public var rangeDays: Int?
    public var view: View
    public var compare: Series?
    /// Draws the habit's own line where it has one.
    public var line: Bool

    public init(series: [Series], rangeDays: Int? = 30, view: View = .line, compare: Series? = nil, line: Bool = false) {
        self.series = series
        self.rangeDays = rangeDays
        self.view = view
        self.compare = compare
        self.line = line
    }
}

/// The figure functions a `stat` or `chart` block may name (`insights-and-models.md` 2a). Each is a pure function
/// of the day model and a range, proven against Dart-made goldens.
public enum FigureID: String, Codable, CaseIterable, Sendable {
    case rangeTotal, dailyAverage, peakDay, unitsTotal, spend, groupTotals, hourProfile, weekdayGrid, triggerShares
    case comparison, usualByNow
}
