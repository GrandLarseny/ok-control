import AppIntents
import Foundation

// AppEnum raw values are persisted by Shortcuts: only append, never renumber.

extension Zone: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Zone"
    static let caseDisplayRepresentations: [Zone: DisplayRepresentation] = [
        .main: "Main", .zone2: "Zone 2", .zone3: "Zone 3",
    ]
}

enum StepDirection: String, AppEnum {
    case up, down
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Direction"
    static let caseDisplayRepresentations: [StepDirection: DisplayRepresentation] = [.up: "Up", .down: "Down"]
}

enum SwitchAction: String, AppEnum {
    case toggle, on, off
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Action"
    static let caseDisplayRepresentations: [SwitchAction: DisplayRepresentation] = [.toggle: "Toggle", .on: "On", .off: "Off"]
}

/// Common inputs; raw value = SLI parameter. Whether the RZ630 has each one is unconfirmed (see InputSource tests).
enum InputSource: String, AppEnum {
    case cblSat = "01", game = "02", aux = "03", pc = "05", bdDvd = "10", streamBox = "11", tv = "12"
    case phono = "22", cd = "23", fm = "24", am = "25", tuner = "26", usb = "29", network = "2B", airplay = "2D", bluetooth = "2E"
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Input"
    static let caseDisplayRepresentations: [InputSource: DisplayRepresentation] = [
        .cblSat: "CBL/SAT", .game: "Game", .aux: "AUX", .pc: "PC", .bdDvd: "BD/DVD", .streamBox: "Streaming Box", .tv: "TV",
        .phono: "Phono", .cd: "CD", .fm: "FM", .am: "AM", .tuner: "Tuner", .usb: "USB", .network: "Network",
        .airplay: "AirPlay", .bluetooth: "Bluetooth",
    ]
}

/// Common listening modes; raw value = LMD parameter.
enum ListeningMode: String, AppEnum {
    case stereo = "00", direct = "01", surround = "02", film = "03", thx = "04", action = "05", musical = "06"
    case allChStereo = "0C", theaterDimensional = "0D", mono = "0F", pureAudio = "11", fullMono = "13"
    case dolbyVirtual = "14", straightDecode = "40", dolbySurround = "80", dtsNeuralX = "82"
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Listening Mode"
    static let caseDisplayRepresentations: [ListeningMode: DisplayRepresentation] = [
        .stereo: "Stereo", .direct: "Direct", .surround: "Surround", .film: "Film", .thx: "THX", .action: "Action",
        .musical: "Musical", .allChStereo: "All Channel Stereo", .theaterDimensional: "Theater-Dimensional", .mono: "Mono",
        .pureAudio: "Pure Audio", .fullMono: "Full Mono", .dolbyVirtual: "Dolby Virtual", .straightDecode: "Straight Decode",
        .dolbySurround: "Dolby Surround / Atmos", .dtsNeuralX: "DTS:X / Neural:X",
    ]
}

enum DimmerLevel: String, AppEnum {
    case bright = "00", dim = "01", dark = "02", off = "03"
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Display Brightness"
    static let caseDisplayRepresentations: [DimmerLevel: DisplayRepresentation] = [
        .bright: "Bright", .dim: "Dim", .dark: "Dark", .off: "Display Off",
    ]
}

func hex2(_ value: Int) -> String { String(format: "%02X", value) }

// MARK: Volume

struct VolumeStepIntent: AppIntent {
    static let title: LocalizedStringResource = "Change Volume"
    static let description = IntentDescription("Steps the receiver volume up or down.")

    @Parameter(title: "Direction") var direction: StepDirection
    @Parameter(title: "Zone", default: .main) var zone: Zone
    @Parameter(title: "Steps", default: 1, inclusiveRange: (1, 10)) var steps: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Turn volume \(\.$direction) in \(\.$zone)") { \.$steps }
    }

    init() {}
    init(direction: StepDirection, zone: Zone = .main, steps: Int = 1) {
        self.direction = direction; self.zone = zone; self.steps = steps
    }

    func perform() async throws -> some IntentResult {
        let command = zone.volume + (direction == .up ? "UP" : "DOWN")
        try await ReceiverService.send(Array(repeating: command, count: steps), awaiting: zone.volume)
        return .result()
    }
}

struct SetVolumeIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Volume"
    static let description = IntentDescription("Sets an exact receiver volume level, capped at the ceiling you set in the app.")

    @Parameter(title: "Level", inclusiveRange: (0, 200)) var level: Int
    @Parameter(title: "Zone", default: .main) var zone: Zone

    static var parameterSummary: some ParameterSummary { Summary("Set volume to \(\.$level) in \(\.$zone)") }

    init() {}
    init(level: Int, zone: Zone = .main) { self.level = level; self.zone = zone }

    func perform() async throws -> some IntentResult {
        let capped = max(0, min(level, ReceiverStore.volumeCeiling))
        try await ReceiverService.send([zone.volume + hex2(capped)], awaiting: zone.volume)
        return .result()
    }
}

// MARK: Mute, power

