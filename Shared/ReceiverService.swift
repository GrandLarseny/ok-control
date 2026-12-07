import Foundation
import WidgetKit

/// Must match the App Group in both targets' entitlements. Xcode's automatic signing registers it for your team.
let appGroupID = "group.com.fjord.ok-control"

/// Last state reported by the receiver, shared by the app, widget and controls.
struct ReceiverStatus: Codable, Equatable, Sendable {
    var volume: Int?
    var muted: Bool?
    var powered: Bool?
    var input: String?

    /// Applies a main-zone status message such as "MVL28", "AMT01", "PWR01", "SLI10". Unknown/N/A messages are ignored.
    mutating func apply(_ message: String) {
        let value = String(message.dropFirst(3))
        switch ISCP.code(of: message) {
        case "MVL": if let level = Int(value, radix: 16) { volume = level }
        case "AMT": if value == "00" || value == "01" { muted = value == "01" }
        case "PWR": if value == "00" || value == "01" { powered = value == "01" }
        case "SLI": if Int(value, radix: 16) != nil { input = value }
        default: break
        }
    }
}

enum ReceiverStore {
    private static var defaults: UserDefaults { UserDefaults(suiteName: appGroupID) ?? .standard }

    static var receiver: ReceiverInfo? {
        get { defaults.data(forKey: "receiver").flatMap { try? JSONDecoder().decode(ReceiverInfo.self, from: $0) } }
        set { defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "receiver") }
    }

    static var status: ReceiverStatus {
        get { defaults.data(forKey: "status").flatMap { try? JSONDecoder().decode(ReceiverStatus.self, from: $0) } ?? ReceiverStatus() }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "status") }
    }

    /// Highest level the app will set from sliders and "set volume" actions. Calibration knob: the RZ630's scale
    /// (0-80, 0-100, 0-200) is unconfirmed, so default low to avoid an accidental blast.
    static var volumeCeiling: Int {
        get { defaults.object(forKey: "volumeCeiling") as? Int ?? 50 }
        set { defaults.set(newValue, forKey: "volumeCeiling") }
    }
}

enum ReceiverService {
    /// Runs `body` against the saved receiver. If it can't be reached (IP changed, asleep), rediscovers it once and retries.
    static func withReceiver<T>(_ body: (ReceiverInfo) async throws -> T) async throws -> T {
        guard let saved = ReceiverStore.receiver else { throw OnkyoError.noReceiver }
        do {
            return try await body(saved)
        } catch OnkyoError.localNetworkDenied {
            throw OnkyoError.localNetworkDenied
        } catch OnkyoError.blocked(let code) {
            throw OnkyoError.blocked(code)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            guard let found = await Discovery.find(saved) else { throw (error as? OnkyoError) ?? OnkyoError.timeout }
            ReceiverStore.receiver = found
            return try await body(found)
        }
    }

    /// Queries power, volume, mute and input in one connection and stores the answers.
    @discardableResult
    static func refresh() async throws -> ReceiverStatus {
        let messages = try await withReceiver {
            try await OnkyoClient.collect(host: $0.host, port: $0.port, send: ["PWRQSTN", "MVLQSTN", "AMTQSTN", "SLIQSTN"])
        }
        var status = ReceiverStore.status
        messages.forEach { status.apply($0) }
        ReceiverStore.status = status
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
        return status
    }

    /// Sends commands and records the receiver's reported state for the `awaiting` prefix (e.g. "MVL").
    @discardableResult
    static func send(_ commands: [String], awaiting prefix: String) async throws -> ReceiverStatus {
        let reply = try await withReceiver {
            try await OnkyoClient.exchange(host: $0.host, port: $0.port, send: commands, awaiting: prefix)
        }
        var status = ReceiverStore.status
        if let reply { status.apply(reply) }
        ReceiverStore.status = status
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
        return status
    }
}

/// Zone-specific command codes. Zone 4 and its commands exist in the protocol but are left out of the UI.
enum Zone: String, CaseIterable, Sendable {
    case main, zone2, zone3

    var power: String { ["PWR", "ZPW", "PW3"][index] }
    var volume: String { ["MVL", "ZVL", "VL3"][index] }
    var mute: String { ["AMT", "ZMT", "MT3"][index] }
    var input: String { ["SLI", "SLZ", "SL3"][index] }
    private var index: Int { Zone.allCases.firstIndex(of: self) ?? 0 }
}
