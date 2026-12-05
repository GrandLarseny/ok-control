import AppIntents
import SwiftUI
import WidgetKit

struct StatusEntry: TimelineEntry {
    let date: Date
    let status: ReceiverStatus
}

/// Shows the last state the receiver reported. Intents write it and reload the timeline;
/// the provider itself never touches the network (a widget can't wait around for Wi-Fi).
struct StatusProvider: TimelineProvider {
    func placeholder(in context: Context) -> StatusEntry {
        StatusEntry(date: .now, status: ReceiverStatus(volume: 30, muted: false, powered: true))
    }

    func getSnapshot(in context: Context, completion: @escaping (StatusEntry) -> Void) {
        completion(StatusEntry(date: .now, status: ReceiverStore.status))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StatusEntry>) -> Void) {
        completion(Timeline(entries: [StatusEntry(date: .now, status: ReceiverStore.status)], policy: .never))
    }
}

struct VolumeWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StatusEntry

    private var muted: Bool { entry.status.muted == true }
    private var off: Bool { entry.status.powered == false }

    var body: some View {
        Group {
            if family == .systemSmall {
                VStack(alignment: .leading, spacing: 10) {
                    readout
                    transport
                }
            } else {
                HStack(spacing: 16) {
                    readout.frame(maxWidth: .infinity, alignment: .leading)
                    VStack(spacing: 10) {
                        transport
                        key("power", PowerIntent(), tinted: !off)
                    }
                }
            }
        }
        .opacity(off ? 0.5 : 1)  // dimmed but still tappable: Power and Refresh must work while the receiver is off
    }

    /// Hero number with a small status line, like the track title on a player screen.
    private var readout: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label(off ? "Off" : muted ? "Muted" : "Volume", systemImage: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(muted ? Color.orange : .secondary)
                Spacer(minLength: 0)
                // Asks the receiver for its current state (power, volume, mute, input) and redraws.
                Button(intent: RefreshStatusIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            Text(entry.status.volume.map(String.init) ?? "–")
                .font(.system(size: family == .systemSmall ? 48 : 64, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
        }
    }

    /// Player-style row: the centre key is the primary action, the flanking keys are secondary.
    private var transport: some View {
        HStack(spacing: 8) {
            key("minus", VolumeStepIntent(direction: .down))
            key(muted ? "speaker.slash.fill" : "speaker.wave.2.fill", MuteIntent(), tinted: muted, tint: .orange)
            key("plus", VolumeStepIntent(direction: .up))
        }
    }

    private func key(_ symbol: String, _ intent: some AppIntent, tinted: Bool = false, tint: Color = .accentColor) -> some View {
        Button(intent: intent) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(tinted ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(tinted ? AnyShapeStyle(tint) : AnyShapeStyle(.fill.tertiary), in: .capsule)
        }
        .buttonStyle(.plain)
    }
}

struct OKControlWidget: Widget {
    let kind = "OKControlWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: StatusProvider()) { entry in
            VolumeWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Receiver Volume")
        .description("Volume and mute for your Onkyo receiver.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

#Preview(as: .systemSmall) {
    OKControlWidget()
} timeline: {
    StatusEntry(date: .now, status: ReceiverStatus(volume: 32, muted: false, powered: true))
    StatusEntry(date: .now, status: ReceiverStatus(volume: 0, muted: true, powered: true))
    StatusEntry(date: .now, status: ReceiverStatus(volume: 100, muted: true, powered: true))
}

#Preview(as: .systemMedium) {
    OKControlWidget()
} timeline: {
    StatusEntry(date: .now, status: ReceiverStatus(volume: 32, muted: false, powered: true))
    StatusEntry(date: .now, status: ReceiverStatus(volume: 100, muted: true, powered: true))
}
