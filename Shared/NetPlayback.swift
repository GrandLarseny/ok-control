import Foundation

// Parsers for the network/USB commands (NJA, NLT, NST, NTM). Formats are from the protocol table's descriptions;
// none of this has been checked against an RZ630.

extension Data {
    /// Decodes a string of hex digit pairs; nil if it isn't valid hex.
    init?(hexString: String) {
        guard hexString.count.isMultiple(of: 2) else { return nil }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(hexString.count / 2)
        var index = hexString.startIndex
        while index < hexString.endIndex {
            let next = hexString.index(index, offsetBy: 2)
            guard let byte = UInt8(hexString[index ..< next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        self.init(bytes)
    }
}

/// Reassembles album art sent as `NJA<type><packet><hex data>` messages:
/// type 0 BMP, 1 JPEG, 2 URL, n none; packet 0 start, 1 next, 2 end, - unused.
struct AlbumArtAssembler {
    enum Art: Equatable {
        case image(Data)
        case url(URL)
        case cleared  // the receiver says there is no art
    }

    private var hex = ""

    /// `parameter` is the message after "NJA". Returns the art once the last packet arrives.
    mutating func feed(_ parameter: String) -> Art? {
        guard parameter.count >= 2 else { return nil }
        let type = parameter[parameter.startIndex]
        let packet = parameter[parameter.index(after: parameter.startIndex)]
        if type == "n" { hex = ""; return .cleared }
        guard type == "0" || type == "1" || type == "2" else { return nil }
        if packet == "0" || packet == "-" { hex = "" }
        hex += parameter.dropFirst(2)
        guard packet == "2" || packet == "-" else { return nil }
        defer { hex = "" }
        guard let data = Data(hexString: hex) else { return nil }
        if type == "2" {
            return String(data: data, encoding: .utf8).flatMap(URL.init(string:)).map(Art.url)
        }
        return .image(data)
    }
}

/// `NLT` list title info: `{xx}u y cccc iiii ll ..(reserved/flags/icons).. ss <title>`; the title starts at offset 22.
struct ListTitle: Equatable {
    var service: String
    var layer: Int
    var cursor: Int
    var itemCount: Int
    var title: String

    init?(_ parameter: String) {
        let chars = Array(parameter)
        guard chars.count >= 22, let layer = Int(String(chars[3])),
              let cursor = Int(String(chars[4 ..< 8]), radix: 16), let count = Int(String(chars[8 ..< 12]), radix: 16)
        else { return nil }
        service = String(chars[0 ..< 2])
        self.layer = layer
        self.cursor = cursor
        itemCount = count
        title = String(chars[22...])
    }
}

/// Playback state from `NST`: three letters play/repeat/shuffle.
struct PlayStatus: Equatable {
    var playing: String
    var repeatMode: String
    var shuffle: String

    init?(_ parameter: String) {
        let chars = Array(parameter)
        guard chars.count == 3 else { return nil }
        playing = ["S": "Stopped", "P": "Playing", "p": "Paused", "F": "Fast forward", "R": "Rewind", "E": "End"][String(chars[0])] ?? "—"
        repeatMode = ["-": "Off", "R": "All", "F": "Folder", "1": "One"][String(chars[1])] ?? "—"
        shuffle = ["-": "Off", "S": "All", "A": "Album", "F": "Folder"][String(chars[2])] ?? "—"
    }
}

/// Services selectable with `NSV<ss>0` (no account). Whether the RZ630 offers each one is unconfirmed.
enum NetService {
    static let list: [(name: String, code: String)] = [
        ("Spotify", "0A"), ("TuneIn Radio", "0E"), ("AirPlay", "18"), ("TIDAL", "19"), ("Deezer", "12"),
        ("iHeartRadio", "13"), ("Music Server (DLNA)", "00"), ("Favorites", "01"), ("USB (front)", "F0"), ("USB (rear)", "F1"),
    ]
}
