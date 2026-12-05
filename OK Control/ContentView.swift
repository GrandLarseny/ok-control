import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            RemoteView().tabItem { Label("Remote", systemImage: "slider.horizontal.3") }
            PlayingView().tabItem { Label("Playing", systemImage: "play.circle") }
            ControlsView().tabItem { Label("Controls", systemImage: "switch.2") }
            ConsoleView().tabItem { Label("Console", systemImage: "terminal") }
            NavigationStack { SetupView() }.tabItem { Label("Receiver", systemImage: "hifispeaker.2") }
        }
    }
}
