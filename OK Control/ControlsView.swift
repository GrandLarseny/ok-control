import SwiftUI

/// Everything else the protocol offers, driven by the generated catalog.
struct ControlsView: View {
    var body: some View {
        NavigationStack {
            List(Catalog.groups, id: \.title) { group in
                NavigationLink(group.title) { CommandGroupView(title: group.title, codes: group.codes) }
            }
            .navigationTitle("Controls")
        }
    }
}

struct CommandGroupView: View {
    let title: String
    let codes: [String]
    @Environment(ReceiverSession.self) private var session

    private var commands: [CatalogCommand] {
        codes.compactMap { Catalog.command($0, zone: "main") ?? Catalog.command($0) }
    }

    var body: some View {
        List(commands) { CommandRow(command: $0) }
            .navigationTitle(title)
            .task(id: session.state) {
                // Ask the receiver for the current value of every readable command in this group.
                guard session.state == .connected else { return }
                session.query(commands.filter(\.canQuery).map(\.code))
            }
    }
}

struct CommandRow: View {
    let command: CatalogCommand
    @Environment(ReceiverSession.self) private var session
    @State private var dragging: Double?

    private var current: String? { session.values[command.code] }
    private var isUnsupported: Bool { session.unsupported.contains(command.code) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(command.title).font(.headline)
                Spacer()
                Text(currentLabel).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
            }
            if isUnsupported {
                Text("Not supported by this receiver.").font(.footnote).foregroundStyle(.orange)
            } else {
                control
            }
            Text("\(command.code) · \(command.summary)").font(.caption2).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
    }

    private var currentLabel: String {
        guard let current else { return "–" }
        return command.values.first { $0.param == current }?.label ?? current
    }

    @ViewBuilder private var control: some View {
        if !command.choices.isEmpty {
            Picker(command.title, selection: Binding(
                get: { command.choices.first { $0.param == current }?.param },
                set: { if let parameter = $0 { session.send(command.code + parameter) } })) {
                Text("—").tag(String?.none)
                ForEach(command.choices, id: \.param) { Text($0.label).tag($0.param) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
        }
        if let range = command.hexRange, command.code != "MVL" {  // volume lives on the Remote tab, with its ceiling
            HStack {
                Slider(value: Binding(get: { dragging ?? Double(current.flatMap { Int($0, radix: 16) } ?? range.lowerBound) },
                                      set: { dragging = $0 }),
                       in: Double(range.lowerBound) ... Double(range.upperBound), step: 1) { editing in
                    if !editing, let value = dragging {
                        session.send(command.code + hex2(Int(value)))
                        dragging = nil
                    }
                }
                Text("\(Int(dragging ?? Double(current.flatMap { Int($0, radix: 16) } ?? range.lowerBound)))")
                    .monospacedDigit().frame(minWidth: 32)
            }
        }
        if !command.steps.isEmpty {
            HStack {
                ForEach(command.steps, id: \.param) { step in
                    Button(step.param ?? step.name) { if let parameter = step.param { session.send(command.code + parameter) } }
                        .buttonStyle(.bordered)
                }
            }
        }
        if command.isRawOnly {
            HStack {
                Text("Read-only here; use the Console to send values.").font(.footnote).foregroundStyle(.secondary)
                Spacer()
                if command.canQuery { Button("Refresh") { session.query([command.code]) } }
            }
            .buttonStyle(.borderless)
        }
    }
}
