import Foundation
import Network

/// Finds receivers without Bonjour or UDP broadcast (broadcast needs Apple's restricted multicast entitlement).
/// Plan A: unicast `ECNQSTN` to every host on the local subnet and collect replies.
/// Plan B (if the receiver ignores unicast ECN): probe TCP 60128 on every host.
enum Discovery {
    struct Subnet: Equatable {
        var address: UInt32  // host byte order
        var mask: UInt32
    }

    // MARK: Pure helpers (unit-tested)

    /// Usable host addresses on the subnet, excluding ours. Masks shorter than /24 are capped to the /24 around us.
    static func hosts(in subnet: Subnet) -> [UInt32] {
        let mask = max(subnet.mask, 0xFFFF_FF00)
        let network = subnet.address & mask
        let last = network | ~mask
        guard last - network >= 2 else { return [] }
        return ((network + 1) ..< last).filter { $0 != subnet.address }
    }

    static func dotted(_ ip: UInt32) -> String {
        "\(ip >> 24 & 0xFF).\(ip >> 16 & 0xFF).\(ip >> 8 & 0xFF).\(ip & 0xFF)"
    }

    // MARK: Interfaces

    /// IPv4 subnets of up, broadcast-capable interfaces (Wi-Fi/Ethernet; not cellular or VPN). Names aren't assumed.
    static func localSubnets() -> [Subnet] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [] }
        defer { freeifaddrs(first) }
        var result: [Subnet] = []
        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let flags = Int32(entry.pointee.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_BROADCAST != 0, flags & IFF_LOOPBACK == 0,
                  let addr = entry.pointee.ifa_addr, addr.pointee.sa_family == sa_family_t(AF_INET),
                  let mask = entry.pointee.ifa_netmask else { continue }
            let ip = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
            let m = mask.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
            let subnet = Subnet(address: ip, mask: m)
            if !result.contains(subnet) { result.append(subnet) }
        }
        return result
    }

    // MARK: Sweeps

    /// Receivers (deduplicated) found by UDP unicast, then TCP if UDP found nothing.
    static func discover(udpTimeout: TimeInterval = 2, tcpTimeout: Duration = .seconds(1)) async -> [ReceiverInfo] {
        let subnets = localSubnets()
        let udp = await sweepUDP(subnets, timeout: udpTimeout)
        if !udp.isEmpty { return udp }
        return await sweepTCP(subnets, timeout: tcpTimeout)
    }

    /// Re-finds a known receiver after its IP changed.
    static func find(_ known: ReceiverInfo) async -> ReceiverInfo? {
        let found = await discover()
        if let id = known.identifier, let match = found.first(where: { $0.identifier == id }) { return match }
        return found.first { $0.model == known.model } ?? (known.identifier == nil ? found.first : nil)
    }

    static func sweepUDP(_ subnets: [Subnet], timeout: TimeInterval) async -> [ReceiverInfo] {
        await Task.detached { blockingSweepUDP(subnets, timeout: timeout) }.value
    }

    private static func blockingSweepUDP(_ subnets: [Subnet], timeout: TimeInterval) -> [ReceiverInfo] {
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { return [] }
        defer { close(fd) }
        let probe = [UInt8](ISCP.discoveryProbe)
        for subnet in subnets {
            for ip in hosts(in: subnet) {
                var dest = sockaddr_in()
                dest.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
                dest.sin_family = sa_family_t(AF_INET)
                dest.sin_port = ISCP.port.bigEndian
                dest.sin_addr = in_addr(s_addr: ip.bigEndian)
                _ = withUnsafePointer(to: &dest) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        sendto(fd, probe, probe.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
            }
        }
        var found: [ReceiverInfo] = []
        let deadline = Date().addingTimeInterval(timeout)
        var buffer = [UInt8](repeating: 0, count: 2048)
        while true {
            let remaining = Int32(max(0, deadline.timeIntervalSinceNow * 1000))
            var pfd = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            guard remaining > 0, poll(&pfd, 1, remaining) > 0 else { break }
            var from = sockaddr_in()
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let count = withUnsafeMutablePointer(to: &from) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(fd, &buffer, buffer.count, 0, $0, &length) }
            }
            guard count > 0 else { continue }
            let host = dotted(UInt32(bigEndian: from.sin_addr.s_addr))
            var decoder = ISCPDecoder()
            for message in decoder.feed(Data(buffer[0 ..< count])) {
                if let info = ISCP.parseECN(message, host: host), !found.contains(where: { $0.host == host }) { found.append(info) }
            }
        }
        return found
    }

    /// Hosts with TCP 60128 open. Identity is unknown (no model/identifier) on this path.
    static func sweepTCP(_ subnets: [Subnet], timeout: Duration) async -> [ReceiverInfo] {
        let addresses = subnets.flatMap { hosts(in: $0) }.map(dotted)
        var found: [ReceiverInfo] = []
        for batch in stride(from: 0, to: addresses.count, by: 64) {  // gentle on the network and on sockets
            await withTaskGroup(of: ReceiverInfo?.self) { group in
                for host in addresses[batch ..< min(batch + 64, addresses.count)] {
                    group.addTask {
                        let connection = OnkyoConnection(host: host)
                        defer { connection.close() }
                        return (try? await connection.open(timeout: timeout)) == nil ? nil : ReceiverInfo(host: host)
                    }
                }
                for await info in group { if let info { found.append(info) } }
            }
        }
        return found
    }
}
