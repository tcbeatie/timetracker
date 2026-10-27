import Foundation
import SwiftUI
import TimeCore

/// Thin SwiftUI wrapper over `Tracker`: all rules live there.
@MainActor
final class AppState: ObservableObject {
    @Published private(set) var now = Date()
    @Published var pendingSwitchWorkstream: String?
    /// Last failed action; cleared by the next action.
    @Published var lastError: String?

    let tracker: Tracker
    private var ticker: Timer?

    init() {
        let directory = AppPaths.supportDirectory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        tracker = Tracker(control: ControlStore(directory: directory),
                          legacyFolder: AppPaths.legacyFolder)
        let ticker = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.now = Date() }
        }
        RunLoop.main.add(ticker, forMode: .common)
        self.ticker = ticker
    }

    var running: RunningTimer? { tracker.running }

    var currentMonth: String { TimeEntry.monthString(for: now) }

    /// Refuses all writes while the registry is corrupt or the client has a problem.
    func canWrite(_ client: Client?) -> Bool {
        tracker.globalError == nil && client?.canWrite == true
    }

    /// Name of the client being timed; falls back to the folder name if it is unregistered.
    var runningClientName: String? {
        guard let path = running?.engagementPath else { return nil }
        return tracker.client(path)?.displayName
            ?? URL(fileURLWithPath: path).deletingLastPathComponent().lastPathComponent
    }

    var menuBarTitle: String {
        guard let running else { return "⏱" }
        let seconds = max(0, now.timeIntervalSince(running.start))
        let h = Int(seconds) / 3600
        let m = (Int(seconds) % 3600) / 60
        let client = runningClientName.map { $0 + "/" } ?? ""
        return String(format: "▶ %d:%02d · %@%@", h, m, client, shortName(running.workstream))
    }

    var monthToDateLabel: String? {
        let months = tracker.monthHours(month: currentMonth)
        guard !months.isEmpty else { return nil }
        return "This month: " + months
            .map { "\($0.name) \(CSVExport.formatHours($0.hours))h" }
            .joined(separator: " · ")
    }

    // MARK: Actions

    @discardableResult
    func startTimer(workstream: String, clientPath: String) -> Bool {
        perform { try tracker.start(workstream: workstream, clientPath: clientPath, now: Date()) }
    }

    @discardableResult
    func stopTimer(end: Date, note: String) -> Bool {
        perform { try tracker.stop(end: end, note: note) }
    }

    /// The stop half can succeed before the start half fails; the menu then shows
    /// the true state (entry logged, no timer) alongside the error.
    @discardableResult
    func switchWorkstream(to workstream: String, end: Date, note: String) -> Bool {
        let saved = perform { try tracker.switchWorkstream(to: workstream, end: end, note: note) }
        // Keep the switch intent if the stop failed and the timer is still running.
        if saved || tracker.running == nil { pendingSwitchWorkstream = nil }
        return saved
    }

    func discardTimer() {
        tracker.discard()
        pendingSwitchWorkstream = nil
        now = Date()
        objectWillChange.send()
    }

    /// Throws so the form can show the message inline.
    func addManualEntry(clientPath: String, date: String, hours: Double,
                        workstream: String, note: String) throws {
        defer { objectWillChange.send() }
        try tracker.addManualEntry(clientPath: clientPath, date: date, hours: hours,
                                   workstream: workstream, note: note,
                                   today: TimeEntry.dateString(for: Date()))
    }

    @discardableResult
    func updateEntry(_ entry: TimeEntry, clientPath: String) -> Bool {
        perform { try tracker.updateEntry(entry, clientPath: clientPath) }
    }

    @discardableResult
    func deleteEntry(id: UUID, clientPath: String) -> Bool {
        perform { try tracker.deleteEntry(id: id, clientPath: clientPath) }
    }

    /// Runs a tracker call; always refreshes views, since a throwing call may still
    /// have changed state.
    private func perform(_ body: () throws -> Void) -> Bool {
        lastError = nil
        defer { now = Date(); objectWillChange.send() }
        do {
            try body()
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    private func shortName(_ workstream: String) -> String {
        // Keep the menu bar compact: first word chunk before any parenthetical.
        workstream.components(separatedBy: " (").first ?? workstream
    }
}
