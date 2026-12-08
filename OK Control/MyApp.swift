import SwiftUI

@main struct MyApp: App {
    @State private var session = ReceiverSession()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(session)
        }
        .onChange(of: scenePhase, initial: true) {
            #if DEBUG
            // App Store screenshots: a saved fake receiver so the title and Settings look set up.
            if CommandLine.arguments.contains("-demo"), !session.isDemo {
                ReceiverStore.receiver = ReceiverInfo(host: "192.168.1.40", model: ReceiverSession.demoModel, identifier: "0009B0E4A1C2")
                session.startDemo(forScreenshots: true)
            }
            #endif
            guard !session.isDemo else { return }
            // Hold the connection only while visible; the widget and controls use their own short-lived ones.
            if scenePhase == .active, ReceiverStore.receiver != nil {
                Task { await session.connect() }
            } else if scenePhase == .background {
                session.disconnect()
            }
        }
    }
}
