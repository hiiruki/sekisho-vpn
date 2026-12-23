import Foundation

// GUI <-> daemon protocol: newline-delimited JSON over a unix socket.
// GUI sends Request; daemon sends Event (status and/or log lines) on connect and on every change.

public let daemonSocketPath = ProcessInfo.processInfo.environment["SSTPD_SOCKET"] ?? "/var/run/sekisho.sock"
/// Bump when Event/Status or helper behavior change, so the GUI asks to update the installed helper.
public let protocolVersion = 12

public struct Profile: Codable, Equatable, Identifiable {
    public var id = UUID()
    public var name = "VPN"
    public var server = ""
    public var port: UInt16 = 443
    public var username = ""
    public var password = "" // travels to the daemon only; the GUI stores it in the Keychain
    /// SHA-256 (hex) of a server certificate the user chose to trust although macOS does not (pinned: others are refused).
    public var pinnedCert: String?
    /// Accept only the pinned certificate even when macOS trusts another one (a misused CA, a TLS-inspecting proxy).
    /// With no pin yet, the first certificate macOS trusts is pinned (trust on first use).
    public var alwaysPin = false
    /// Split tunnel with the subnets (and DNS suffix) the server hands out over DHCP, as Windows clients get them,
    /// plus any listed under Split tunnel.
    public var serverRoutes = false
    /// Split tunnel: subnets or hostnames sent through the VPN ("10.10.0.0/16, intranet.hiiruki.moe"). Empty = all traffic.
    /// Hostnames are resolved by the VPN's DNS and routed by address.
    public var routes = ""
    /// Split DNS (split tunnel only): domains answered by the VPN's DNS servers ("hiiruki.moe").
    public var dnsDomains = ""
    public var killSwitch = false // full tunnel only
    public var autoReconnect = true
    /// Internal "host" or "host:port" (default 443) that must accept TCP connections through the tunnel. Empty = no check.
    public var healthCheck = ""
    /// false: the password is not kept in the Keychain but asked for on every connect (shared Macs, office policy)
    public var savePassword = true
    /// Ask for a one-time code on connect and send it right after the password (RADIUS servers with OTP)
    public var askCode = false
    /// Wi-Fi names (comma-separated) on which auto-connect uses this profile instead of the selected one
    public var wifiNetworks = ""
    /// Full tunnel only: subnets or hostnames that keep using the normal network (voice and video calls, which suffer
    /// over SSTP's TCP). Hostnames are resolved and routed by address, like split-tunnel hostnames.
    public var bypass = ""
    /// More servers, tried in order when one before them cannot be reached: "vpn2.hiiruki.moe, vpn3.hiiruki.moe:8443"
    /// (without a port: the main server's).
    public var backupServers = ""
    /// Pinned certificates of the backup servers, by their `address`; `pinnedCert` is the main server's.
    public var backupPins: [String: String] = [:]

    public init() {}

