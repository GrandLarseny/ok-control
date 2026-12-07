import AppIntents
import SwiftUI
import WidgetKit

/// WidgetKit can't drag, so the "slider" is a track of tappable segments; each one sets an exact level
/// (scaled to the ceiling from Settings) through SetVolumeIntent.
struct VolumeSliderWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StatusEntry

    private let segments = 10
    private var large: Bool { family == .systemLarge }
    private var muted: Bool { entry.status.muted == true }
    private var off: Bool { entry.status.powered == false }
    private var ceiling: Int { max(ReceiverStore.volumeCeiling, 1) }
    private var filled: Int {
        min(segments, Int((Double(entry.status.volume ?? 0) / Double(ceiling) * Double(segments)).rounded()))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: large ? 20 : 12) {
            header
            track
            if large { keys }
        }
        .opacity(off ? 0.5 : 1)  // dimmed but still tappable, same as the small volume widget
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 0) {
                Label(off ? "Off" : muted ? "Muted" : "Volume", systemImage: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(muted ? Color.orange : .secondary)
                Text(entry.status.volume.map(String.init) ?? "–")
                    .font(.system(size: large ? 88 : 52, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 0)
            Button(intent: RefreshStatusIntent()) {
                Image(systemName: "arrow.clockwise")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    /// −/+ sit on the ends of the track for one-step nudges between segments.
    private var track: some View {
        HStack(spacing: 8) {
            key("minus", VolumeStepIntent(direction: .down), width: trackHeight)
            HStack(spacing: 4) {
                ForEach(0..<segments, id: \.self) { index in
                    let level = ceiling * (index + 1) / segments
                    Button(intent: SetVolumeIntent(level: level)) {
                        Capsule()
                            .fill(index < filled ? AnyShapeStyle(muted ? Color.orange : .accentColor) : AnyShapeStyle(.fill.tertiary))
                            .frame(height: trackHeight)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Set volume to \(level)")
                }
            }
            key("plus", VolumeStepIntent(direction: .up), width: trackHeight)
        }
    }

    private var trackHeight: CGFloat { large ? 64 : 40 }

    private var keys: some View {
        HStack(spacing: 8) {
            key(muted ? "speaker.slash.fill" : "speaker.wave.2.fill", MuteIntent(), tinted: muted)
            key("power", PowerIntent(), tinted: !off, tint: .accentColor)
        }
    }

    private func key(_ symbol: String, _ intent: some AppIntent, width: CGFloat? = nil, tinted: Bool = false, tint: Color = .orange) -> some View {
        Button(intent: intent) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(tinted ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .frame(maxWidth: width == nil ? .infinity : nil, minHeight: width ?? 44)
                .frame(width: width)
                .background(tinted ? AnyShapeStyle(tint) : AnyShapeStyle(.fill.tertiary), in: .capsule)
        }
        .buttonStyle(.plain)
    }
}

struct VolumeSliderWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "OKControlSliderWidget", provider: StatusProvider()) { entry in
            VolumeSliderWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Volume Slider")
        .description("Tap the track to set the receiver volume.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

#Preview(as: .systemMedium) {
    VolumeSliderWidget()
} timeline: {
    StatusEntry(date: .now, status: ReceiverStatus(volume: 32, muted: false, powered: true))
    StatusEntry(date: .now, status: ReceiverStatus(volume: 20, muted: true, powered: true))
}

#Preview(as: .systemLarge) {
    VolumeSliderWidget()
} timeline: {
    StatusEntry(date: .now, status: ReceiverStatus(volume: 32, muted: false, powered: true))
    StatusEntry(date: .now, status: ReceiverStatus(volume: 20, muted: false, powered: false))
}
