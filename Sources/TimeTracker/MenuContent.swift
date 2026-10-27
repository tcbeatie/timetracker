import ServiceManagement
import SwiftUI
import TimeCore

struct MenuContent: View {
    @EnvironmentObject var state: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let error = state.storeError {
            Text("⚠️ Data file problem — writes disabled")
            Text(error)
        }

        if state.running == nil {
            ForEach((state.config.workstreams ?? []), id: \.self) { workstream in
                Button("Start: \(workstream)") { state.startTimer(workstream: workstream) }
                    .disabled(!state.canWrite)
            }
        } else {
            Button("Stop…") {
                state.pendingSwitchWorkstream = nil
                open("stop")
            }
            .disabled(!state.canWrite)
            Menu("Switch workstream") {
                ForEach((state.config.workstreams ?? []), id: \.self) { workstream in
                    Button(workstream) {
                        state.pendingSwitchWorkstream = workstream
                        open("stop")
                    }
                }
            }
            .disabled(!state.canWrite)
            Button("Discard timer") { state.discardTimer() }
        }

        Divider()
        Text(state.monthToDateLabel)
        Divider()

        Button("Add manual entry…") { open("manual") }
            .disabled(!state.canWrite)
        Button("View entries…") { open("entries") }
        Menu("Export") {
            Button("Current month (\(state.currentMonth))") {
                Exporter.exportAndReveal(state.currentMonth, state: state)
            }
            Button("Previous month (\(Rollups.previousMonth(of: state.currentMonth)))") {
                Exporter.exportAndReveal(Rollups.previousMonth(of: state.currentMonth),
                                         state: state)
            }
        }

        Divider()
        if Bundle.main.bundleIdentifier != nil {
            // SMAppService only works from a real .app bundle, not `swift run`.
            Button(launchAtLoginTitle) { toggleLaunchAtLogin() }
        }
        Button("Quit") { NSApplication.shared.terminate(nil) }
    }

    private var launchAtLoginTitle: String {
        SMAppService.mainApp.status == .enabled
            ? "Disable Launch at Login" : "Enable Launch at Login"
    }

    private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSLog("Launch at login toggle failed: \(error)")
        }
    }

    private func open(_ id: String) {
        openWindow(id: id)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
}
