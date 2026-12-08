import AppIntents
import SwiftUI

/// The one main screen: main-zone volume and input, what's playing, other zones and sound.
struct RemoteView: View {
    @Environment(ReceiverSession.self) private var session
    @State private var showingSettings = false

    private var powered: Bool { session.values[Zone.main.power] == "01" }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                DemoBanner {
                    // With nothing saved, ContentView swaps back to the connect screen on its own.
                    if ReceiverStore.receiver != nil { Task { await session.connect() } }
                }
                ConnectionBanner()
                VolumeCard(zone: .main)
                InputStrip(zone: .main)
                NowPlayingCard()
                ForEach([Zone.zone2, .zone3], id: \.self) { zone in
                    if !session.unsupported.contains(zone.power) { ZoneTile(zone: zone) }
                }
                SoundCard()
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(session.isDemo ? ReceiverSession.demoModel : ReceiverStore.receiver?.model ?? "Receiver")
        .navigationSubtitle(subtitle)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Settings", systemImage: "gearshape") { showingSettings = true }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(powered ? "Turn off" : "Turn on", systemImage: "power") {
                    session.send(Zone.main.power + (powered ? "00" : "01"))
                }
                .tint(powered ? .accentColor : .secondary)
                .disabled(session.state != .connected)
            }
        }
        .sheet(isPresented: $showingSettings) {
            NavigationStack {
                SetupView().toolbar { Button("Done") { showingSettings = false } }
            }
        }
    }

    private var subtitle: String {
        switch session.state {
        case .connected: powered ? "On" : "Standby"
        case .connecting: "Connecting…"
        case .idle, .failed: "Not connected"
        }
    }
}

/// Stays on screen for the whole demo, so sample data is never mistaken for a real receiver.
struct DemoBanner: View {
    let onExit: () -> Void
    @Environment(ReceiverSession.self) private var session

    var body: some View {
        if session.isDemo, !session.isScreenshotDemo {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "play.rectangle.fill").font(.title3).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Demo mode").font(.subheadline.weight(.semibold))
                    Text("Sample data. Nothing is sent to a receiver.").font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button("Exit") {
                    session.endDemo()
                    onExit()
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Exit demo")
            }
            .card()
        }
    }
}

/// Only speaks up when something is wrong; a healthy connection shows as the nav subtitle.
struct ConnectionBanner: View {
    @Environment(ReceiverSession.self) private var session

    var body: some View {
        let message: String? = switch session.state {
        case .idle: "Not connected."
        case .failed(let reason): reason
        default: session.lastError
        }
        if let message {
            HStack(alignment: .firstTextBaseline) {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Spacer()
                if session.state != .connected, session.state != .connecting {
                    Button("Retry") { Task { await session.connect() } }
                        .buttonStyle(.bordered)
                }
            }
            .font(.subheadline)
            .card()
        }
    }
}

/// Big volume readout, slider, step buttons and mute for one zone. Never goes above the volume ceiling.
struct VolumeCard: View {
    let zone: Zone
    @Environment(ReceiverSession.self) private var session
    @AppStorage("volumeCeiling", store: UserDefaults(suiteName: appGroupID)) private var ceiling = 50
    @State private var dragging: Double?

    private var level: Int { session.int(zone.volume) ?? 0 }
    private var muted: Bool { session.values[zone.mute] == "01" }

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Volume").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                Spacer()
                Button(muted ? "Unmute" : "Mute", systemImage: muted ? "speaker.slash.fill" : "speaker.wave.2.fill") {
                    session.send(zone.mute + (muted ? "00" : "01"))
                }
                .labelStyle(.iconOnly)
                .font(.title3)
                .foregroundStyle(muted ? Color.orange : .secondary)
                .frame(minWidth: 44, minHeight: 44)
                .contentTransition(.symbolEffect(.replace))
            }
            Text("\(Int(dragging ?? Double(level)))")
                .font(.system(size: 72, weight: .light, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(muted ? .secondary : .primary)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Volume \(level)\(muted ? ", muted" : "")")
            HStack(spacing: 12) {
                step("Quieter", "minus", "DOWN")
                Slider(value: Binding(get: { dragging ?? Double(min(level, ceiling)) }, set: { dragging = $0 }),
                       in: 0 ... Double(max(ceiling, 1)), step: 1) { editing in
                    if !editing, let value = dragging {
                        session.send(zone.volume + hex2(Int(value)))
                        dragging = nil
                    }
                }
                step("Louder", "plus", "UP")
            }
        }
        .card()
        .animation(.snappy, value: level)
    }

    private func step(_ label: String, _ symbol: String, _ parameter: String) -> some View {
        Button(label, systemImage: symbol) { session.send(zone.volume + parameter) }
            .labelStyle(.iconOnly)
            .font(.body.weight(.semibold))
            .frame(width: 44, height: 44)
            .background(.fill.tertiary, in: .circle)
            .foregroundStyle(.primary)
    }
}

/// Horizontal row of input chips; the current one is filled.
struct InputStrip: View {
    let zone: Zone
    @Environment(ReceiverSession.self) private var session

