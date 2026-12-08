import SwiftUI

/// Finds and saves the receiver, grants Local Network access (from the foreground, where iOS can show the prompt),
/// and sets the volume ceiling.
struct SetupView: View {
    @Environment(ReceiverSession.self) private var session
    @State private var receiver = ReceiverStore.receiver
    @State private var candidates: [ReceiverInfo] = []
    @State private var manualHost = ""
    @State private var scanning = false
    @State private var message: String?
    @State private var ceiling = ReceiverStore.volumeCeiling

    var body: some View {
        Form {
            Section("Receiver") {
                if let receiver {
                    LabeledContent("Saved", value: receiver.model ?? "Onkyo receiver")
                    LabeledContent("Address", value: receiver.host)
                    if let id = receiver.identifier { LabeledContent("ID", value: id) }
                } else {
                    Text("No receiver saved yet.").foregroundStyle(.secondary)
                }
                Button(scanning ? "Scanning…" : "Scan network", systemImage: "dot.radiowaves.left.and.right", action: scan)
                    .disabled(scanning)
                ForEach(candidates, id: \.host) { info in
                    Button("\(info.model ?? "Receiver at") \(info.host)") { save(info) }
                }
                HStack {
                    TextField("Or enter an IP address", text: $manualHost)
                        .keyboardType(.numbersAndPunctuation)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Use") { save(ReceiverInfo(host: manualHost.trimmingCharacters(in: .whitespaces))) }
                        .disabled(manualHost.isEmpty)
                }
            }
            Section {
                Button("Check connection", systemImage: "checkmark.circle", action: check)
                    .disabled(receiver == nil)
                if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
            } footer: {
                Text("Sends read-only status queries. If iOS asks to find devices on your local network, choose Allow.")
            }
            Section {
                Stepper("Volume ceiling: \(ceiling)", value: $ceiling, in: 0 ... 200, step: 5)
                    .onChange(of: ceiling) { ReceiverStore.volumeCeiling = ceiling }
            } header: {
                Text("Safety")
            } footer: {
                Text("Sliders and \"Set Volume\" never go above this. Raise it once you know your receiver's volume scale.")
            }
            Section("Advanced") {
                NavigationLink { ControlsView() } label: { Label("All controls", systemImage: "switch.2") }
                NavigationLink { ConsoleView() } label: { Label("Console", systemImage: "terminal") }
            }
        }
        .navigationTitle("Settings")
    }

    private func save(_ info: ReceiverInfo) {
        ReceiverStore.receiver = info
        receiver = info
        candidates = []
        message = "Saved \(info.host)."
        if session.isDemo { session.endDemo() }
        session.disconnect()
        Task { await session.connect() }
    }

    private func scan() {
        scanning = true
        message = nil
        Task {
            // The first attempt can be denied while the Local Network prompt is on screen, so retry.
            var found: [ReceiverInfo] = []
            for _ in 0 ..< 3 where found.isEmpty { found = await Discovery.discover() }
            candidates = found
            if found.count == 1 { save(found[0]) }
            else if found.isEmpty { message = "Nothing found. Check Local Network access for OK Control in Settings, or enter the IP address." }
            scanning = false
        }
    }

    private func check() {
        message = "Checking…"
        Task {
            do {
                let status = try await ReceiverService.refresh()
                receiver = ReceiverStore.receiver
                let level = status.volume.map(String.init) ?? "unknown"
                message = "Connected. Power \(status.powered == true ? "on" : "off"), volume \(level), \(status.muted == true ? "muted" : "not muted")."
            } catch {
                message = (error as? OnkyoError).map { String(localized: $0.localizedStringResource) } ?? error.localizedDescription
            }
        }
    }
}
