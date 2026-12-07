import SwiftUI
import WidgetKit

@main
struct OKControlWidgetBundle: WidgetBundle {
    var body: some Widget {
        OKControlWidget()
        VolumeSliderWidget()
        VolumeUpControl()
        VolumeDownControl()
        MuteControl()
        PowerControl()
    }
}

// Control Center / Lock Screen / Action button controls. Buttons rather than toggles: the receiver
// can be changed from its remote, so a cached on/off state would often be wrong.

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
