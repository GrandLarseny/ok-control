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
            if CommandLine.arguments.contains("-demo") { return session.loadDemo() }
            #endif
            // Hold the connection only while visible; the widget and controls use their own short-lived ones.
            if scenePhase == .active, ReceiverStore.receiver != nil {
                Task { await session.connect() }
            } else if scenePhase == .background {
                session.disconnect()
            }
        }
    }
}
