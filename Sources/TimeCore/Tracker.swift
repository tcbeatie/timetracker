import Foundation

/// One registered client folder and what loaded from it.
public struct Client: Identifiable {
    /// Normalized folder path; the client's identity.
    public let path: String
    public var config: Config?
    public var entries: [TimeEntry]
    /// Load or write failure, or "Folder not found". Blocks writes for this client only.
    public var error: String?

    /// Non-empty `projectName`, else the name of the folder containing `timetracking/`.
    public var displayName: String {
        if let name = config?.projectName, !name.isEmpty { return name }
        return URL(fileURLWithPath: path).deletingLastPathComponent().lastPathComponent
    }

    public var canWrite: Bool { error == nil && config != nil }
    public var id: String { path }
}

public enum TrackerError: LocalizedError {
    case clientUnavailable(String)
    case timerAlreadyRunning
    case noTimer
    case writeFailed(String)
    case entryNotFound(String)

    public var errorDescription: String? {
        switch self {
        case .clientUnavailable(let message): return message
        case .timerAlreadyRunning: return "A timer is already running. Stop it first."
        case .noTimer: return "No timer is running."
        case .writeFailed(let message): return "Could not save: \(message)"
        case .entryNotFound(let client): return "\(client): that entry no longer exists."
        }
    }
}

/// Multi-client state and rules: one global timer, per-client stores and errors,
/// and the most-recent client. UI-free; `AppState` wraps it.
public final class Tracker {
    public private(set) var clients: [Client] = []
    public private(set) var running: RunningTimer?
    /// Corrupt or unreadable registry.json: all writes refused.
    public private(set) var globalError: String?
    /// One line per folder holding a pre-registry running.json (left untouched).
    public private(set) var legacyTimerWarnings: [String] = []
    /// Corrupt or unreadable global running.json: left untouched and starting is refused.
    public private(set) var timerFileError: String?

    /// The shared workstream list; saved to registry.json on change.
    public var workstreams: [String] {
        get { registry.workstreams }
        set {
            registry.workstreams = newValue
            saveRegistry()
        }
    }

    private let control: ControlStore
    private let makeStore: (URL) -> Store
    private var registry = Registry(engagements: [], lastUsedPath: nil, workstreams: [])

    public init(control: ControlStore, legacyFolder: URL,
                makeStore: @escaping (URL) -> Store = Store.init(directory:)) {
        self.control = control
        self.makeStore = makeStore
        do {
            running = try control.loadRunningTimer()
        } catch {
            timerFileError = "\(control.runningTimerPath): \(error.localizedDescription) "
                + "Starting a timer is disabled."
        }
        do {
            if let saved = try control.loadRegistry() {
                registry = saved
            } else {
                registry = Registry.initial(legacyFolder: legacyFolder)
                saveRegistry()
            }
        } catch {
            globalError = error.localizedDescription
            return
        }
        clients = registry.uniquePaths.map(loadClient)

        // The legacy folder may hold a timer without being registered (no entries.json yet).
        var folders = clients
        let legacyPath = Registry.normalize(legacyFolder.path)
        if client(legacyPath) == nil { folders.append(loadClient(legacyPath)) }
        legacyTimerWarnings = folders.compactMap { folder in
            guard let old = store(folder.path).legacyRunningTimer() else { return nil }
            let when = old.start.formatted(date: .abbreviated, time: .shortened)
            return "\(folder.displayName): an old running timer from \(when) (\(old.workstream)) "
                + "was found in running.json. Log it as a manual entry, then delete that file."
        }
    }

    /// `lastUsedPath` if registered, else the first writable client, else the first.
    public var defaultClient: Client? {
        registry.lastUsedPath.flatMap(client) ?? clients.first(where: \.canWrite) ?? clients.first
    }

    public func client(_ path: String) -> Client? {
        let path = Registry.normalize(path)
        return clients.first { $0.path == path }
    }

    // MARK: Timer

    public func start(workstream: String, clientPath: String, now: Date) throws {
        try refuseIfGlobalError()
        if let timerFileError { throw TrackerError.writeFailed(timerFileError) }
        guard running == nil else { throw TrackerError.timerAlreadyRunning }
        let target = try writableClient(clientPath)
        let timer = RunningTimer(start: now, phase: target.config!.currentPhase,
                                 workstream: workstream, engagementPath: target.path)
        do {
            try control.saveRunningTimer(timer)
        } catch {
            throw TrackerError.writeFailed(error.localizedDescription)
        }
        running = timer
        setLastUsed(target.path)
    }