    /// Missing keys take their defaults: the synthesized decoder rejects them, and a field added in a later version
    /// would then make every saved profile (and older shared files) fail to load.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Profile()
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? d.id
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? d.name
        server = try c.decodeIfPresent(String.self, forKey: .server) ?? d.server
        port = try c.decodeIfPresent(UInt16.self, forKey: .port) ?? d.port
        username = try c.decodeIfPresent(String.self, forKey: .username) ?? d.username
        password = try c.decodeIfPresent(String.self, forKey: .password) ?? d.password
        pinnedCert = try c.decodeIfPresent(String.self, forKey: .pinnedCert)
        alwaysPin = try c.decodeIfPresent(Bool.self, forKey: .alwaysPin) ?? d.alwaysPin
        serverRoutes = try c.decodeIfPresent(Bool.self, forKey: .serverRoutes) ?? d.serverRoutes
        routes = try c.decodeIfPresent(String.self, forKey: .routes) ?? d.routes
        dnsDomains = try c.decodeIfPresent(String.self, forKey: .dnsDomains) ?? d.dnsDomains
        killSwitch = try c.decodeIfPresent(Bool.self, forKey: .killSwitch) ?? d.killSwitch
        autoReconnect = try c.decodeIfPresent(Bool.self, forKey: .autoReconnect) ?? d.autoReconnect
        healthCheck = try c.decodeIfPresent(String.self, forKey: .healthCheck) ?? d.healthCheck
        savePassword = try c.decodeIfPresent(Bool.self, forKey: .savePassword) ?? d.savePassword
        askCode = try c.decodeIfPresent(Bool.self, forKey: .askCode) ?? d.askCode
        wifiNetworks = try c.decodeIfPresent(String.self, forKey: .wifiNetworks) ?? d.wifiNetworks
        bypass = try c.decodeIfPresent(String.self, forKey: .bypass) ?? d.bypass
        backupServers = try c.decodeIfPresent(String.self, forKey: .backupServers) ?? d.backupServers
        backupPins = try c.decodeIfPresent([String: String].self, forKey: .backupPins) ?? d.backupPins
    }

    public var address: String { "\(server):\(port)" }

    /// This profile once per server, the main one first, each with that server's address and pin.
    public var perServer: [Profile] {
        [self] + tokens(backupServers).compactMap(backup).map { host, port in
            var p = self
            p.server = host
            p.port = port
            p.pinnedCert = pin(for: p.address)
            return p
        }
    }

    private func backup(_ s: String) -> (host: String, port: UInt16)? { parseHostPort(s.contains(":") ? s : "\(s):\(port)") }

    /// `server`: an `address`; nil means the main server.
    public func pin(for server: String?) -> String? {
        server == nil || server == address ? pinnedCert : backupPins[server!]
    }

    public mutating func setPin(_ fingerprint: String?, for server: String?) {
        if let server, server != address { backupPins[server] = fingerprint } else { pinnedCert = fingerprint }
    }

    /// Wi-Fi names may contain spaces, so only commas separate them
    public var wifiList: [String] {
        wifiNetworks.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    public var routeList: [String] { tokens(routes) }
    public var routeSubnets: [String] { routeList.compactMap(parseCIDR) }
    public var routeHosts: [String] { routeList.filter { parseCIDR($0) == nil } }
    public var domainList: [String] { tokens(dnsDomains) }
    public var isFullTunnel: Bool { routeList.isEmpty && !serverRoutes }
    public var bypassList: [String] { isFullTunnel ? tokens(bypass) : [] } // split tunnel already leaves the rest out
    public var bypassSubnets: [String] { bypassList.compactMap(parseCIDR) }
    public var bypassHosts: [String] { bypassList.filter { parseCIDR($0) == nil } }

    public var healthTarget: (host: String, port: UInt16)? { parseHostPort(healthCheck) }

    /// What is wrong with a profile; the app has its own, translated texts for these.
    public enum Problem: Equatable {
        case server, port, killSwitchWithBypass, pin
        case backupServer(String), route(String), bypass(String), domain(String), healthCheck(String)
    }

    /// Checked by the root daemon (trust boundary): routes and domains end up in `route` and `scutil` input.
    public var problem: Problem? {
        if server.isEmpty || server.contains(where: { $0.isWhitespace || $0 == "/" }) { return .server }
        if port == 0 { return .port }
        if let bad = tokens(backupServers).first(where: { backup($0) == nil }) { return .backupServer(bad) }
        if let bad = routeList.first(where: { parseCIDR($0) == nil && !isHostname($0) }) { return .route(bad) }
        if let bad = bypassList.first(where: { parseCIDR($0) == nil && !isHostname($0) }) { return .bypass(bad) }
        if killSwitch, !bypassList.isEmpty { return .killSwitchWithBypass }
        if let bad = domainList.first(where: { !isDomainName($0) }) { return .domain(bad) }
        if !healthCheck.trimmingCharacters(in: .whitespaces).isEmpty, healthTarget == nil { return .healthCheck(healthCheck) }
        let pins = (pinnedCert.map { [$0] } ?? []) + backupPins.values
        if pins.map({ $0.replacingOccurrences(of: ":", with: "") }).contains(where: { $0.count != 64 || !$0.allSatisfy(\.isHexDigit) }) {
            return .pin
        }
        return nil
    }
}

