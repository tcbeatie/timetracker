import SwiftUI
import TimeCore

struct ManualEntryView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var hoursText = ""
    @State private var workstream = ""
    @State private var note = ""
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add manual entry").font(.headline)
            DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
            TextField("Hours", text: $hoursText, prompt: Text("e.g. 2.5"))
                .textFieldStyle(.roundedBorder)
            Picker("Workstream", selection: $workstream) {
                ForEach((state.config.workstreams ?? []), id: \.self) { Text($0).tag($0) }
            }
            TextField("Note", text: $note, prompt: Text("What did you work on?"))
                .textFieldStyle(.roundedBorder)
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red).font(.callout)
            }
            HStack {
                Button("Cancel") { dismiss() }
                Spacer()
                Button("Save entry") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!state.canWrite)
            }
        }
        .padding(20)
        .frame(width: 380)
        .onAppear {
            date = Date()
            hoursText = ""
            note = ""
            errorMessage = nil
            workstream = (state.config.workstreams ?? []).first ?? ""
        }
    }

    private func save() {
        guard let hours = Double(hoursText) else {
            errorMessage = "Hours must be a number, e.g. 2.5."
            return
        }
        do {
            try state.addManualEntry(date: TimeEntry.dateString(for: date), hours: hours,
                                     workstream: workstream, note: note)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