    /// Writes the entry into the timer's own folder, registered or not. On failure
    /// the timer is kept so no billable time is lost.
    public func stop(end: Date, note: String) throws {
        try refuseIfGlobalError()
        guard let timer = running else { throw TrackerError.noTimer }
        guard let path = timer.engagementPath else {
            throw TrackerError.clientUnavailable("The running timer has no client folder.")
        }
        let target = client(path) ?? loadClient(Registry.normalize(path))
        guard target.canWrite else { throw unavailable(target) }
        let entry = TimeEntry.timerEntry(start: timer.start, end: end, phase: timer.phase,
                                         workstream: timer.workstream, note: note)
        try persist(target.entries + [entry], to: target)
        control.clearRunningTimer()
        running = nil
        setLastUsed(target.path)
    }

    /// Stops, then restarts on the stopped timer's client, never the default client.
    public func switchWorkstream(to workstream: String, end: Date, note: String) throws {
        guard let path = running?.engagementPath else { throw TrackerError.noTimer }
        try stop(end: end, note: note)
        try start(workstream: workstream, clientPath: path, now: end)
    }

    /// Ignored while the registry or running.json is corrupt (never touched then).
    public func discard() {
        guard globalError == nil, timerFileError == nil else { return }
        control.clearRunningTimer()
        running = nil
    }

    // MARK: Entries

    public func addManualEntry(clientPath: String, date: String, hours: Double,
                               workstream: String, note: String, today: String) throws {
        try refuseIfGlobalError()
        let target = try writableClient(clientPath)
        let hours = (hours * 100).rounded() / 100
        try Validation.validateManualEntry(date: date, hours: hours, today: today)
        let entry = TimeEntry(date: date, hours: hours, phase: target.config!.currentPhase,
                              workstream: workstream, note: note)
        try persist(target.entries + [entry], to: target)
        // lastUsedPath never changes while a timer runs.
        if running == nil { setLastUsed(target.path) }
    }

    public func updateEntry(_ entry: TimeEntry, clientPath: String) throws {
        try refuseIfGlobalError()
        let target = try writableClient(clientPath)
        guard target.entries.contains(where: { $0.id == entry.id }) else {
            throw TrackerError.entryNotFound(target.displayName)
        }
        try persist(target.entries.map { $0.id == entry.id ? entry : $0 }, to: target)
    }

    public func deleteEntry(id: UUID, clientPath: String) throws {
        try refuseIfGlobalError()
        let target = try writableClient(clientPath)
        guard target.entries.contains(where: { $0.id == id }) else {
            throw TrackerError.entryNotFound(target.displayName)
        }
        try persist(target.entries.filter { $0.id != id }, to: target)
    }

    /// Registered clients with a config, in registry order.
    public func monthHours(month: String) -> [(name: String, hours: Double)] {
        clients.filter { $0.config != nil }.map {
            ($0.displayName, Rollups.rollup(month: month, entries: $0.entries).totalHours)
        }
    }

    // MARK: Private

    private func store(_ path: String) -> Store {
        makeStore(URL(fileURLWithPath: path))
    }

    /// Loads one folder in isolation: any failure lands in `error`, never thrown.
    private func loadClient(_ path: String) -> Client {
        guard folderExists(path) else {
            return Client(path: path, config: nil, entries: [], error: "Folder not found")
        }
        let store = store(path)
        var client = Client(path: path, config: nil, entries: [], error: nil)
        do {
            client.config = try store.loadConfig()
            client.entries = try store.loadEntries()
        } catch {
            client.error = error.localizedDescription
        }
        return client
    }

    private func folderExists(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
            && isDirectory.boolValue
    }

    private func writableClient(_ path: String) throws -> Client {
        guard let client = client(path) else {
            throw TrackerError.clientUnavailable("\(path) is not a registered client folder.")
        }
        guard client.canWrite else { throw unavailable(client) }
        return client
    }

    private func unavailable(_ client: Client) -> TrackerError {
        .clientUnavailable("\(client.displayName): \(client.error ?? "config.json is missing.")")
    }

    private func refuseIfGlobalError() throws {
        if let globalError { throw TrackerError.writeFailed(globalError) }
    }

    /// Saves to the client's own folder. On failure the client is put in error and
    /// in-memory entries are left as they were on disk. A folder moved or renamed
    /// while the app runs is never recreated.
    private func persist(_ entries: [TimeEntry], to target: Client) throws {
        let index = clients.firstIndex { $0.path == target.path }
        guard folderExists(target.path) else {
            if let index { clients[index].error = "Folder not found" }
            throw TrackerError.clientUnavailable("\(target.displayName): Folder not found")
        }
        do {
            try store(target.path).saveEntries(entries)
        } catch {
            if let index { clients[index].error = error.localizedDescription + " Relaunch to retry." }
            throw TrackerError.writeFailed(error.localizedDescription)
        }
        if let index { clients[index].entries = entries }
    }

    private func setLastUsed(_ path: String) {
        registry.lastUsedPath = path
        saveRegistry()
    }

    /// Best effort: losing `lastUsedPath` or a workstream name is not worth failing
    /// a write that already reached the client's folder. Never overwrites a corrupt file.
    private func saveRegistry() {
        guard globalError == nil else { return }
        try? control.saveRegistry(registry)
    }
}
