import SwiftUI
import WidgetKit

@main
struct OKControlWidgetBundle: WidgetBundle {
    var body: some Widget {
        OKControlWidget()
        VolumeSliderWidget()
        VolumeLevelControl()
        VolumeUpControl()
        VolumeDownControl()
        MuteControl()
        PowerControl()
    }
}

// Control Center / Lock Screen / Action button controls. Buttons rather than toggles: the receiver
// can be changed from its remote, so a cached on/off state would often be wrong.

/// Shows the last reported volume and mutes/unmutes on tap. Reads the cached status like the widgets do.
struct VolumeLevelControl: ControlWidget {
    struct Provider: ControlValueProvider {
        let previewValue = ReceiverStatus(volume: 30, muted: false, powered: true)
        func currentValue() async throws -> ReceiverStatus { ReceiverStore.status }
    }

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "OKControl.VolumeLevel", provider: Provider()) { status in
            ControlWidgetButton(action: MuteIntent()) {
                Label(status.volume.map(String.init) ?? "–", systemImage: status.muted == true ? "speaker.slash.fill" : "speaker.wave.2.fill")
            }
        }
        .displayName("Receiver Volume")
        .description("Shows the receiver volume; tap to mute.")
    }
}

struct VolumeUpControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "OKControl.VolumeUp") {
            ControlWidgetButton(action: VolumeStepIntent(direction: .up)) {
                Label("Volume Up", systemImage: "speaker.plus.fill")
            }
        }
        .displayName("Receiver Volume Up")
    }
}

struct VolumeDownControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "OKControl.VolumeDown") {
            ControlWidgetButton(action: VolumeStepIntent(direction: .down)) {
                Label("Volume Down", systemImage: "speaker.minus.fill")
            }
        }
        .displayName("Receiver Volume Down")
    }
}

struct MuteControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "OKControl.Mute") {
            ControlWidgetButton(action: MuteIntent()) {
                Label("Mute", systemImage: "speaker.slash.fill")
            }
        }
        .displayName("Receiver Mute")
    }
}

struct PowerControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "OKControl.Power") {
            ControlWidgetButton(action: PowerIntent()) {
                Label("Power", systemImage: "power")
            }
        }
        .displayName("Receiver Power")
    }
}
