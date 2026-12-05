import AppIntents

struct ReceiverShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: VolumeStepIntent(direction: .up), phrases: ["Turn up the volume with \(.applicationName)"],
                    shortTitle: "Volume Up", systemImageName: "speaker.plus.fill")
        AppShortcut(intent: VolumeStepIntent(direction: .down), phrases: ["Turn down the volume with \(.applicationName)"],
                    shortTitle: "Volume Down", systemImageName: "speaker.minus.fill")
        AppShortcut(intent: MuteIntent(), phrases: ["Mute with \(.applicationName)"],
                    shortTitle: "Mute", systemImageName: "speaker.slash.fill")
        AppShortcut(intent: PowerIntent(), phrases: ["Toggle power with \(.applicationName)"],
                    shortTitle: "Power", systemImageName: "power")
    }
}
