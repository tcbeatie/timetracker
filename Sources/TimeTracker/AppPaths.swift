import Foundation

enum AppPaths {
    /// Spec: data lives in the FareAudit project folder, next to the engagement
    /// docs. The project sits at different paths on Ted's two Macs, so use the
    /// first candidate that exists (falling back to the first for a fresh setup).
    static let dataDirectory: URL = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let candidates = [
            home.appendingPathComponent("Projects/LaunchBridge/FareAudit"),
            home.appendingPathComponent("Projects/FareAudit"),
        ]
        let project = candidates.first {
            FileManager.default.fileExists(atPath: $0.path)
        } ?? candidates[0]
        return project.appendingPathComponent("timetracking")
    }()
}
