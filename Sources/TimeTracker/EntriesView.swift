import SwiftUI
import TimeCore

/// The entry being edited and the client it was opened from, captured once so a
/// change of default client while the sheet is open cannot redirect the save.
private struct EditTarget: Identifiable {
    let entry: TimeEntry
    let clientPath: String
    var id: UUID { entry.id }
}

struct EntriesView: View {
    @EnvironmentObject var state: AppState
    @State private var editing: EditTarget?

    var body: some View {
        let client = state.tracker.defaultClient
        let rollup = Rollups.rollup(month: state.currentMonth, entries: client?.entries ?? [])
        let overlaps = Validation.overlappingEntryIDs(rollup.entries)

        VStack(alignment: .leading, spacing: 8) {
            Text("\(ReportHTML.monthTitle(rollup.month)) — "
                 + "\(CSVExport.formatHours(rollup.totalHours)) hours")
                .font(.headline)
            if let lastError = state.lastError {
                Text(lastError).font(.callout).foregroundStyle(.red)
            }
            if rollup.entries.isEmpty {
                Text("No entries this month yet.").foregroundStyle(.secondary)
                Spacer()
            } else {
                List(rollup.entries) { entry in
                    HStack(spacing: 8) {
                        Text(overlaps.contains(entry.id) ? "⚠️" : "")
                            .frame(width: 20)
                            .help("Overlaps another timed entry")
                        Text(entry.date).monospacedDigit().frame(width: 84, alignment: .leading)
                        Text(CSVExport.formatHours(entry.hours) + "h")
                            .monospacedDigit().frame(width: 50, alignment: .trailing)
                        Text("P\(entry.phase)").frame(width: 28)
                        Text(entry.workstream).frame(width: 150, alignment: .leading)
                        Text(entry.note).lineLimit(1).foregroundStyle(.secondary)
                        Spacer()
                        Button("Edit") {
                            if let client { editing = EditTarget(entry: entry, clientPath: client.path) }
                        }
                        Button("Delete", role: .destructive) {
                            if let client { state.deleteEntry(id: entry.id, clientPath: client.path) }
                        }
                        .disabled(!state.canWrite(client))
                    }
                }
            }
        }
        .padding(16)
        .frame(minWidth: 640, minHeight: 400)
        .navigationTitle("\(client?.displayName ?? "") Entries")
        .sheet(item: $editing) { target in
            EntryEditSheet(entry: target.entry, clientPath: target.clientPath)
                .environmentObject(state)
        }
    }
}

private struct EntryEditSheet: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    let entry: TimeEntry
    let clientPath: String
    @State private var hoursText = ""
    @State private var workstream = ""
    @State private var note = ""
    @State private var phase = 0
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Edit entry — \(entry.date)").font(.headline)
            TextField("Hours", text: $hoursText).textFieldStyle(.roundedBorder)
            Picker("Workstream", selection: $workstream) {
                ForEach(state.tracker.workstreams, id: \.self) { Text($0).tag($0) }
            }
            Picker("Phase", selection: $phase) {
                ForEach(Array(Defaults.phases), id: \.self) { Text("Phase \($0)").tag($0) }
            }
            TextField("Note", text: $note).textFieldStyle(.roundedBorder)
            if entry.start != nil {
                Text("Changing hours converts this timed entry to a manual one.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red).font(.callout)
            }
            HStack {
                Button("Cancel") { dismiss() }
                Spacer()
                Button("Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!state.canWrite(state.tracker.client(clientPath)))
            }
        }
        .padding(20)
        .frame(width: 380)
        .onAppear {
            hoursText = CSVExport.formatHours(entry.hours)
            workstream = entry.workstream
            note = entry.note
            phase = entry.phase
        }
    }

    private func save() {
        guard var hours = Double(hoursText) else {
            errorMessage = "Hours must be a number."
            return
        }
        guard hours > 0, hours <= 24 else {
            errorMessage = hours <= 0 ? "Hours must be greater than zero." : "Hours cannot exceed 24."
            return
        }
        hours = (hours * 100).rounded() / 100
        var updated = entry
        if hours != entry.hours {
            updated.start = nil   // timestamps no longer describe the entry
            updated.end = nil
        }
        updated.hours = hours
        updated.workstream = workstream
        updated.note = note
        updated.phase = phase
        if state.updateEntry(updated, clientPath: clientPath) {
            dismiss()
        } else {
            errorMessage = state.lastError
        }
    }
}
