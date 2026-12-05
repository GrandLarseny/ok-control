import Foundation

/// eISCP: Onkyo's ISCP serial protocol over TCP/UDP, port 60128.
/// Packet = 16-byte big-endian header ("ISCP", header size 16, data size, version 1, 3 reserved) + ISCP message.
/// Framing follows miracle2k/onkyo-eiscp (core.py); not verified against an RZ630.
enum ISCP {
    static let port: UInt16 = 60128

    /// Commands we refuse to send: firmware update, factory reset, setup-memory write.
    static let blocked: Set<String> = ["UPD", "RST", "MEM"]

    /// Receivers want ~50 ms between commands (from Onkyo's spec as remembered by other clients; inferred).
    static let commandSpacing: Duration = .milliseconds(60)

    static func packet(body: String) -> Data {
        let payload = Data(body.utf8)
        var data = Data("ISCP".utf8)
        data.append(be32(16))
        data.append(be32(UInt32(payload.count)))
        data.append(contentsOf: [0x01, 0, 0, 0])
        data.append(payload)
        return data
    }

    /// `command` is the 3-letter code plus parameter, e.g. "MVLUP". Sent to the receiver as `!1MVLUP\r`.
    static func frame(_ command: String) -> Data { packet(body: "!1" + command + "\r") }

    /// Discovery probe; the library sends it bare, without "!1" or CR.
    static let discoveryProbe = packet(body: "!xECNQSTN")

    static func code(of command: String) -> String { String(command.prefix(3)) }

    static func be32(_ value: UInt32) -> Data {
        Data([UInt8(value >> 24 & 0xFF), UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)])
    }

    /// Parses an "ECN" reply payload: `ECN<model>/<port>/<area>/<identifier>`.
    static func parseECN(_ payload: String, host: String) -> ReceiverInfo? {
        guard payload.hasPrefix("ECN") else { return nil }
        let parts = payload.dropFirst(3).split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 2, let port = UInt16(parts[1]) else { return nil }
        let identifier = parts.count >= 4 ? parts[3].trimmingCharacters(in: .whitespaces) : ""
        return ReceiverInfo(host: host, port: port, model: parts[0], identifier: identifier.isEmpty ? nil : identifier)
    }
}

/// Reassembles eISCP packets from a byte stream and returns each message payload
/// without the "!<category>" prefix and the 0x1A/CR/LF terminator (e.g. "MVL28").
struct ISCPDecoder {
    private var buffer = Data()

    mutating func feed(_ data: Data) -> [String] {
        buffer.append(data)
        var messages: [String] = []
        while buffer.count >= 16 {
            let base = buffer.startIndex
            guard buffer[base ..< base + 4] == Data("ISCP".utf8) else {
                buffer.removeAll()  // lost sync; drop everything rather than guess
                break
            }
            let headerSize = Int(readBE32(at: base + 4))
            let dataSize = Int(readBE32(at: base + 8))
            guard headerSize >= 16, dataSize < 1 << 20 else {
                buffer.removeAll()
                break
            }
            let total = headerSize + dataSize
            guard buffer.count >= total else { break }
            let body = buffer[base + headerSize ..< base + total]
            buffer = Data(buffer[(base + total)...])
            if let message = Self.parse(body) { messages.append(message) }
        }
        return messages
    }

    static func parse(_ body: Data) -> String? {
        // Trim bytes, not Characters: Swift fuses "\r\n" into one Character, so a bare CR or LF would slip through.
        var end = body.endIndex
        while end > body.startIndex, [0x0D, 0x0A, 0x1A].contains(body[end - 1]) { end -= 1 }
        let text = String(decoding: body[body.startIndex ..< end], as: UTF8.self)
        guard text.hasPrefix("!"), text.count >= 2 else { return nil }
        return String(text.dropFirst(2))
    }

    private func readBE32(at index: Int) -> UInt32 {
        (0 ..< 4).reduce(0) { $0 << 8 | UInt32(buffer[index + $1]) }
    }
}

struct ReceiverInfo: Codable, Equatable, Sendable {
    var host: String
    var port: UInt16 = ISCP.port
    var model: String?
    var identifier: String?
}
