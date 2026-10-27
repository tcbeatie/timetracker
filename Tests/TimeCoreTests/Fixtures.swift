import Foundation

/// Sample on-disk JSON used across tests.
enum Fixtures {
    /// FareAudit's real config.json (no projectName).
    static let fareAuditConfig = """
    {
      "currentPhase" : 0,
      "hourlyRate" : 275,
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

    /// One entry in the shape of FareAudit's real entries.json.
    static let fareAuditEntries = """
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

    /// AMI's initial config: no rate, no workstreams.
    static let amiConfig = """
    {
      "projectName": "AMI",
      "currency": "EUR",
      "currentPhase": 0,
      "phases": [
        { "number": 0, "name": "Pre-engagement", "basis": "hourly", "discountPercent": 100 }
      ]
    }
    """
}
