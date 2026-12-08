import SwiftUI

struct ContentView: View {
    @Environment(ReceiverSession.self) private var session
    @State private var hasReceiver = ReceiverStore.receiver != nil

    var body: some View {
        Group {
            if hasReceiver || session.isDemo {
                NavigationStack { RemoteView() }
            } else {
                ConnectView { hasReceiver = true }
            }
        }
        // A receiver can also be saved from Settings during the demo.
        .onChange(of: session.isDemo) { hasReceiver = ReceiverStore.receiver != nil }
    }
}
