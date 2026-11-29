import Foundation

/// DHCPINFORM over the tunnel, as Windows sends on SSTP links: Windows RRAS (and SoftEther) answer with the subnets
/// VPN clients should route through the VPN (classless static routes, options 121 / Microsoft's 249) and the DNS
/// suffix (option 15). Built and parsed as raw IPv4/UDP, since the tunnel carries IP packets, not sockets.
enum DHCP {
    struct Info: Equatable {
        var routes: [String] // CIDR, default route left out
        var domain: String?
    }

    static let magic: [UInt8] = [99, 130, 83, 99]

    /// IPv4/UDP/BOOTP DHCPINFORM from `local` port 68 to the broadcast address port 67.
    static func inform(local: [UInt8], xid: UInt32, mac: [UInt8]) -> [UInt8] {
        var b = [UInt8](repeating: 0, count: 236)
        b[0] = 1; b[1] = 1; b[2] = 6 // BOOTREQUEST, Ethernet-style 6-byte hardware address
        b.replaceSubrange(4..<8, with: be32(xid))
        b.replaceSubrange(12..<16, with: local) // ciaddr: INFORM means the address is already configured
        b.replaceSubrange(28..<34, with: mac)
        b += magic
        b += [53, 1, 8] // DHCPINFORM
        b += [61, 7, 1] + mac // client identifier
        b += [55, 4, 1, 15, 121, 249] // subnet mask, domain name, classless routes (standard and Microsoft)
        b += [255]
        let udpLength = 8 + b.count
        let udp: [UInt8] = [0, 68, 0, 67, UInt8(udpLength >> 8), UInt8(udpLength & 0xFF), 0, 0] + b // UDP checksum 0: none
        let total = 20 + udp.count
        var ip: [UInt8] = [0x45, 0, UInt8(total >> 8), UInt8(total & 0xFF), 0, 0, 0, 0, 64, 17, 0, 0]
            + local + [255, 255, 255, 255]
        let sum = checksum(ip)
        ip[10] = UInt8(sum >> 8)
        ip[11] = UInt8(sum & 0xFF)
        return ip + udp
    }

    /// The DHCPACK answering `xid`, if `ip` is one (UDP to port 68, BOOTREPLY). Everything taken from it is rebuilt or
    /// validated: it comes from the server and ends up in `route` arguments and `scutil` input.
    static func parseAck(_ ip: [UInt8], xid: UInt32) -> Info? {
        guard ip.count >= 20, ip[0] >> 4 == 4, ip[9] == 17 else { return nil }
        let udp = Int(ip[0] & 0x0F) * 4
        guard udp >= 20, ip.count >= udp + 8 + 240, ip[udp + 2] == 0, ip[udp + 3] == 68 else { return nil }
        let d = Array(ip[(udp + 8)...])
        guard d[0] == 2, Array(d[4..<8]) == be32(xid), Array(d[236..<240]) == magic else { return nil }
        var opts: [UInt8: [UInt8]] = [:]
        var i = 240
        while i < d.count, d[i] != 255 {
            if d[i] == 0 { i += 1; continue } // pad
            guard i + 1 < d.count else { break }
            let length = Int(d[i + 1])
            guard i + 2 + length <= d.count else { break }
            opts[d[i]] = Array(d[(i + 2)..<(i + 2 + length)])
            i += 2 + length
        }
        guard opts[53] == [5] else { return nil } // DHCPACK
        let domain = opts[15].map { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return Info(routes: classlessRoutes(opts[121] ?? opts[249] ?? []), domain: domain.flatMap { isDomainName($0) ? $0 : nil })
    }

    /// RFC 3442 (Microsoft's option 249 is the same): prefix length, the significant octets of the network, router.
    /// The router is irrelevant on a point-to-point tunnel. The default route (/0) is left out: a split tunnel must not
    /// take all traffic.
    static func classlessRoutes(_ b: [UInt8]) -> [String] {
        var out: [String] = []
        var i = 0
        while i < b.count {
            let width = Int(b[i])
            let octets = (width + 7) / 8
            guard width <= 32, i + 1 + octets + 4 <= b.count else { break }
            let significant = Array(b[(i + 1)..<(i + 1 + octets)])
            i += 1 + octets + 4
            guard width > 0 else { continue }
            let raw = (significant + [UInt8](repeating: 0, count: 4 - octets)).reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
            let net = raw & (width == 32 ? .max : ~(UInt32.max >> width)) // host bits cleared
            let cidr = (0..<4).map { String(net >> (24 - 8 * UInt32($0)) & 0xFF) }.joined(separator: ".") + "/\(width)"
            if let c = parseCIDR(cidr), !out.contains(c) { out.append(c) }
        }
        return out
    }

    static func checksum(_ header: [UInt8]) -> UInt16 {
        var sum: UInt32 = 0
        for i in stride(from: 0, to: header.count, by: 2) {
            sum += UInt32(header[i]) << 8 | UInt32(i + 1 < header.count ? header[i + 1] : 0)
        }
        while sum >> 16 != 0 { sum = (sum & 0xFFFF) + (sum >> 16) }
        return ~UInt16(sum)
    }

    private static func be32(_ v: UInt32) -> [UInt8] { (0..<4).map { UInt8(truncatingIfNeeded: v >> (24 - 8 * UInt32($0))) } }
}