/// Which of a profile's servers a session tries next: the main one first, then the backups in order.
public struct ServerRotation {
    public enum Next { case now, afterPause, giveUp }
    public private(set) var current = 0
    private let count: Int
    private var failed = 0 // servers in a row that could not be reached

    public init(count: Int) { self.count = count }

    /// The connection to `current` ended on its own. `wasUp`: the tunnel had come up; `unhealthy`: and its health check
    /// failed; `resume`: the session has been up, so it keeps trying instead of giving up after one round.
    public mutating func next(wasUp: Bool, unhealthy: Bool, resume: Bool) -> Next {
        if wasUp {
            failed = 0
            if unhealthy { current = (current + 1) % count } // it answers, but the network behind it does not
            return .afterPause // a short drop: most likely the same server is back in a moment
        }
        failed += 1
        current = (current + 1) % count
        if failed < count { return .now }
        failed = 0
        return resume ? .afterPause : .giveUp
    }
}

private func tokens(_ s: String) -> [String] {
    s.split(whereSeparator: { $0 == "," || $0.isWhitespace }).map(String.init)
}

/// "10.1.0.0/16" or "10.1.2.3" (as /32) -> "10.1.0.0/16"; nil unless a strict dotted quad with prefix 1...32.
public func parseCIDR(_ s: String) -> String? {
    let parts = s.split(separator: "/", omittingEmptySubsequences: false)
    var a = in_addr()
    guard parts.count <= 2, inet_pton(AF_INET, String(parts[0]), &a) == 1 else { return nil }
    guard let prefix = parts.count == 2 ? Int(parts[1]) : 32, (1...32).contains(prefix) else { return nil }
    return "\(parts[0])/\(prefix)"
}

public func isDomainName(_ s: String) -> Bool {
    s.count <= 253 && s.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { l in
        (1...63).contains(l.count) && l.first != "-" && l.last != "-"
            && l.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
    }
}

/// A domain name whose last label has a letter: "10.1.2" would otherwise pass and resolve as the address 10.1.0.2.
public func isHostname(_ s: String) -> Bool {
    isDomainName(s) && s.split(separator: ".").last.map { $0.contains(where: \.isLetter) } == true
}

/// "host" or "host:port" (default 443): a hostname or an IPv4 address; nil if neither, or the port is invalid.
public func parseHostPort(_ s: String) -> (host: String, port: UInt16)? {
    let parts = s.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false).map(String.init)
    guard (1...2).contains(parts.count), isHostname(parts[0]) || parseCIDR(parts[0]) == parts[0] + "/32",
          let port = parts.count == 2 ? UInt16(parts[1]) : 443, port > 0 else { return nil }
    return (parts[0], port)
}

public enum State: String, Codable {
    case disconnected, connecting, connected, disconnecting
}

/// The steps of a connection attempt, in order.
public enum Stage: String, Codable, CaseIterable {
    case name, port, certificate, sstp, login, address
}

/// Why a connection failed, for the app to explain in the user's language. The log has the details in English.
public enum Failure: String, Codable {
    case nameNotFound, refused, noAnswer, noNetwork, tls, certificate, wrongPin, notSSTP, sessionRefused
    case login, passwordExpired, accountRefused, unprovenServer, settings, closed, lost, silent, healthCheck, networkSetup, other

