import AppIntents
import SwiftUI

struct RemoteView: View {
    @Environment(ReceiverSession.self) private var session

    var body: some View {
        NavigationStack {
            Form {
                ConnectionBanner()
                ZoneSection(zone: .main)
                if !session.unsupported.contains(Zone.zone2.power) { ZoneSection(zone: .zone2) }
                if !session.unsupported.contains(Zone.zone3.power) { ZoneSection(zone: .zone3) }
                SoundSection()
            }
            .navigationTitle("Remote")
        }
    }
}

struct ConnectionBanner: View {
    @Environment(ReceiverSession.self) private var session

    var body: some View {
        Section {
            switch session.state {
            case .connected:
                Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .connecting:
                Label("Connecting…", systemImage: "ellipsis.circle")
            case .idle:
                Button("Connect", systemImage: "bolt.horizontal") { Task { await session.connect() } }
            case .failed(let reason):
                VStack(alignment: .leading, spacing: 6) {
                    Label(reason, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Button("Retry") { Task { await session.connect() } }
                }
            }
            if let error = session.lastError { Text(error).font(.footnote).foregroundStyle(.red) }
        }
    }
}

/// Power, volume, mute and input for one zone. Controls reflect what the receiver last reported.
struct ZoneSection: View {
    let zone: Zone
    @Environment(ReceiverSession.self) private var session
    @AppStorage("volumeCeiling", store: UserDefaults(suiteName: appGroupID)) private var ceiling = 50
    @State private var dragging: Double?

    private var title: String { zone == .main ? "Main" : zone == .zone2 ? "Zone 2" : "Zone 3" }
    private var level: Int { session.int(zone.volume) ?? 0 }

    var body: some View {
        Section {
            Toggle("Power", isOn: Binding(
                get: { session.values[zone.power] == "01" },
                set: { session.send(zone.power + ($0 ? "01" : "00")) }))

            HStack(spacing: 16) {
                Button("Quieter", systemImage: "minus.circle.fill") { session.send(zone.volume + "DOWN") }
                    .labelStyle(.iconOnly).font(.title2)
                Slider(value: Binding(get: { dragging ?? Double(min(level, ceiling)) }, set: { dragging = $0 }),
                       in: 0 ... Double(max(ceiling, 1)), step: 1) { editing in
                    if !editing, let value = dragging {
                        session.send(zone.volume + hex2(Int(value)))
                        dragging = nil
                    }
                }
                Button("Louder", systemImage: "plus.circle.fill") { session.send(zone.volume + "UP") }
                    .labelStyle(.iconOnly).font(.title2)
                Text("\(Int(dragging ?? Double(level)))").monospacedDigit().frame(minWidth: 32)
            }
            .buttonStyle(.borderless)

            Toggle("Mute", isOn: Binding(
                get: { session.values[zone.mute] == "01" },
                set: { session.send(zone.mute + ($0 ? "01" : "00")) }))

            Picker("Input", selection: Binding(
                get: { session.values[zone.input].flatMap(InputSource.init(rawValue:)) },
                set: { if let input = $0 { session.send(zone.input + input.rawValue) } })) {
                Text("Other").tag(InputSource?.none)
                ForEach(InputSource.allCases, id: \.self) { Text($0.displayName).tag(Optional($0)) }
            }
        } header: {
            Text(title)
        } footer: {
            if let raw = session.values[zone.input], InputSource(rawValue: raw) == nil,
               let label = Catalog.label(code: "SLI", param: raw) {
                Text("Current input: \(label)")
            }
        }
    }
}

struct SoundSection: View {
    @Environment(ReceiverSession.self) private var session

    var body: some View {
        Section("Sound & display") {
            Picker("Listening mode", selection: Binding(
                get: { session.values["LMD"].flatMap(ListeningMode.init(rawValue:)) },
                set: { if let mode = $0 { session.send("LMD" + mode.rawValue) } })) {
                Text("Other").tag(ListeningMode?.none)
                ForEach(ListeningMode.allCases, id: \.self) { Text($0.displayName).tag(Optional($0)) }
            }
            Picker("Display", selection: Binding(
                get: { session.values["DIM"].flatMap(DimmerLevel.init(rawValue:)) },
                set: { if let level = $0 { session.send("DIM" + level.rawValue) } })) {
                Text("Other").tag(DimmerLevel?.none)
                ForEach(DimmerLevel.allCases, id: \.self) { Text($0.displayName).tag(Optional($0)) }
            }
            Stepper(sleepText, onIncrement: { sleep(by: 15) }, onDecrement: { sleep(by: -15) })
        }
    }

    private var sleepMinutes: Int { session.int("SLP") ?? 0 }
    private var sleepText: String { sleepMinutes == 0 ? "Sleep timer: off" : "Sleep timer: \(sleepMinutes) min" }

    private func sleep(by delta: Int) {
        let next = max(0, min(90, sleepMinutes + delta))
        session.send("SLP" + (next == 0 ? "OFF" : hex2(next)))
    }
}

extension AppEnum {
    /// Plain-text name from the same table Shortcuts uses.
    var displayName: String {
        Self.caseDisplayRepresentations[self].map { String(localized: $0.title) } ?? "\(self)"
    }
}
