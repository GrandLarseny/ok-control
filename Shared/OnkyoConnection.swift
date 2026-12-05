import Foundation
import Network

enum OnkyoError: Error, CustomLocalizedStringResourceConvertible {
    case timeout
    case localNetworkDenied
    case closed
    case blocked(String)
    case noReceiver

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .timeout: "The receiver didn't respond. Is it on, and are you on the same Wi-Fi?"
        case .localNetworkDenied: "Allow Local Network access for OK Control in Settings, or open the app once."
        case .closed: "The connection to the receiver closed."
        case .blocked(let code): "The \(code) command is blocked for safety."
        case .noReceiver: "No receiver saved yet. Open OK Control and scan for it."
        }
    }
}

/// Fires once; guards continuations that several callbacks race to resume.
private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var fired = false
    func fire() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if fired { return false }
        fired = true
        return true
    }
}

/// One TCP eISCP session. Received messages arrive on `messages` (ends when the connection closes).
final class OnkyoConnection: @unchecked Sendable {
    let host: String
    let messages: AsyncStream<String>
    private let continuation: AsyncStream<String>.Continuation
    private let connection: NWConnection
    private let queue = DispatchQueue(label: "onkyo.connection")
    private var decoder = ISCPDecoder()  // touched only from receive callbacks (serial queue)
    private var denied = false           // touched only on `queue`

    init(host: String, port: UInt16 = ISCP.port) {
        self.host = host
        connection = NWConnection(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port) ?? 60128, using: .tcp)
        (messages, continuation) = AsyncStream.makeStream(of: String.self)
    }

    deinit { connection.cancel() }

    /// With Local Network permission undetermined/denied the connection sits in `.waiting`;
    /// we surface that as `.localNetworkDenied` once the timeout expires (TN3179).
    func open(timeout: Duration = .seconds(3)) async throws {
        let once = Once()
        let seconds = Double(timeout.components.seconds) + Double(timeout.components.attoseconds) / 1e18
        try await withCheckedThrowingContinuation { (resume: CheckedContinuation<Void, Error>) in
            connection.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    if once.fire() { resume.resume(); self.receive() }
                case .waiting:
                    if self.connection.currentPath?.unsatisfiedReason == .localNetworkDenied { self.denied = true }
                case .failed(let error):
                    if once.fire() { resume.resume(throwing: error) }
                    self.continuation.finish()
                case .cancelled:
                    if once.fire() { resume.resume(throwing: OnkyoError.closed) }
                    self.continuation.finish()
                default: break
                }
            }
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + seconds) { [weak self] in
                guard let self, once.fire() else { return }
                resume.resume(throwing: self.denied ? OnkyoError.localNetworkDenied : OnkyoError.timeout)
                self.connection.cancel()
            }
        }
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data { for message in self.decoder.feed(data) { self.continuation.yield(message) } }
            if error != nil || isComplete {
                self.continuation.finish()
                self.connection.cancel()
            } else {
                self.receive()
            }
        }
    }

    func send(_ command: String) throws {
        if ISCP.blocked.contains(ISCP.code(of: command)) { throw OnkyoError.blocked(ISCP.code(of: command)) }
        connection.send(content: ISCP.frame(command), completion: .contentProcessed { _ in })
    }

    /// Sends several commands with the receiver's required spacing.
    func send(_ commands: [String]) async throws {
        for (index, command) in commands.enumerated() {
            if index > 0 { try await Task.sleep(for: ISCP.commandSpacing) }
            try send(command)
        }
    }

    func close() {
        connection.cancel()
        continuation.finish()
    }
}

enum OnkyoClient {
    /// One-shot: connect, send `commands`, return the first message starting with `prefix`
    /// (re-querying `<prefix>QSTN` after 1 s if nothing arrives; giving up after 2.5 s).
    /// Returns nil when the receiver accepted the commands but never reported state.
    static func exchange(host: String, port: UInt16 = ISCP.port, send commands: [String], awaiting prefix: String,
                         connectTimeout: Duration = .seconds(3)) async throws -> String? {
        let connection = OnkyoConnection(host: host, port: port)
        try await connection.open(timeout: connectTimeout)
        defer { connection.close() }
        try await connection.send(commands)
        let requery = Task {
            try await Task.sleep(for: .seconds(1))
            try connection.send(prefix + "QSTN")
            try await Task.sleep(for: .milliseconds(1500))
            connection.close()  // ends the stream below
        }
        defer { requery.cancel() }
        // The echo of our own query is also "<prefix>...", which is exactly what we want.
        for await message in connection.messages where message.hasPrefix(prefix) && !message.hasSuffix("N/A") {
            return message
        }
        return nil
    }

    /// One-shot: send `commands`, then gather every message received for `duration`.
    static func collect(host: String, port: UInt16 = ISCP.port, send commands: [String],
                        for duration: Duration = .milliseconds(1200)) async throws -> [String] {
        let connection = OnkyoConnection(host: host, port: port)
        try await connection.open()
        defer { connection.close() }
        try await connection.send(commands)
        let stop = Task {
            try await Task.sleep(for: duration)
            connection.close()
        }
        defer { stop.cancel() }
        var received: [String] = []
        for await message in connection.messages { received.append(message) }
        return received
    }
}
