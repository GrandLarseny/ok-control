import Foundation
import Observation
import SwiftUI
import WidgetKit

/// The app's live link to the receiver: one connection held while the app is in the foreground.
/// The receiver pushes every state change, so `values` stays current without polling.
@MainActor @Observable
final class ReceiverSession {
    enum State: Equatable {
        case idle, connecting, connected
        case failed(String)
    }

    fileprivate(set) var state: State = .idle
    /// Latest parameter per command code, e.g. "MVL" -> "28". Zone/dock codes share the same dictionary.
    fileprivate(set) var values: [String: String] = [:]
    /// Codes the receiver answered with N/A.
    fileprivate(set) var unsupported: Set<String> = []
    /// Traffic log for the console, newest last.
    fileprivate(set) var log: [String] = []
    fileprivate(set) var lastError: String?

    private var connection: OnkyoConnection?
    private var listener: Task<Void, Never>?
    private var outbox: [String] = []
    private var draining = false
    /// A pretend receiver for App Review and for trying the app without one nearby.
    fileprivate(set) var isDemo = false
    /// Screenshot demo: no banner, and the values reach the widgets' shared status.
    fileprivate(set) var isScreenshotDemo = false

    static let coreCodes = ["PWR", "MVL", "AMT", "SLI", "LMD", "SLP", "DIM", "ZPW", "ZVL", "ZMT", "SLZ", "PW3", "VL3", "MT3", "SL3"]

    // MARK: Connection

    func connect() async {
        guard state != .connecting, state != .connected else { return }
        state = .connecting
        do {
            let connection = try await ReceiverService.withReceiver { info in
                let connection = OnkyoConnection(host: info.host, port: info.port)
                try await connection.open()
                return connection
            }
            self.connection = connection
            state = .connected
            listener = Task { [weak self] in
                for await message in connection.messages { self?.handle(message) }
                self?.connectionEnded(connection)
            }
            query(Self.coreCodes)
        } catch {
            state = .failed(Self.describe(error))
        }
    }

    func disconnect() {
        listener?.cancel()
        connection?.close()
        connection = nil
        outbox.removeAll()
        state = .idle
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func connectionEnded(_ ended: OnkyoConnection) {
        guard connection === ended else { return }
        connection = nil
        state = .failed("The receiver closed the connection.")
    }

    static func describe(_ error: Error) -> String {
        (error as? OnkyoError).map { String(localized: $0.localizedStringResource) } ?? error.localizedDescription
    }

    // MARK: Receiving

    fileprivate func handle(_ message: String) {
        log.append("← " + message)
        if log.count > 300 { log.removeFirst(log.count - 300) }
        let code = ISCP.code(of: message)
        let parameter = String(message.dropFirst(3))
        if parameter == "N/A" {
            unsupported.insert(code)
            return
        }
        unsupported.remove(code)
        switch code {
        case "NJA": handleArt(parameter); return
        case "NLS": handleList(parameter); return
        default: break
        }
        values[code] = parameter
        guard !isDemo || isScreenshotDemo else { return }  // a demo must not overwrite the real receiver's status
        var status = ReceiverStore.status
        status.apply(message)
        if status != ReceiverStore.status { ReceiverStore.status = status }
    }

    // MARK: Album art and network lists

    fileprivate(set) var artImage: Data?
    fileprivate(set) var artURL: URL?
    /// Visible lines of the receiver's network list (0-9), and where its cursor is.
    private(set) var listLines: [Int: String] = [:]
    private(set) var listCursor: Int?
    private var artAssembler = AlbumArtAssembler()
    private var unicodeLines: Set<Int> = []

    private func handleArt(_ parameter: String) {
        switch artAssembler.feed(parameter) {
        case .image(let data): artImage = data; artURL = nil
        case .url(let url): artURL = url; artImage = nil
        case .cleared: artImage = nil; artURL = nil
        case nil: break
        }
    }

    /// `NLS<t><l><p><text>`: t = A (ASCII line), U (Unicode line), C (cursor); l = line 0-9 (or "-").
    private func handleList(_ parameter: String) {
        let chars = Array(parameter)
        guard chars.count >= 2 else { return }
        let line = Int(String(chars[1]))
        switch chars[0] {
        case "A", "U":
            guard let line else { return }
            let text = String(chars.dropFirst(3))
            if chars[0] == "U" { unicodeLines.insert(line); listLines[line] = text }
            else if !unicodeLines.contains(line) { listLines[line] = text }
        case "C":
            listCursor = line
            if chars.count >= 3, chars[2] == "P" { listLines = [:]; unicodeLines = [] }  // new page
        default: break
        }
    }

    // MARK: Sending (paced; the receiver wants ~50 ms between commands)

    func send(_ command: String) {
        log.append("→ " + command)
        if isDemo { return simulate(command) }
        outbox.append(command)
        guard !draining else { return }
        draining = true
        Task {
            while !outbox.isEmpty {
                let next = outbox.removeFirst()
                do {
                    guard let connection else { throw OnkyoError.closed }
                    try connection.send(next)
                    lastError = nil
                } catch {
                    lastError = Self.describe(error)
                }
                try? await Task.sleep(for: ISCP.commandSpacing)
            }
            draining = false
        }
    }

    func query(_ codes: [String]) { codes.forEach { send($0 + "QSTN") } }

    // MARK: Convenience

    func int(_ code: String) -> Int? { values[code].flatMap { Int($0, radix: 16) } }
}

// MARK: Demo

extension ReceiverSession {
    static let demoModel = "TX-RZ630"

    /// Fills the session with a playing receiver. Nothing touches the network or the saved receiver, so widgets,
    /// controls and Siri keep using the real one. `forScreenshots` hides the banner and feeds the widgets.
    /// ponytail: canned messages go through the real parser, so the screens are what a live receiver would produce.
    func startDemo(forScreenshots: Bool = false) {
        disconnect()
        isDemo = true
        isScreenshotDemo = forScreenshots
        state = .connected
        lastError = nil
        ["PWR01", "MVL26", "AMT00", "SLI2B", "LMD80", "DIM00", "SLP00",
         "ZPW01", "ZVL1C", "ZMT00", "SLZ2B", "PW300",
         "NTIMidnight Drive", "NATThe Night Owls", "NALCity Lights", "NTM02:14/04:31", "NSTP--"].forEach(handle)
        let art = ImageRenderer(content: LinearGradient(colors: [.indigo, .pink, .orange], startPoint: .topLeading, endPoint: .bottomTrailing)
            .frame(width: 600, height: 600)
            .overlay { Image(systemName: "moon.stars.fill").font(.system(size: 220)).foregroundStyle(.white.opacity(0.85)) })
        artImage = art.uiImage?.pngData()
    }

    func endDemo() {
        isDemo = false
        isScreenshotDemo = false
        values = [:]
        unsupported = []
        log = []
        artImage = nil
        artURL = nil
        state = .idle
    }

    /// Plays the receiver's part: echoes each setting back, so the controls respond as they would on a real one.
    fileprivate func simulate(_ command: String) {
        let code = String(command.prefix(3)), parameter = String(command.dropFirst(3))
        switch (code, parameter) {
        case (_, "QSTN"), ("NSV", _), ("NPR", _), ("NLS", _), ("NJA", _): return
        case ("NTC", "PAUSE"): handle("NSTp--")
        case ("NTC", "PLAY"): handle("NSTP--")
        case ("NTC", _): return
        case (_, "UP"), (_, "DOWN"):
            if let level = int(code) { handle(code + hex2(max(0, level + (parameter == "UP" ? 1 : -1)))) }
        default: handle(command)
        }
    }
}
