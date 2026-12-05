import SwiftUI

/// Network/USB/AirPlay playback: now playing, transport keys, service selection and the receiver's list browser.
struct PlayingView: View {
    @Environment(ReceiverSession.self) private var session
    @State private var preset = 1

    private var title: String { first("NTI", "ATI") }
    private var artist: String { first("NAT", "AAT") }
    private var album: String { first("NAL", "AAL") }
    private var time: String { first("NTM", "ATM") }
    private var status: PlayStatus? { session.values["NST"].flatMap(PlayStatus.init) ?? session.values["AST"].flatMap(PlayStatus.init) }

    private func first(_ codes: String...) -> String {
        codes.compactMap { session.values[$0] }.first { !$0.isEmpty } ?? ""
    }

    var body: some View {
        NavigationStack {
            Form {
                ConnectionBanner()
                Section("Now playing") {
                    art
                    Text(title.isEmpty ? "Nothing playing" : title).font(.headline)
                    if !artist.isEmpty { Text(artist) }
                    if !album.isEmpty { Text(album).foregroundStyle(.secondary) }
                    HStack {
                        if let status { Text(status.playing) }
                        Spacer()
                        if !time.isEmpty { Text(time).monospacedDigit() }
                    }
                    .font(.footnote).foregroundStyle(.secondary)
                    transport
                }
                Section("Source") {
                    Menu("Select service", systemImage: "music.note.list") {
                        ForEach(NetService.list, id: \.code) { service in
                            Button(service.name) { session.send("NSV" + service.code + "0") }
                        }
                    }
                    Stepper("Preset \(preset)", value: $preset, in: 1 ... 40)
                    Button("Recall internet radio preset \(preset)") { session.send("NPR" + hex2(preset)) }
                    NavigationLink("Browse receiver list") { BrowseView() }
                }
            }
            .navigationTitle("Playing")
            .task(id: session.state) {
                guard session.state == .connected else { return }
                session.query(["NTI", "NAT", "NAL", "NTM", "NST", "ATI", "AAT", "AAL", "ATM", "AST"])
                session.send("NJAENA")  // ask for album art pushes
                session.send("NJAREQ")
            }
        }
    }

    @ViewBuilder private var art: some View {
        if let data = session.artImage, let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 220).frame(maxWidth: .infinity)
        } else if let url = session.artURL {
            AsyncImage(url: url) { $0.resizable().scaledToFit() } placeholder: { ProgressView() }
                .frame(maxHeight: 220).frame(maxWidth: .infinity)
        }
    }

    private var transport: some View {
        HStack(spacing: 20) {
            key("backward.fill", "Previous", "TRDN")
            key("play.fill", "Play", "PLAY")
            key("pause.fill", "Pause", "PAUSE")
            key("stop.fill", "Stop", "STOP")
            key("forward.fill", "Next", "TRUP")
        }
        .frame(maxWidth: .infinity)
        .buttonStyle(.borderless)
    }

    private func key(_ symbol: String, _ label: String, _ code: String) -> some View {
        Button(label, systemImage: symbol) { session.send("NTC" + code) }
            .labelStyle(.iconOnly).font(.title2)
    }
}

/// The receiver's own on-screen list (10 lines at a time), driven with cursor keys.
struct BrowseView: View {
    @Environment(ReceiverSession.self) private var session

    var body: some View {
        List {
            Section {
                ForEach(0 ..< 10, id: \.self) { line in
                    if let text = session.listLines[line], !text.isEmpty {
                        Button { session.send("NLSL\(line)") } label: {
                            HStack {
                                Image(systemName: session.listCursor == line ? "chevron.right.circle.fill" : "circle")
                                    .foregroundStyle(session.listCursor == line ? Color.accentColor : .secondary)
                                Text(text)
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                }
                if session.listLines.isEmpty {
                    Text("Nothing listed. Switch to a network source, then tap Top.").foregroundStyle(.secondary)
                }
            } footer: {
                Text("Mirrors the receiver's on-screen list. Tap a line to open it.")
            }
            Section {
                HStack {
                    key("arrow.uturn.backward", "Back", "RETURN")
                    key("house", "Top", "TOP")
                    key("chevron.up", "Up", "UP")
                    key("chevron.down", "Down", "DOWN")
                    key("checkmark", "Select", "SELECT")
                }
                .frame(maxWidth: .infinity)
                .buttonStyle(.borderless)
            }
        }
        .navigationTitle("Browse")
        .task(id: session.state) {
            guard session.state == .connected else { return }
            session.send("NLTQSTN")
        }
    }

    private func key(_ symbol: String, _ label: String, _ code: String) -> some View {
        Button(label, systemImage: symbol) { session.send("NTC" + code) }
            .labelStyle(.iconOnly).font(.title2).frame(maxWidth: .infinity)
    }
}
