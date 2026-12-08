import SwiftUI

/// First run, and whenever no receiver is saved: one job, finding the receiver. The demo is always one tap away,
/// for App Review and for anyone without a receiver nearby.
struct ConnectView: View {
    let onSaved: () -> Void
    @Environment(ReceiverSession.self) private var session
    @State private var scanning = false
    @State private var found: [ReceiverInfo]?  // nil until the first scan finishes
    @State private var enteringAddress = false
    @State private var address = ""
    @FocusState private var addressFocused: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                Image(systemName: "hifireceiver.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(.tint)
                    .padding(.top, 56)
                    .accessibilityHidden(true)

                VStack(spacing: 10) {
                    Text("Connect your Onkyo or Integra receiver")
                        .font(.title.bold())
                    Text("OK Control talks to your receiver directly over your Wi-Fi. No account, no cloud.")
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)

                results

                VStack(spacing: 12) {
                    Button(action: scan) {
                        Label(scanning ? "Searching…" : "Find my receiver", systemImage: "dot.radiowaves.left.and.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(scanning)

                    if enteringAddress {
                        HStack {
                            TextField("IP address, e.g. 192.168.1.40", text: $address)
                                .keyboardType(.numbersAndPunctuation)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .textFieldStyle(.roundedBorder)
                                .focused($addressFocused)
                                .submitLabel(.go)
                                .onSubmit(useAddress)
                            Button("Connect", action: useAddress)
                                .buttonStyle(.bordered)
                                .disabled(trimmedAddress.isEmpty)
                        }
                    } else {
                        Button("Enter IP address") {
                            enteringAddress = true
                            addressFocused = true
                        }
                        .controlSize(.large)
                    }
                }

                Text("Your iPhone needs to be on the same Wi-Fi as the receiver, with network control turned on in the receiver's setup menu. When iOS asks to find devices on your local network, choose Allow.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(24)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color(.systemGroupedBackground))
        .safeAreaInset(edge: .bottom) {
            // Hidden while typing, or the keyboard pushes it over the help text.
            if !addressFocused {
                Button("No receiver? Try the demo") { session.startDemo() }
                    .font(.subheadline.weight(.medium))
                    .frame(minHeight: 44)
                    .padding(.bottom, 4)
            }
        }
    }

    @ViewBuilder private var results: some View {
        if let found, found.isEmpty {
            Label("No receiver found. Check that network control is on and that OK Control is allowed in Settings > Privacy & Security > Local Network, or enter the IP address.",
                  systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline)
                .foregroundStyle(.orange)
                .card()
        } else if let found {
            VStack(spacing: 8) {
                ForEach(found, id: \.host) { info in
                    Button { save(info) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "hifireceiver").font(.title3).foregroundStyle(.tint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(info.model ?? "Onkyo receiver").font(.headline)
                                Text(info.host).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                        }
                        .card()
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Connects to this receiver")
                }
            }
        }
    }

    private var trimmedAddress: String { address.trimmingCharacters(in: .whitespaces) }

    private func scan() {
        scanning = true
        Task {
            // The first attempt can be denied while the Local Network prompt is on screen, so retry.
            var results: [ReceiverInfo] = []
            for _ in 0 ..< 3 where results.isEmpty { results = await Discovery.discover() }
            found = results
            scanning = false
        }
    }

    private func useAddress() {
        guard !trimmedAddress.isEmpty else { return }
        save(ReceiverInfo(host: trimmedAddress))
    }

    private func save(_ info: ReceiverInfo) {
        ReceiverStore.receiver = info
        onSaved()
        Task { await session.connect() }
    }
}
