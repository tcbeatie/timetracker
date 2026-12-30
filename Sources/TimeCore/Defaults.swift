import Foundation

/// App-wide settings fixed in code, gathered in one place. Settings that differ
/// per client (hourly rate, current phase, report names) are not here: they
/// live in each client's `config.json` (see `Config`).
public enum Defaults {
    /// The shared workstream list a new `registry.json` starts with.
    public static let workstreams = ["Design", "Build", "Meetings", "Admin"]

    /// The phases an entry can belong to: offered when editing an entry, and
    /// named in the report's hourly row.
    public static let phases = 0...3

    /// The phase billed as a fixed fee. Every later phase is billed by the hour.
    /// Must stay the lowest phase (`phases.lowerBound`): the rollup and the
    /// report wording both assume nothing comes before it.
    public static let fixedFeePhase = 0

    /// A timer running longer than this is flagged, and its suggested end time
    /// is trimmed to this many hours after the start.
    public static let timerGuardHours: Double = 6

    /// The most hours a single manual entry may hold.
    public static let maxEntryHours: Double = 24

    /// Locale used to format money in reports (US dollars).
    public static let currencyLocale = "en_US"
}
