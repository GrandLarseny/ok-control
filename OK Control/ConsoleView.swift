import SwiftUI

/// Send any ISCP command (3-letter code + parameter, e.g. MVLQSTN) and watch everything the receiver says.
/// Firmware update, reset and setup-memory commands are refused.
struct ConsoleView: View {
    @Environment(ReceiverSession.self) private var session
    @State private var command = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    TextField("Command, e.g. MVLQSTN", text: $command)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                        .submitLabel(.send)
                        .onSubmit(send)
                    Button("Send", action: send).disabled(command.count < 3)
                }
                .padding()
                if let error = session.lastError { Text(error).font(.footnote).foregroundStyle(.red).padding(.horizontal) }
                ScrollViewReader { proxy in
                    List(Array(session.log.enumerated()), id: \.offset) { entry in
                        Text(entry.element)
                            .font(.footnote.monospaced())
                            .foregroundStyle(entry.element.hasPrefix("→") ? Color.accentColor : .primary)
                            .id(entry.offset)
                    }
                    .listStyle(.plain)
                    .onChange(of: session.log.count) { proxy.scrollTo(session.log.count - 1) }
                }
            }
            .navigationTitle("Console")
        }
    }

    private func send() {
        let trimmed = command.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 3 else { return }
        session.send(trimmed)
        command = ""
    }
}
