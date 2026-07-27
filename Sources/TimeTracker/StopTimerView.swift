import SwiftUI
import TimeCore

struct StopTimerView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var note = ""
    @State private var end = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let running = state.running {
                Text("Stop timer — \(running.workstream)").font(.headline)
                LabeledContent("Started",
                    value: running.start.formatted(date: .abbreviated, time: .shortened))
                if TimerGuard.isOverGuard(start: running.start, now: Date()) {
                    Text("Timer ran over \(Int(TimerGuard.maxHours)) hours — end time was "
                         + "trimmed. Adjust it if you really worked longer.")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
                DatePicker("End", selection: $end, in: running.start...Date())
                TextField("Note", text: $note, prompt: Text("What did you work on?"))
                    .textFieldStyle(.roundedBorder)
                if let storeError = state.storeError {
                    Text("Could not save: \(storeError)")
                        .font(.callout).foregroundStyle(.red)
                }
                HStack {
                    Button("Cancel") {
                        state.pendingSwitchWorkstream = nil
                        dismiss()
                    }
                    Spacer()
                    Button(state.pendingSwitchWorkstream == nil ? "Save entry" : "Save & switch") {
                        let next = state.pendingSwitchWorkstream
                        state.stopTimer(end: end, note: note)
                        guard state.storeError == nil else { return }
                        state.pendingSwitchWorkstream = nil
                        if let next { state.startTimer(workstream: next) }
                        note = ""
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!state.canWrite)
                }
            } else {
                Text("No timer running.")
                Button("Close") { dismiss() }
            }
        }
        .padding(20)
        .frame(width: 380)
        .onAppear {
            note = ""
            if let running = state.running {
                end = TimerGuard.suggestedEnd(start: running.start, now: Date())
            }
        }
    }
}
