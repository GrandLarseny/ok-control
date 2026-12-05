import Foundation
import Testing

// Shared/ is compiled straight into this bundle. Nothing here touches the network or a receiver.

struct FramingTests {
    @Test func framesMVLUPWithHeader() {
        let expected: [UInt8] = [0x49, 0x53, 0x43, 0x50,  // "ISCP"
                                 0, 0, 0, 16,              // header size
                                 0, 0, 0, 8,               // data size: "!1MVLUP\r"
                                 1, 0, 0, 0,               // version + reserved
                                 0x21, 0x31, 0x4D, 0x56, 0x4C, 0x55, 0x50, 0x0D]
        #expect([UInt8](ISCP.frame("MVLUP")) == expected)
    }

    @Test func discoveryProbeIsBareECN() {
        let bytes = [UInt8](ISCP.discoveryProbe)
        #expect(String(decoding: bytes.dropFirst(16), as: UTF8.self) == "!xECNQSTN")
        #expect(bytes[11] == 9)
    }

    @Test func decoderStripsPrefixAndTerminator() {
        // The receiver may end a message with 0x1A followed by CR, LF, CRLF or nothing.
        for terminator in ["\u{1A}\r\n", "\u{1A}\r", "\u{1A}\n", "\u{1A}", "\r\n", "\r", "\n"] {
            var decoder = ISCPDecoder()
            #expect(decoder.feed(ISCP.packet(body: "!1MVL28" + terminator)) == ["MVL28"], "terminator \(Array(terminator.utf8))")
        }
    }

    @Test func decoderHandlesSplitAndMergedPackets() {
        var decoder = ISCPDecoder()
        let a = ISCP.packet(body: "!1PWR01\u{1A}\r")  // 26 bytes
        let b = ISCP.packet(body: "!1AMT00\u{1A}\r")
        let all = a + b
        #expect(decoder.feed(all.prefix(10)).isEmpty)                    // header incomplete
        #expect(decoder.feed(all.dropFirst(10).prefix(10)).isEmpty)      // first packet still incomplete
        #expect(decoder.feed(all.dropFirst(20).prefix(7)) == ["PWR01"])  // completes first, starts second
        #expect(decoder.feed(all.dropFirst(27)) == ["AMT00"])
        var merged = ISCPDecoder()
        #expect(merged.feed(all) == ["PWR01", "AMT00"])
    }

    @Test func decoderResyncsAfterGarbage() {
        var decoder = ISCPDecoder()
        #expect(decoder.feed(Data(repeating: 0x41, count: 40)).isEmpty)
        #expect(decoder.feed(ISCP.packet(body: "!1MVL10\u{1A}\r")) == ["MVL10"])
    }

    @Test func parsesECNReply() {
        let info = ISCP.parseECN("ECNTX-NR609/60128/DX/0009B0123456", host: "10.0.0.5")
        #expect(info == ReceiverInfo(host: "10.0.0.5", port: 60128, model: "TX-NR609", identifier: "0009B0123456"))
        #expect(ISCP.parseECN("MVL28", host: "x") == nil)
    }

    @Test func blockedCommandsAreRefusedBeforeSending() {
        let connection = OnkyoConnection(host: "192.0.2.1")  // never opened
        for command in ["UPDSTART", "RSTALL", "MEMSAVE"] {
            #expect(throws: OnkyoError.self) { try connection.send(command) }
        }
    }
}

struct StatusTests {
    @Test func appliesStatusMessages() {
        var status = ReceiverStatus()
        ["PWR01", "MVL28", "AMT01", "SLI10"].forEach { status.apply($0) }
        #expect(status == ReceiverStatus(volume: 40, muted: true, powered: true, input: "10"))
    }

    @Test func ignoresNotAvailableAndUnknown() {
        var status = ReceiverStatus(volume: 40, muted: false, powered: true, input: "10")
        ["MVLN/A", "AMTN/A", "PWRN/A", "SLIN/A", "ZVL20", "FOO"].forEach { status.apply($0) }
        #expect(status == ReceiverStatus(volume: 40, muted: false, powered: true, input: "10"))
    }

    @Test func hexEncoding() {
        #expect(hex2(5) == "05")
        #expect(hex2(90) == "5A")
        #expect(hex2(80) == "50")
    }
}

struct DiscoveryTests {
    @Test func hostsOnSlash24ExcludeNetworkBroadcastAndSelf() {
        let ip = UInt32(192) << 24 | UInt32(168) << 16 | 1 << 8 | 20
        let hosts = Discovery.hosts(in: .init(address: ip, mask: 0xFFFF_FF00))
        #expect(hosts.count == 253)
        #expect(Discovery.dotted(hosts.first!) == "192.168.1.1")
        #expect(Discovery.dotted(hosts.last!) == "192.168.1.254")
        #expect(!hosts.contains(ip))
    }

