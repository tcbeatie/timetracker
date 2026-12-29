import Foundation

/// App-level state that spans engagements: the registry and the single running timer.
public final class ControlStore {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    var registryURL: URL { directory.appendingPathComponent("registry.json") }
    var runningURL: URL { directory.appendingPathComponent("running.json") }

    /// Nil when absent; throws `StoreError.corruptFile` when present but invalid.
    public func loadRegistry() throws -> Registry? {
        try loadJSON(Registry.self, from: registryURL)
    }

    /// Slashes left unescaped so the folder paths stay readable and hand-editable.
    public func saveRegistry(_ registry: Registry) throws {
        let encoder = JSONCoding.encoder()
        encoder.outputFormatting.insert(.withoutEscapingSlashes)
        try atomicWriteJSON(registry, to: registryURL, encoder: encoder)
    }

    /// Nil when absent; throws `StoreError.corruptFile` when present but invalid,
    /// so a corrupt timer is never silently replaced by the next start.
    public func loadRunningTimer() throws -> RunningTimer? {
        try loadJSON(RunningTimer.self, from: runningURL)
    }

    public var runningTimerPath: String { runningURL.path }

    public func saveRunningTimer(_ timer: RunningTimer) throws {
        try atomicWriteJSON(timer, to: runningURL)
    }

    public func clearRunningTimer() {
        try? FileManager.default.removeItem(at: runningURL)
    }
}