struct MuteIntent: AppIntent {
    static let title: LocalizedStringResource = "Mute"
    static let description = IntentDescription("Mutes, unmutes or toggles mute.")

    @Parameter(title: "Action", default: .toggle) var action: SwitchAction
    @Parameter(title: "Zone", default: .main) var zone: Zone

    static var parameterSummary: some ParameterSummary { Summary("\(\.$action) mute in \(\.$zone)") }

    init() {}
    init(action: SwitchAction = .toggle, zone: Zone = .main) { self.action = action; self.zone = zone }

    func perform() async throws -> some IntentResult {
        let parameter = ["toggle": "TG", "on": "01", "off": "00"][action.rawValue] ?? "TG"
        try await ReceiverService.send([zone.mute + parameter], awaiting: zone.mute)
        return .result()
    }
}

struct PowerIntent: AppIntent {
    static let title: LocalizedStringResource = "Receiver Power"
    static let description = IntentDescription("Turns the receiver (or a zone) on or to standby. Turning on from standby needs Network Standby enabled on the receiver.")

    @Parameter(title: "Action", default: .toggle) var action: SwitchAction
    @Parameter(title: "Zone", default: .main) var zone: Zone

    static var parameterSummary: some ParameterSummary { Summary("\(\.$action) power in \(\.$zone)") }

    init() {}
    init(action: SwitchAction = .toggle, zone: Zone = .main) { self.action = action; self.zone = zone }

    func perform() async throws -> some IntentResult {
        var turnOn = action == .on
        if action == .toggle {
            // PWR has no toggle: ask, then send the opposite.
            let reply = try await ReceiverService.withReceiver {
                try await OnkyoClient.exchange(host: $0.host, port: $0.port, send: [zone.power + "QSTN"], awaiting: zone.power)
            }
            turnOn = reply?.hasSuffix("01") != true
        }
        try await ReceiverService.send([zone.power + (turnOn ? "01" : "00")], awaiting: zone.power)
        return .result()
    }
}

// MARK: Input, sound, display

struct SelectInputIntent: AppIntent {
    static let title: LocalizedStringResource = "Select Input"

    @Parameter(title: "Input") var input: InputSource
    @Parameter(title: "Zone", default: .main) var zone: Zone

    static var parameterSummary: some ParameterSummary { Summary("Switch \(\.$zone) to \(\.$input)") }

    init() {}
    init(input: InputSource, zone: Zone = .main) { self.input = input; self.zone = zone }

    func perform() async throws -> some IntentResult {
        try await ReceiverService.send([zone.input + input.rawValue], awaiting: zone.input)
        return .result()
    }
}

struct ListeningModeIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Listening Mode"

    @Parameter(title: "Mode") var mode: ListeningMode
    static var parameterSummary: some ParameterSummary { Summary("Set listening mode to \(\.$mode)") }

    init() {}
    init(mode: ListeningMode) { self.mode = mode }

    func perform() async throws -> some IntentResult {
        try await ReceiverService.send(["LMD" + mode.rawValue], awaiting: "LMD")
        return .result()
    }
}

struct SleepTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Sleep Timer"
    static let description = IntentDescription("Minutes until the receiver goes to standby; 0 turns the timer off.")

    @Parameter(title: "Minutes", default: 30, inclusiveRange: (0, 90)) var minutes: Int
    static var parameterSummary: some ParameterSummary { Summary("Sleep in \(\.$minutes) minutes") }

    func perform() async throws -> some IntentResult {
        try await ReceiverService.send(["SLP" + (minutes == 0 ? "OFF" : hex2(minutes))], awaiting: "SLP")
        return .result()
    }
}

struct DimmerIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Display Brightness"

    @Parameter(title: "Level") var level: DimmerLevel
    static var parameterSummary: some ParameterSummary { Summary("Set display to \(\.$level)") }

    init() {}
    init(level: DimmerLevel) { self.level = level }

    func perform() async throws -> some IntentResult {
        try await ReceiverService.send(["DIM" + level.rawValue], awaiting: "DIM")
        return .result()
    }
}

// MARK: Status and raw

struct RefreshStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Refresh Receiver Status"

    func perform() async throws -> some IntentResult {
        try await ReceiverService.refresh()
        return .result()
    }
}

struct SendCommandIntent: AppIntent {
    static let title: LocalizedStringResource = "Send Receiver Command"
    static let description = IntentDescription("Sends a raw ISCP command such as MVLUP or SLI10 and returns the receiver's reply. Firmware update, reset and memory commands are blocked.")

    @Parameter(title: "Command") var command: String
    static var parameterSummary: some ParameterSummary { Summary("Send \(\.$command) to the receiver") }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let command = command.trimmingCharacters(in: .whitespaces).uppercased()
        guard command.count >= 3 else { throw OnkyoError.blocked(command) }
        let reply = try await ReceiverService.withReceiver {
            try await OnkyoClient.exchange(host: $0.host, port: $0.port, send: [command], awaiting: ISCP.code(of: command))
        }
        return .result(value: reply ?? "")
    }
}
