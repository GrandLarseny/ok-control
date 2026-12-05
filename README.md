# OK Control

An iPhone remote for Onkyo network receivers, built around the TX-RZ630. It talks to the receiver directly over Onkyo's eISCP protocol (TCP port 60128): no cloud, no account, no Onkyo app.

## Features

- **Remote**: power, volume (with a safety ceiling), mute, input, listening mode, sleep timer, dimmer, and Zone 2 / Zone 3.
- **Now playing**: track info, play state, and album art for network/USB sources.
- **Home Screen widget**: shows the last reported volume, power and input, with volume and mute buttons and a refresh key.
- **Control Center / Lock Screen / Action button controls**: Volume Up, Volume Down, Mute and Power.
- **Shortcuts and Siri**: App Intents for volume, mute, power, input, listening mode, sleep, dimmer, status refresh, and sending a raw command.
- **Console**: send any ISCP command (e.g. `MVLQSTN`) and watch everything the receiver reports.
- **Discovery without special entitlements**: probes every host on the local /24 with a unicast `ECNQSTN`, falling back to a TCP port scan, so it doesn't need Apple's multicast entitlement.

Firmware update, factory reset and setup-memory commands (`UPD`, `RST`, `MEM`) are blocked everywhere, including the console.

## Requirements

- Xcode 27 / iOS 27.2 or later (iPhone)
- An Onkyo (or Integra/Pioneer eISCP-compatible) receiver on the same Wi-Fi network, with network control enabled

## Building

1. Open `OK Control.xcodeproj`.
2. Set your own development team on the **OK Control** and **OKControlWidgetExtension** targets, and change the bundle identifiers.
3. Change the App Group (`group.com.fjord.ok-control`) to one your team owns, in both targets' entitlements and in `Shared/ReceiverService.swift`. The app and widget share receiver state through it.
4. Build and run on a device. On first launch, Setup finds the receiver and asks for Local Network access.

Run the tests with **Product > Test** (⌘U).

## Project layout

| Path | What's there |
| --- | --- |
| `OK Control/` | The app: remote, now playing, setup and console screens, Siri phrases |
| `OKControlWidget/` | The Home Screen widget and Control Center controls |
| `Shared/` | Code used by both targets: eISCP framing, connection, discovery, receiver state, App Intents |
| `Shared/Catalog.generated.swift` | The ISCP command catalog, generated (don't edit by hand) |
| `Tools/gen_catalog.py` | Regenerates the catalog |
| `OKControlTests/` | Unit tests for framing, discovery and parsers |

## Regenerating the command catalog

The catalog comes from the community-maintained `eiscp-commands.yaml` in [miracle2k/onkyo-eiscp](https://github.com/miracle2k/onkyo-eiscp). Requires PyYAML.

```sh
python3 -I Tools/gen_catalog.py path/to/eiscp-commands.yaml Shared/Catalog.generated.swift
```

The script leaves out command families the RZ630 doesn't have and the destructive commands listed above.

## Caveats

This app was written against the public protocol description, not Onkyo's official spec, and much of it hasn't been checked on real hardware. In particular, the RZ630's volume scale, its exact input list and the network playback message formats are unconfirmed. The volume ceiling defaults low for that reason; raise it in Setup.

Not affiliated with or endorsed by Onkyo.

## Credits

Packet framing and the command table follow [miracle2k/onkyo-eiscp](https://github.com/miracle2k/onkyo-eiscp).
