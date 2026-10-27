import Foundation
import SwiftUI
import TimeCore

@MainActor
final class AppState: ObservableObject {
    @Published private(set) var entries: [TimeEntry] = []
    @Published var config: Config = .default
    @Published private(set) var running: RunningTimer?
    @Published var storeError: String?
    @Published private(set) var now = Date()
    @Published var pendingSwitchWorkstream: String?

    let store: Store
    private let control: ControlStore // stopgap until Task 4 rewires AppState
    private var ticker: Timer?

    init(store: Store = Store(directory: AppPaths.dataDirectory)) {
        self.store = store
        self.control = ControlStore(directory: store.directory)
        do {
            entries = try store.loadEntries()
            config = try store.loadConfig()
        } catch {
            storeError = error.localizedDescription
        }
        running = control.loadRunningTimer() ?? store.legacyRunningTimer() // crash/restart recovery
        let ticker = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.now = Date() }
        }
        RunLoop.main.add(ticker, forMode: .common)
        self.ticker = ticker
    }

    /// Spec: refuse all writes while the data file is corrupt.
    var canWrite: Bool { storeError == nil }

    var currentMonth: String { TimeEntry.monthString(for: now) }

    var menuBarTitle: String {
        guard let running else { return "⏱" }
        let seconds = max(0, now.timeIntervalSince(running.start))
        let h = Int(seconds) / 3600
        let m = (Int(seconds) % 3600) / 60
        return String(format: "▶ %d:%02d · %@", h, m, shortName(running.workstream))
    }

    var monthToDateLabel: String {
        let total = Rollups.rollup(month: currentMonth, entries: entries).totalHours
        return "This month: " + CSVExport.formatHours(total) + "h"
    }

    func startTimer(workstream: String) {
        guard canWrite, running == nil else { return }
        let timer = RunningTimer(start: Date(), phase: config.currentPhase, workstream: workstream)
        do {
            try control.saveRunningTimer(timer)
            running = timer
            now = Date()
        } catch {
            storeError = error.localizedDescription
        }
    }

    func stopTimer(end: Date, note: String) {
        guard let running, canWrite else { return }
        let entry = TimeEntry.timerEntry(start: running.start, end: end,
                                         phase: running.phase,
                                         workstream: running.workstream, note: note)
        persist(entries + [entry])
        // If the write failed, keep the timer so no billable hours are lost.
        guard storeError == nil else { return }
        control.clearRunningTimer()
        self.running = nil
    }

    func discardTimer() {
        control.clearRunningTimer()
        running = nil
        pendingSwitchWorkstream = nil
    }

    func addManualEntry(date: String, hours: Double, workstream: String, note: String) throws {
        let hours = (hours * 100).rounded() / 100
        try Validation.validateManualEntry(date: date, hours: hours,
                                           today: TimeEntry.dateString(for: Date()))
        let entry = TimeEntry(date: date, hours: hours, phase: config.currentPhase,
                              workstream: workstream, note: note)
        persist(entries + [entry])
        if let storeError { throw WriteFailure.failed(storeError) }
    }

    func updateEntry(_ entry: TimeEntry) {
        persist(entries.map { $0.id == entry.id ? entry : $0 })
    }

    func deleteEntry(id: UUID) {
        persist(entries.filter { $0.id != id })
    }

    private func persist(_ newEntries: [TimeEntry]) {
        guard canWrite else { return }
        do {
            try store.saveEntries(newEntries)
            entries = newEntries
        } catch {
            storeError = error.localizedDescription
        }
    }

    private func shortName(_ workstream: String) -> String {
        // Keep the menu bar compact: first word chunk before any parenthetical.
        workstream.components(separatedBy: " (").first ?? workstream
    }
}

enum WriteFailure: LocalizedError {
    case failed(String)
    var errorDescription: String? {
        if case .failed(let message) = self { return "Could not save: \(message)" }
        return nil
    }
}
