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

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(entry.status.volume.map(String.init) ?? "–")
                    .font(.system(size: family == .systemSmall ? 40 : 48, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)  // "100" plus the mute icon and refresh button must fit a small widget
                    .contentTransition(.numericText())
                if entry.status.muted == true { Image(systemName: "speaker.slash.fill").foregroundStyle(.orange) }
                // Asks the receiver for its current state (power, volume, mute, input) and redraws.
                Button(intent: RefreshStatusIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.footnote.weight(.semibold))
                        .frame(width: 28, height: 28)
                        .background(.fill.tertiary, in: .circle)
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                key("minus", VolumeStepIntent(direction: .down))
                key(entry.status.muted == true ? "speaker.slash.fill" : "speaker.wave.2.fill", MuteIntent())
                key("plus", VolumeStepIntent(direction: .up))
            }
            if family != .systemSmall {
                key("power", PowerIntent())
            }
        }
    }

    private func key(_ symbol: String, _ intent: some AppIntent) -> some View {
        Button(intent: intent) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(.fill.tertiary, in: .rect(cornerRadius: 10))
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
