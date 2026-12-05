import Foundation

/// The protocol's command table (generated from onkyo-eiscp's YAML; see Tools/gen_catalog.py).
/// It is *not* RZ630-specific: some entries won't be supported by this receiver.
struct CatalogCommand: Decodable, Identifiable, Sendable {
    let zone: String
    let code: String
    let name: String
    let summary: String
    let values: [CatalogValue]

    var id: String { zone + "/" + code }
    var title: String { name.replacingOccurrences(of: "-", with: " ").capitalized }

    enum CodingKeys: String, CodingKey { case zone = "z", code = "c", name = "n", summary = "d", values = "v" }

    /// Literal parameters you can send as a one-shot choice (power states, input codes, mode codes, toggles...).
    var choices: [CatalogValue] { values.filter { $0.kind == .choice } }
    /// Relative steps (UP/DOWN...). "UP" alone is usually a wrap-around cycle.
    var steps: [CatalogValue] { values.filter { $0.kind == .step } }
    /// The widest hex range, if the table says the parameter is plain hex.
    var hexRange: ClosedRange<Int>? {
        values.compactMap { $0.hexRange }.max { $0.upperBound < $1.upperBound }
    }
    var canQuery: Bool { values.contains { $0.param == "QSTN" } }
    /// Nothing here can be driven by the generic UI (templates / signed encodings). Use the console.
    var isRawOnly: Bool { choices.isEmpty && steps.isEmpty && hexRange == nil }
}

struct CatalogValue: Decodable, Sendable, Hashable {
    let param: String?
    let name: String
    let summary: String
    let range: [Int]?
    let hex: Int?
    let template: Int?

    enum CodingKeys: String, CodingKey { case param = "p", name = "n", summary = "d", range = "r", hex = "h", template = "t" }

    enum Kind { case choice, step, query, range, template }

    static let stepParams: Set<String> = ["UP", "DOWN", "UP1", "DOWN1", "BUP", "BDOWN", "TUP", "TDOWN", "LEFT", "RIGHT"]

    var kind: Kind {
        if range != nil { return .range }
        guard let param, template == nil else { return .template }
        if param == "QSTN" { return .query }
        return Self.stepParams.contains(param) ? .step : .choice
    }

    var hexRange: ClosedRange<Int>? {
        guard hex != nil, let range, range.count == 2 else { return nil }
        return range[0] ... range[1]
    }

    /// Human label: the table's description without its "sets "/"gets " prefix, else the symbolic name.
    var label: String {
        for prefix in ["sets, ", "sets ", "Sets "] where summary.hasPrefix(prefix) {
            let rest = String(summary.dropFirst(prefix.count))
            if !rest.isEmpty { return rest }
        }
        return summary.isEmpty ? name : summary
    }
}

enum Catalog {
    static let all: [CatalogCommand] = {
        (try? JSONDecoder().decode([CatalogCommand].self, from: Data(CatalogData.json.utf8))) ?? []
    }()

    static func command(_ code: String, zone: String? = nil) -> CatalogCommand? {
        all.first { $0.code == code && (zone == nil || $0.zone == zone) }
    }

    /// Display name for a protocol parameter, e.g. SLI "10" -> "DVD, BD/DVD".
    static func label(code: String, param: String) -> String? {
        command(code)?.values.first { $0.param == param }?.label
    }

    /// Groups for the generic browser, in the order a person would look for things.
    static let groups: [(title: String, codes: [String])] = [
        ("Sound", ["LMD", "DIR", "LTN", "RAS", "ADY", "ADQ", "ADV", "DVL", "AEQ", "MOT", "ASC", "UPS", "HBT", "DGF", "PBS", "SBS", "SCD", "DLC", "LDM", "ITV", "FXP", "DMN", "EQS", "STW", "PCT", "PCP", "LFE", "PMB", "AVS", "LPS", "SLP"]),
        ("Tone & levels", ["TFR", "TFW", "TFH", "TCT", "TSR", "TSB", "TSW", "SWL", "SW2", "CTL", "TCL", "SLC", "SPL", "SPA", "SPB", "CMT", "SPR", "PNR", "DMS", "CTW", "CTI", "CTS"]),
        ("Video & HDMI", ["HDO", "HAO", "HAS", "CEC", "CCM", "RES", "ISF", "VWM", "VPM", "HST", "ARC", "CTV", "HOI"]),
        ("Display & power", ["DIM", "DIF", "APD", "ECO", "PAM", "TGA", "TGB", "TGC", "PQL", "OSD"]),
        ("Info (read-only)", ["IFA", "IFV", "FLD", "FWV", "TPD", "SPI", "SPD", "MCC", "MFB"]),
        ("Tuner", ["TUN", "PRS", "PRM", "RDS", "PTS", "TPS"]),
        ("Network", ["NSB", "NBS", "NBT", "NRI", "NSV", "NPR", "NMS", "NDS"]),
    ]
}
