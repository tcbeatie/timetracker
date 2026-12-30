import Foundation
@testable import TimeCore

/// Sample on-disk JSON used across tests.
enum Fixtures {
    /// A config.json in the original single-client shape: its own workstream
    /// list and a rate, no projectName. Files like this must keep decoding.
    static let legacyConfig = """
    {
      "currentPhase" : 0,
      "hourlyRate" : 150,
      "workstreams" : [
        "Architecture & design",
        "Build (hands-on)",
        "Data & schema",
        "Partner\\/client calls",
        "Team direction",
        "Legal & consent",
        "Admin"
      ]
    }
    """

    /// One timer entry as the app writes it to entries.json.
    static let sampleEntries = """
    [
      {
        "date" : "2026-07-26",
        "end" : "2026-07-26T12:56:22Z",
        "hours" : 0.08,
        "id" : "B692E76C-1E24-41AC-A7F0-DF1E8D291CD0",
        "note" : "fixture",
        "phase" : 0,
        "start" : "2026-07-26T12:51:40Z",
        "workstream" : "Architecture & design"
      }
    ]
    """

    /// A minimal config: no rate, no workstreams. `currency` and `phases` are
    /// keys the app does not read yet and must ignore.
    static let minimalConfig = """
    {
      "projectName": "Globex",
      "currency": "EUR",
      "currentPhase": 0,
      "phases": [
        { "number": 0, "name": "Discovery", "basis": "hourly", "discountPercent": 50 }
      ]
    }
    """
}

extension Config {
    /// A config with a rate and nothing else optional, for tests to start from.
    static let sample = Config(currentPhase: 0, hourlyRate: 150)
}
