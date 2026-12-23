import Foundation
import SSTPKit

// The helper reports what happened as values; the sentences for people, in their language, are here.

extension Stage {
    var title: String {
        switch self {
        case .name: String(localized: "Server name")
        case .port: String(localized: "Port")
        case .certificate: String(localized: "Certificate")
        case .sstp: String(localized: "VPN session (SSTP)")
        case .login: String(localized: "Login")
        case .address: String(localized: "VPN address")
        }
    }

    var progress: String {
        switch self {
        case .name: String(localized: "Looking up the server…")
        case .port: String(localized: "Connecting…")
        case .certificate: String(localized: "Checking the certificate…")
        case .sstp: String(localized: "Starting the VPN session…")
        case .login: String(localized: "Logging in…")
        case .address: String(localized: "Getting an address…")
        }
    }
}

extension Failure {
    /// What happened and what to check; nil for a kind without a text of its own.
    func text(at stage: Stage?) -> String? {
        switch self {
        case .nameNotFound: String(localized: "The server name was not found. Check the address, and whether the internet works.")
        case .refused: String(localized: "The server refused the connection. Check the address and the port.")
        case .noAnswer:
            stage == .name || stage == .port
                ? String(localized: "The server does not answer. Check the address and the port; a firewall may also be in the way.")
                : String(localized: "The server stopped answering halfway. Try again in a moment.")
        case .noNetwork: String(localized: "The server cannot be reached from this network. Check your internet connection.")
        case .tls: String(localized: "There is no secure connection (TLS) on this port. Check the port; a firewall or proxy may also be in the way.")
        case .certificate: String(localized: "macOS does not trust this server's certificate")
        case .wrongPin: String(localized: "The server's certificate is not the pinned one")
        case .notSSTP: String(localized: "Something answers here, but it is not an SSTP VPN server. Check the address and the port.")
        case .sessionRefused: String(localized: "The server refused the VPN session. It may be full; ask your VPN administrator.")
        case .login: String(localized: "The server did not accept the username or password.")
        case .passwordExpired: String(localized: "Your password has expired. Change it, or ask your VPN administrator.")
        case .accountRefused: String(localized: "The server does not let this account use the VPN right now. Ask your VPN administrator.")
        case .unprovenServer: String(localized: "The server could not prove that it knows your password, so Sekisho hung up. Check that this is the right server.")
        case .settings: String(localized: "Sekisho and the server could not agree on the connection settings. The log has the details.")
        case .closed:
            stage == .login
                ? String(localized: "The server hung up during login. Check the username and password.")
                : String(localized: "The server closed the connection.")
        case .lost: String(localized: "The connection was lost.")
        case .silent: String(localized: "The server stopped answering.")
        case .healthCheck: String(localized: "The health check host did not answer through the VPN for 90 seconds.")
        case .networkSetup: String(localized: "This Mac's network could not be set up for the VPN. The log has the details.")
        case .other: nil
        }
    }
}

extension Status {
    /// Why the connection failed or was lost; the helper's own English message when there is nothing better.
    var explanation: String {
        let why = failure?.text(at: stage) ?? message
        guard let triedServers, let server else { return why }
        return String(localized: "None of the \(triedServers) servers could be reached. \(server): \(why)")
    }
}

extension Session {
    var ending: String {
        let why = failure?.text(at: nil) ?? reason
        if dropped { return String(localized: "Dropped: \(why)") }
        return why.isEmpty ? String(localized: "Disconnected") : why
    }
}

extension Profile.Problem {
    var text: String {
        switch self {
        case .server: String(localized: "The server must be a name or an address, without spaces or slashes.")
        case .port: String(localized: "The port must be between 1 and 65535.")
        case .killSwitchWithBypass: String(localized: "The kill switch would block the bypassed traffic. Use one or the other.")
        case .pin: String(localized: "The pinned certificate is not a SHA-256 fingerprint.")
        case .backupServer(let s): String(localized: "“\(s)” is not a server name or address.")
        case .route(let s), .bypass(let s): String(localized: "“\(s)” is not a subnet or hostname.")
        case .domain(let s): String(localized: "“\(s)” is not a domain name.")
        case .healthCheck(let s): String(localized: "“\(s)” is not a host or host:port.")
        }
    }
}