    private var current: String? { session.values[zone.input] }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Input").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                Spacer()
                // An input the app has no chip for (e.g. a renamed or extra one) still gets named.
                if let current, InputSource(rawValue: current) == nil, let label = Catalog.label(code: "SLI", param: current) {
                    Text(label).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 4)
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(InputSource.allCases, id: \.self) { chip($0) }
                    }
                }
                .scrollIndicators(.hidden)
                .onChange(of: current, initial: true) {
                    if let current { withAnimation { proxy.scrollTo(current, anchor: .center) } }
                }
            }
        }
    }

    private func chip(_ input: InputSource) -> some View {
        let selected = input.rawValue == current
        return Button { session.send(zone.input + input.rawValue) } label: {
            Label(input.displayName, systemImage: input.symbol)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(selected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)),
                            in: .capsule)
                .foregroundStyle(selected ? Color.white : .primary)
        }
        .buttonStyle(.plain)
        .id(input.rawValue)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Compact card for Zone 2 / Zone 3: name, state, power and volume.
struct ZoneTile: View {
    let zone: Zone
    @Environment(ReceiverSession.self) private var session
    @AppStorage("volumeCeiling", store: UserDefaults(suiteName: appGroupID)) private var ceiling = 50
    @State private var dragging: Double?

    private var title: String { zone == .zone2 ? "Zone 2" : "Zone 3" }
    private var on: Bool { session.values[zone.power] == "01" }
    private var level: Int { session.int(zone.volume) ?? 0 }
    private var input: String? {
        session.values[zone.input].flatMap { InputSource(rawValue: $0)?.displayName ?? Catalog.label(code: "SLI", param: $0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(on ? [input, "\(Int(dragging ?? Double(level)))"].compactMap(\.self).joined(separator: " · ") : "Off")
                        .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                }
                Spacer()
                Toggle(title, isOn: Binding(get: { on }, set: { session.send(zone.power + ($0 ? "01" : "00")) }))
                    .labelsHidden()
            }
            if on {
                Slider(value: Binding(get: { dragging ?? Double(min(level, ceiling)) }, set: { dragging = $0 }),
                       in: 0 ... Double(max(ceiling, 1)), step: 1) { editing in
                    if !editing, let value = dragging {
                        session.send(zone.volume + hex2(Int(value)))
                        dragging = nil
                    }
                }
                .accessibilityLabel("\(title) volume")
            }
        }
        .card()
        .animation(.snappy, value: on)
    }
}

/// Listening mode, display brightness and sleep timer as three menu rows.
struct SoundCard: View {
    @Environment(ReceiverSession.self) private var session

    var body: some View {
        VStack(spacing: 0) {
            row("Listening mode", "waveform") {
                Picker("Listening mode", selection: Binding(
                    get: { session.values["LMD"].flatMap(ListeningMode.init(rawValue:)) },
                    set: { if let mode = $0 { session.send("LMD" + mode.rawValue) } })) {
                    Text("Other").tag(ListeningMode?.none)
                    ForEach(ListeningMode.allCases, id: \.self) { Text($0.displayName).tag(Optional($0)) }
                }
            }
            Divider().padding(.leading, 36)
            row("Display", "sun.max") {
                Picker("Display", selection: Binding(
                    get: { session.values["DIM"].flatMap(DimmerLevel.init(rawValue:)) },
                    set: { if let level = $0 { session.send("DIM" + level.rawValue) } })) {
                    Text("Other").tag(DimmerLevel?.none)
                    ForEach(DimmerLevel.allCases, id: \.self) { Text($0.displayName).tag(Optional($0)) }
                }
            }
            Divider().padding(.leading, 36)
            row("Sleep", "moon.zzz") {
                Picker("Sleep", selection: Binding(get: { sleepMinutes }, set: setSleep)) {
                    ForEach([0, 15, 30, 45, 60, 75, 90], id: \.self) { Text($0 == 0 ? "Off" : "\($0) min").tag($0) }
                    if sleepMinutes % 15 != 0 { Text("\(sleepMinutes) min").tag(sleepMinutes) }
                }
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .card(padding: 8)
    }

    private func row(_ title: String, _ symbol: String, @ViewBuilder control: () -> some View) -> some View {
        HStack {
            Label(title, systemImage: symbol)
            Spacer()
            control()
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 48)
    }

    private var sleepMinutes: Int { session.int("SLP") ?? 0 }

    private func setSleep(_ minutes: Int) {
        session.send("SLP" + (minutes == 0 ? "OFF" : hex2(minutes)))
    }
}

extension View {
    /// The one card style: grouped-background surface, radius 20.
    func card(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 20))
    }
}

extension InputSource {
    var symbol: String {
        switch self {
        case .cblSat: "tv.and.mediabox"
        case .game: "gamecontroller"
        case .aux: "cable.connector"
        case .pc: "desktopcomputer"
        case .bdDvd: "opticaldiscdrive"
        case .streamBox: "play.tv"
        case .tv: "tv"
        case .phono: "record.circle"
        case .cd: "opticaldisc"
        case .fm, .am, .tuner: "radio"
        case .usb: "externaldrive"
        case .network: "network"
        case .airplay: "airplay.audio"
        case .bluetooth: "wave.3.right"
        }
    }
}

extension AppEnum {
    /// Plain-text name from the same table Shortcuts uses.
    var displayName: String {
        Self.caseDisplayRepresentations[self].map { String(localized: $0.title) } ?? "\(self)"
    }
}
