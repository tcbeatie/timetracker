import ServiceManagement
import SwiftUI
import TimeCore

struct MenuContent: View {
    @EnvironmentObject var state: AppState
    @Environment(\.openWindow) private var openWindow

    private var tracker: Tracker { state.tracker }

    var body: some View {
        let defaultClient = tracker.defaultClient
        let canWrite = state.canWrite(defaultClient)
        let canStart = tracker.timerFileError == nil

        if let error = tracker.globalError {
            Text("⚠️ Registry problem — writes disabled")
            Text(error)
        }
        ForEach(tracker.clients.filter { $0.error != nil }) { client in
            Text("⚠️ \(client.displayName): \(client.error ?? "")")
        }
        ForEach(tracker.legacyTimerWarnings, id: \.self) { Text("⚠️ \($0)") }
        if let error = tracker.timerFileError { Text("⚠️ \(error)") }
        if let error = state.lastError { Text("⚠️ \(error)") }
        if tracker.clients.isEmpty && tracker.globalError == nil {
            Text("No clients registered. Add client folders to "
                 + "\(AppPaths.supportDirectory.path)/registry.json, then relaunch.")
        }

        if let defaultClient, state.running == nil {
            // MenuBarExtra menus ignore .disabled on a Menu and the warning above already
            // explains the problem, so an unusable client collapses to one line.
            if canWrite && canStart {
                // Info lines render dimmed; colour keeps them readable in the menu.
                Text("Client: \(defaultClient.displayName)").foregroundStyle(.yellow)
                ForEach(tracker.workstreams, id: \.self) { workstream in
                    Button("Start: \(workstream)") {
                        state.startTimer(workstream: workstream, clientPath: defaultClient.path)
                    }
                }
            } else {
                Text("Client: \(defaultClient.displayName) — "
                     + (canWrite ? "starting disabled" : "unavailable"))
                    .foregroundStyle(.yellow)
            }
            if tracker.clients.count > 1 && canStart {
                Menu("Start other client") {
                    ForEach(tracker.clients.filter { $0.path != defaultClient.path }) { client in
                        if state.canWrite(client) {
                            Menu(client.displayName) {
                                ForEach(tracker.workstreams, id: \.self) { workstream in
                                    Button(workstream) {
                                        state.startTimer(workstream: workstream,
                                                         clientPath: client.path)
                                    }
                                }
                            }
                        } else {
                            Button("\(client.displayName) — unavailable") {}
                                .disabled(true)
                        }
                    }
                }
            }
        } else if state.running != nil {
            Button("Stop…") {
                state.pendingSwitchWorkstream = nil
                open("stop")
            }
            .disabled(tracker.globalError != nil)
            if tracker.globalError == nil {
                Menu("Switch workstream") {
                    ForEach(tracker.workstreams, id: \.self) { workstream in
                        Button(workstream) {
                            state.pendingSwitchWorkstream = workstream
                            open("stop")
                        }
                    }
                }
            }
            Button("Discard timer") { state.discardTimer() }
                .disabled(tracker.globalError != nil)
        }

        Divider()
        if let label = state.monthToDateLabel {
            Text(label).foregroundStyle(.yellow)
            Divider()
        }

        Button("Add manual entry…") { open("manual") }
            .disabled(tracker.globalError != nil || !tracker.clients.contains(where: \.canWrite))
        Button("View entries…") { open("entries") }
            .disabled(defaultClient == nil)
        ForEach(tracker.clients) { client in
            if client.canWrite {
                Menu("Export \(client.displayName)") {
                    Button("Current month (\(state.currentMonth))") {
                        Exporter.exportAndReveal(state.currentMonth, client: client)
                    }
                    Button("Previous month (\(Rollups.previousMonth(of: state.currentMonth)))") {
                        Exporter.exportAndReveal(Rollups.previousMonth(of: state.currentMonth),
                                                 client: client)
                    }
                }
            } else {
                Button("Export \(client.displayName) — unavailable") {}
                    .disabled(true)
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
