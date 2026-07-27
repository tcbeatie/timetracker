import SwiftUI
import TimeCore

@main
struct TimeTrackerApp: App {
    @StateObject private var state = AppState()

    init() {
        // Menu-bar only: no dock icon even when run via `swift run` (the
        // bundled app also sets LSUIElement).
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContent().environmentObject(state)
        } label: {
            Text(state.menuBarTitle)
        }

        Window("Stop Timer", id: "stop") {
            StopTimerView().environmentObject(state)
        }
        .windowResizability(.contentSize)

        Window("Add Manual Entry", id: "manual") {
            ManualEntryView().environmentObject(state)
        }
        .windowResizability(.contentSize)

        Window("FareAudit Entries", id: "entries") {
            EntriesView().environmentObject(state)
        }
    }
}
