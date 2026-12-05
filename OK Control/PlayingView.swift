import SwiftUI

/// Shared reading of the network/USB/AirPlay now-playing values.
private struct NowPlaying {
    let values: [String: String]

    var title: String { first("NTI", "ATI") }
    var artist: String { first("NAT", "AAT") }
    var album: String { first("NAL", "AAL") }
    var time: String { first("NTM", "ATM") }
    var status: PlayStatus? { values["NST"].flatMap(PlayStatus.init) ?? values["AST"].flatMap(PlayStatus.init) }
    var isPlaying: Bool { status?.playing == "Playing" }

    private func first(_ codes: String...) -> String {
        codes.compactMap { values[$0] }.first { !$0.isEmpty } ?? ""
    }
}

private let playbackInputs = Set([InputSource.network, .usb, .airplay, .bluetooth].map(\.rawValue))

/// Mini player on the home screen; shown only when a playback source is active. Tap opens the full player.
struct NowPlayingCard: View {
    @Environment(ReceiverSession.self) private var session
    @State private var showingPlayer = false

    private var playing: NowPlaying { NowPlaying(values: session.values) }
    private var visible: Bool {
        !playing.title.isEmpty || session.values[Zone.main.input].map(playbackInputs.contains) == true
    }

    var body: some View {
        Group {
            if visible {
                HStack(spacing: 12) {
                    Button { showingPlayer = true } label: {
                        HStack(spacing: 12) {
                            AlbumArt(size: 56, radius: 10)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(playing.title.isEmpty ? "Nothing playing" : playing.title)
                                    .font(.headline).lineLimit(1)
                                Text(playing.artist.isEmpty ? "Choose a service" : playing.artist)
                                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    Transport(compact: true)
                }
                .card(padding: 12)
                .sheet(isPresented: $showingPlayer) { PlayerSheet() }
            }
        }
        .task(id: session.state) {
            guard session.state == .connected else { return }
            session.query(["NTI", "NAT", "NAL", "NTM", "NST", "ATI", "AAT", "AAL", "ATM", "AST"])
            session.send("NJAENA")  // ask for album art pushes
            session.send("NJAREQ")
        }
    }
}

/// Full player: large art, track info, transport, then service, preset and browse.
struct PlayerSheet: View {
    @Environment(ReceiverSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var preset = 1

    private var playing: NowPlaying { NowPlaying(values: session.values) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    AlbumArt(size: nil, radius: 20)
                        .shadow(color: .black.opacity(0.15), radius: 20, y: 10)
                        .padding(.horizontal, 24)
                    VStack(spacing: 4) {
                        Text(playing.title.isEmpty ? "Nothing playing" : playing.title)
                            .font(.title2.weight(.semibold))
                        if !playing.artist.isEmpty { Text(playing.artist).font(.title3).foregroundStyle(.secondary) }
                        if !playing.album.isEmpty { Text(playing.album).font(.subheadline).foregroundStyle(.tertiary) }
                        if !playing.time.isEmpty {
                            Text(playing.time).font(.footnote).monospacedDigit().foregroundStyle(.secondary).padding(.top, 4)
                        }
                    }
                    .multilineTextAlignment(.center)
                    Transport(compact: false)
                    VStack(spacing: 0) {
                        HStack {
                            Label("Service", systemImage: "music.note.list")
                            Spacer()
                            Menu("Choose") {
                                ForEach(NetService.list, id: \.code) { service in
                                    Button(service.name) { session.send("NSV" + service.code + "0") }
                                }
                            }
                        }
                        .frame(minHeight: 48)
                        Divider()
                        HStack {
                            Label("Radio preset", systemImage: "antenna.radiowaves.left.and.right")
                            Spacer()
                            Stepper("\(preset)", value: $preset, in: 1 ... 40).fixedSize().monospacedDigit()
                            Button("Play preset \(preset)", systemImage: "play.fill") { session.send("NPR" + hex2(preset)) }
                                .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
                        }
                        .frame(minHeight: 48)
                        Divider()
                        NavigationLink { BrowseView() } label: {
                            HStack {
                                Label("Browse receiver list", systemImage: "list.bullet")
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                            .frame(minHeight: 48)
                        }
                        .foregroundStyle(.primary)
                    }
                    .padding(.horizontal, 16)
                    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 20))
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}

/// Previous / play-pause / next. Play and pause share one button, picked from the reported status.
private struct Transport: View {
    let compact: Bool
    @Environment(ReceiverSession.self) private var session

    var body: some View {
        let playing = NowPlaying(values: session.values).isPlaying
        HStack(spacing: compact ? 4 : 40) {
            if !compact { key("Previous", "backward.fill", "TRDN") }
            key(playing ? "Pause" : "Play", playing ? "pause.fill" : "play.fill", playing ? "PAUSE" : "PLAY", primary: true)
            key("Next", "forward.fill", "TRUP")
        }
        .buttonStyle(.plain)
    }

    private func key(_ label: String, _ symbol: String, _ code: String, primary: Bool = false) -> some View {
        Button(label, systemImage: symbol) { session.send("NTC" + code) }
            .labelStyle(.iconOnly)
            .font(compact ? .title3 : primary ? .system(size: 44) : .title)
            .frame(minWidth: 44, minHeight: 44)
            .contentTransition(.symbolEffect(.replace))
    }
}

/// Square album art with a quiet placeholder.
private struct AlbumArt: View {
    let size: CGFloat?
    let radius: CGFloat
    @Environment(ReceiverSession.self) private var session

    var body: some View {
        Color(.tertiarySystemFill)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let data = session.artImage, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if let url = session.artURL {
                    AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { ProgressView() }
                } else {
                    Image(systemName: "music.note").font(size.map { .system(size: $0 * 0.4) } ?? .system(size: 64))
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(width: size, height: size)
            .clipShape(.rect(cornerRadius: radius))
            .accessibilityHidden(true)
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
                                Text(text)
                                Spacer()
                                if session.listCursor == line {
                                    Image(systemName: "chevron.right").foregroundStyle(Color.accentColor)
                                }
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
        }
        .navigationTitle("Browse")
        .toolbar {
            ToolbarItemGroup(placement: .bottomBar) {
                key("arrow.uturn.backward", "Back", "RETURN")
                key("house", "Top", "TOP")
                Spacer()
                key("chevron.up", "Up", "UP")
                key("chevron.down", "Down", "DOWN")
                key("checkmark", "Select", "SELECT")
            }
        }
        .task(id: session.state) {
            guard session.state == .connected else { return }
            session.send("NLTQSTN")
        }
    }

    private func key(_ symbol: String, _ label: String, _ code: String) -> some View {
        Button(label, systemImage: symbol) { session.send("NTC" + code) }
    }
}