    /// A kind that only a newer helper knows must not make the whole status unreadable.
    public init(from decoder: Decoder) throws {
        self = Failure(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .other
    }

    /// From an MS-CHAPv2 failure message, "E=691 R=0 C=… V=3 M=…" (RFC 2759, section 6).
    public init(chap message: String) {
        let code = message.components(separatedBy: "E=").dropFirst().first.map { $0.prefix(while: \.isNumber) }
        switch code {
        case "648": self = .passwordExpired
        case "646", "647", "649": self = .accountRefused // hours, disabled, no dial-in permission
        default: self = .login
        }
    }
}

public struct Status: Codable, Equatable {
    public var state: State = .disconnected
    public var message = ""
    public var interface: String?
    public var localIP: String?
    public var dns: [String] = []
    public var since: Double? // epoch seconds when connected
    public var rxBytes: UInt64 = 0, txBytes: UInt64 = 0 // IP bytes through the tunnel
    public var rxRate: Double = 0, txRate: Double = 0 // bytes per second
    public var profileName: String?
    public var untrustedCert: String? // SHA-256 of a server certificate macOS rejected, for the GUI to offer pinning
    public var latency: Double? // ms, round trip of the last SSTP echo to the server
    public var reachable: Bool? // health check result; nil = none configured or not checked yet
    public var killSwitchPausedUntil: Double? // epoch seconds; kill switch off so a Wi-Fi login page can load
    public var certExpires: Double? // epoch seconds: notAfter of the server certificate
    public var serverCert: String? // SHA-256 of the certificate this connection accepted, for "Always pin"
    public var server: String? // `Profile.address` of the server this is about: the main one or a backup
    public var stage: Stage? // how far the attempt is, or was when it failed
    public var failure: Failure? // why it ended, or why it reconnects
    public var retryIn: Int? // seconds until the next attempt, as of this status
    public var triedServers: Int? // no server could be reached, out of this many

    public init() {}
}

/// One connected stretch: from "connected" until the tunnel went down on its own (dropped) or was disconnected.
public struct Session: Codable, Identifiable, Equatable {
    public var id = UUID()
    public var profile: String
    public var start: Double, end: Double // epoch seconds
    public var rx: UInt64, tx: UInt64
    public var dropped: Bool
    public var reason: String
    public var failure: Failure? // nil: disconnected on request, or recorded before 1.10

    public init(profile: String, start: Double, end: Double, rx: UInt64, tx: UInt64, dropped: Bool, reason: String, failure: Failure? = nil) {
        self.profile = profile
        self.start = start
        self.end = end
        self.rx = rx
        self.tx = tx
        self.dropped = dropped
        self.reason = reason
        self.failure = failure
    }
}

public struct Event: Codable {
    public var v: Int? // nil from helpers older than protocolVersion 2
    public var status: Status?
    public var log: [String]?
    public var sessions: [Session]? // newest first; on connect and whenever the history changes

    public init(status: Status? = nil, log: [String]? = nil, sessions: [Session]? = nil) {
        v = protocolVersion
        self.status = status
        self.log = log
        self.sessions = sessions
    }
}

public struct Request: Codable {
    public enum Cmd: String, Codable { case connect, disconnect, status, pauseKillSwitch, clearHistory }
    public var cmd: Cmd
    public var profile: Profile?

    public init(_ cmd: Cmd, profile: Profile? = nil) {
        self.cmd = cmd
        self.profile = profile
    }
}

public func encodeLine<T: Encodable>(_ value: T) -> [UInt8] {
    (try? JSONEncoder().encode(value)).map { Array($0) + [10] } ?? []
}

public struct LineBuffer {
    private var buf: [UInt8] = []
    public init() {}

    public mutating func feed(_ bytes: [UInt8]) -> [Data] {
        buf += bytes
        var out: [Data] = []
        while let i = buf.firstIndex(of: 10) {
            out.append(Data(buf[..<i]))
            buf.removeSubrange(0...i)
        }
        if buf.count > 1 << 20 { buf.removeAll() } // peer never sends a newline
        return out
    }
}

public func unixAddress(_ path: String) -> sockaddr_un {
    var a = sockaddr_un()
    a.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
    a.sun_family = sa_family_t(AF_UNIX)
    withUnsafeMutableBytes(of: &a.sun_path) { p in
        for (i, b) in path.utf8.prefix(p.count - 1).enumerated() { p[i] = b }
    }
    return a
}

/// Receives every log line (the daemon forwards them to the GUI).
nonisolated(unsafe) public var logSink: ((String) -> Void)?

private let logTime: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd HH:mm:ss"
    return f
}()

public func log(_ s: String) {
    let line = "\(logTime.string(from: Date())) \(s)"
    fputs(line + "\n", stderr)
    logSink?(line)
}