    @Test func widerSubnetsAreCappedToSlash24() {
        let ip = UInt32(10) << 24 | 7 << 8 | 9
        #expect(Discovery.hosts(in: .init(address: ip, mask: 0xFFFF_0000)).count == 253)
    }

    @Test func tinySubnets() {
        let ip = UInt32(172) << 24 | UInt32(16) << 16 | 5
        // /30 around .5 is .4-.7: hosts .5 (self) and .6
        #expect(Discovery.hosts(in: .init(address: ip, mask: 0xFFFF_FFFC)).map(Discovery.dotted) == ["172.16.0.6"])
    }
}

struct CatalogTests {
    @Test func loadsAndHasCoreCommands() {
        #expect(Catalog.all.count > 100)
        for code in ["PWR", "MVL", "AMT", "SLI", "LMD", "SLP", "DIM"] { #expect(Catalog.command(code, zone: "main") != nil) }
        #expect(Catalog.command("NTC", zone: "dock") != nil)
    }

    @Test func destructiveCommandsAreNotInCatalog() {
        for code in ISCP.blocked { #expect(Catalog.command(code) == nil) }
    }

    @Test func classifiesValues() throws {
        let volume = try #require(Catalog.command("MVL", zone: "main"))
        #expect(volume.steps.map(\.param).contains("UP"))
        #expect(volume.canQuery)
        #expect(volume.hexRange == 0 ... 200)
        let sleep = try #require(Catalog.command("SLP", zone: "main"))
        #expect(sleep.hexRange == 1 ... 90)
        let subwoofer = try #require(Catalog.command("SWL", zone: "main"))
        #expect(subwoofer.hexRange == nil)  // signed dB encoding: not driven generically
    }

    @Test func intentEnumsMatchTheTable() throws {
        func params(_ code: String) throws -> Set<String> {
            Set(try #require(Catalog.command(code, zone: "main")).choices.compactMap(\.param))
        }
        let inputs = try params("SLI"), modes = try params("LMD"), dimmer = try params("DIM")
        for input in InputSource.allCases { #expect(inputs.contains(input.rawValue), "SLI \(input.rawValue)") }
        for mode in ListeningMode.allCases { #expect(modes.contains(mode.rawValue), "LMD \(mode.rawValue)") }
        for level in DimmerLevel.allCases { #expect(dimmer.contains(level.rawValue), "DIM \(level.rawValue)") }
    }

    @Test func zoneCommandsExist() {
        for zone in Zone.allCases {
            for code in [zone.power, zone.volume, zone.mute, zone.input] { #expect(Catalog.command(code) != nil, "\(code)") }
        }
    }
}

struct NetPlaybackTests {
    @Test func hexDecoding() {
        #expect(Data(hexString: "48656C6C6F") == Data("Hello".utf8))
        #expect(Data(hexString: "ABC") == nil)
        #expect(Data(hexString: "ZZ") == nil)
    }

    @Test func assemblesImageAcrossPackets() {
        var art = AlbumArtAssembler()
        #expect(art.feed("0" + "0" + "4142") == nil)         // start
        #expect(art.feed("0" + "1" + "4344") == nil)         // next
        #expect(art.feed("0" + "2" + "45") == .image(Data("ABCDE".utf8)))  // end
    }

    @Test func singlePacketAndURLAndNone() {
        var art = AlbumArtAssembler()
        #expect(art.feed("1" + "-" + "FFD8") == .image(Data([0xFF, 0xD8])))
        let url = Data("https://example.com/a.jpg".utf8).map { String(format: "%02X", $0) }.joined()
        #expect(art.feed("2" + "0" + url.prefix(10)) == nil)
        #expect(art.feed("2" + "2" + url.dropFirst(10)) == .url(URL(string: "https://example.com/a.jpg")!))
        #expect(art.feed("n" + "-") == .cleared)
    }

    @Test func staleArtIsDroppedWhenANewImageStarts() {
        var art = AlbumArtAssembler()
        _ = art.feed("0" + "0" + "4142")          // never finished
        #expect(art.feed("0" + "0" + "4344") == nil)
        #expect(art.feed("0" + "2" + "45") == .image(Data("CDE".utf8)))
    }

    @Test func parsesListTitle() {
        // {xx} u y cccc iiii ll rr aa bb ss + title (22 characters before the title)
        let parameter = "0A" + "0" + "2" + "0003" + "000A" + "02" + "00" + "00" + "00" + "00" + "Spotify Albums"
        let title = ListTitle(parameter)
        #expect(title?.service == "0A")
        #expect(title?.layer == 2)
        #expect(title?.cursor == 3)
        #expect(title?.itemCount == 10)
        #expect(title?.title == "Spotify Albums")
        #expect(ListTitle("short") == nil)
    }

    @Test func parsesPlayStatus() {
        #expect(PlayStatus("P-S") == PlayStatus("P-S"))
        #expect(PlayStatus("P-S")?.playing == "Playing")
        #expect(PlayStatus("pR-")?.repeatMode == "All")
        #expect(PlayStatus("PP") == nil)
    }
}
