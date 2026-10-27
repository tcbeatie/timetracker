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

    public func saveRegistry(_ registry: Registry) throws {
        try atomicWriteJSON(registry, to: registryURL)
    }

    /// Nil on missing or corrupt file: losing an in-flight timer's metadata is
    /// not worth blocking the app over, unlike corrupt billing records.
    public func loadRunningTimer() -> RunningTimer? {
        readRunningTimer(at: runningURL)
    }

    public func saveRunningTimer(_ timer: RunningTimer) throws {
        try atomicWriteJSON(timer, to: runningURL)
    }

    public func clearRunningTimer() {
        try? FileManager.default.removeItem(at: runningURL)
    }
}
