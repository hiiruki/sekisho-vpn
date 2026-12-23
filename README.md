<p align="center">
  <img src="docs/images/icon.png" width="160" alt="Sekisho app icon: a glass shield holding a checkpoint gate with a keyhole">
</p>

<h1 align="center">Sekisho (関所)</h1>

<p align="center"><b>SSTP VPN client for macOS</b> · by <a href="https://hiiruki.moe">Hiiruki</a></p>

A *sekisho* was a checkpoint gate on the old Japanese highways: you passed only with the right papers. Sekisho is a
native SSTP VPN client for macOS 13+ on Apple silicon and Intel: a SwiftUI window and menu bar app, plus a small root helper (`sstpd`) that
creates the tunnel with a plain `utun` interface. No NetworkExtension, no paid developer account, no Xcode:
Command Line Tools (macOS 26 SDK or later) and Swift Package Manager are enough.

<p align="center">
  <img src="docs/images/window.png" width="620" alt="Sekisho window: profiles with their status, log, session history, diagnostics and the current network in the sidebar, live speeds and the speed chart above the profile's settings, and the connection with its health check in a glass bar at the bottom">
</p>
<p align="center">
  <img src="docs/images/menu-bar.png" width="300" alt="Sekisho menu bar panel: connection status, speeds, duration, latency, health check and Switch to">
</p>
<p align="center"><sub>All screenshots show sample data.</sub></p>

## Screenshots

<table>
  <tr>
    <td width="50%" valign="top">
      <b>Test Connection</b><br>
      Every step up to the login and the address, for the main and the backup servers, with what to check where it fails.<br><br>
      <img src="docs/images/diagnostics.png" alt="Diagnostics: all six steps passed for vpn.hiiruki.moe, with the server's address, certificate expiry and assigned VPN address; the backup server failed at the port, with the advice to check the address and the port">
    </td>
    <td width="50%" valign="top">
      <b>Kill switch</b><br>
      Blocks the internet until the VPN is back, and can be paused for two minutes when a café or hotel Wi-Fi wants a login page.<br><br>
      <img src="docs/images/kill-switch.png" alt="Kill switch on while reconnecting on a café Wi-Fi: the bar says why the server cannot be reached and offers Open Login Page, which pauses the kill switch for two minutes">
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Certificate pinning</b><br>
      For servers macOS does not trust: compare the fingerprint once, and any other certificate is refused from then on.<br><br>
      <img src="docs/images/certificate.png" alt="A certificate macOS does not trust: its SHA-256 fingerprint, when to trust it, and the button Trust This Certificate and Connect">
    </td>
    <td valign="top">
      <b>Split tunnel</b><br>
      Only the subnets, hosts and DNS domains you list go through the VPN, or the routes the server hands out.<br><br>
      <img src="docs/images/split-tunnel.png" alt="Routing settings of a profile: split tunnel for 10.10.0.0/16 and intranet.hiiruki.moe, routes from the server, DNS domains, bypass and kill switch, with a backup server above them">
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Session history</b><br>
      Every session with its traffic and how it ended, kept while the app is closed too; exports as CSV.<br><br>
      <img src="docs/images/history.png" alt="Session history: start, profile, duration, traffic and how each session ended, with Export CSV and Clear History">
    </td>
    <td valign="top">
      <b>English, Bahasa Indonesia, 日本語</b><br>
      Follows the system language, or a language of its own.<br><br>
      <img src="docs/images/japanese.png" alt="The main window in Japanese, connected, with speeds, chart and this month's traffic">
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Auto-connect</b><br>
      Connects on every network you do not trust, told apart by Wi-Fi name or by an internal host that answers only at the office.<br><br>
      <img src="docs/images/settings.png" alt="Settings: Liquid Glass or Classic, launch at login, the global shortcut, and auto-connect with trusted Wi-Fi names and a trusted host">
    </td>
    <td valign="top">
      <b>Classic look</b><br>
      Everything in one window: on macOS 13–15, and on newer ones if you prefer it. Here in light mode.<br><br>
      <img src="docs/images/classic.png" alt="The classic window in light mode: the profile's settings, speeds and chart in one column, with the connection and Disconnect at the bottom">
    </td>
  </tr>
</table>

## Features

- **SSTP** over TLS 1.2+ with **MS-CHAPv2** and SSTP crypto binding (works with Windows RRAS / SSTP servers)
- **Profiles**: several servers; passwords in the macOS Keychain, or asked for on every connect; optional **one-time code** (password + OTP for RADIUS servers)
- **Full tunnel** (all traffic) or **split tunnel** (only listed subnets or hostnames, or the **routes the server hands out**, as Windows clients get them) with **split DNS** (only listed domains)
- **Kill switch** (full tunnel): blocks internet while the VPN is down, including during reconnects; can be paused for 2 minutes so a hotel or café Wi-Fi login page can load
- **Auto-reconnect** after drops, sleep/wake or network changes (backoff 2 s → 60 s)
- **Backup servers**: tried in order when the main one cannot be reached, on connect and after a drop
- **Certificate pinning** for servers whose certificate macOS does not trust (self-signed / private CA), or **always** (only the pinned certificate, whatever macOS trusts), and a warning 14 days before the server certificate expires
- **Health check**: an internal host that must be reachable through the VPN; the session reconnects when it is not
- **IPv6 leak protection** in full-tunnel mode
- **Live logs** (copy all, export to a `.log` file), **speed** and totals, **latency** to the server, a 60-second **speed chart**, connection **duration**, **session history** (kept by the helper, so also while the app is closed; export as CSV)
- **Test Connection**: goes through server name, port, certificate, VPN session, login and address, for the main and the backup servers, and says what to check at the step that fails; without touching the Mac's network
- **Save Report…**: one `.log` with the log, routes, DNS, interfaces and the last test for your VPN administrator (no passwords)
- **Profile files**: export a profile as `.sekisho` (without the password) for colleagues; import or double-click to add
- **Links** for Shortcuts, Raycast or Focus filters: `sekisho://connect?profile=Name`, `sekisho://disconnect`, `sekisho://toggle` (a link that disconnects asks first, unless you allow it once for all)
- **Menu bar**: fixed-width ↑/↓ speed readout, its own icons for connecting and for a kill switch holding the internet, connect/disconnect per profile, **switch profiles** while connected; a **global shortcut** (⌃⌥⌘V, can be changed or turned off) toggles the VPN from any app. In the app, ⌘K connects or disconnects, ⌘T tests the connection and ⌘1–4 switch between profile, log, history and diagnostics
- **No tunnel left behind**: Quit and ⌘Q disconnect first; if the app crashes or is force-quit, the helper disconnects after 30 s without an app; logging out or switching to another user disconnects too
- **Bypass the VPN** (full tunnel): subnets or hostnames that keep using the normal network, e.g. for voice and video calls that stutter over SSTP
- **Auto-connect** whenever the Mac is not on a trusted network: a trusted Wi-Fi name (needs Location permission: macOS hides Wi-Fi names otherwise) or an internal **trusted host** that answers only there (also on cable, no permission needed), with a **profile per Wi-Fi** if you like
- **Notifications** for connected, connection lost, reconnected, disconnected and failed connections, with **Connect Again** and **Open Login Page** buttons; **launch at login**; **connect when the app starts**
- **Updates** through Sparkle from GitHub Releases (**Settings → About**, or **Sekisho → Check for Updates…**); **Uninstall Helper…** in the Sekisho menu
- **Liquid Glass** by default on macOS 26 and later: a sidebar with the profiles (connected for how long, or last used when; right-click to connect, switch, duplicate, export or remove; drag to reorder), the log, the session history, diagnostics and the current network with what auto-connect makes of it, and the connection in a floating glass bar. An update put off with Remind Me Later stays in the sidebar. Prefer everything in one window? **Settings → Appearance → Classic** (macOS 13–15 always use it)
- **English, Bahasa Indonesia and Japanese** (follows the system language, or set it per app in System Settings → General → Language & Region)

## Install

```sh
scripts/make-dmg.sh           # -> build/Sekisho-<version>.dmg: drag-and-drop installer with the app + icon
```

1. Open the DMG and drag **Sekisho** to Applications.
2. Launch it and click **Install Helper…** once (admin password). After updating the app the window shows
   **Update Helper…** when the installed helper is older; updating drops an active VPN.
3. Fill in a profile and click **Connect**.

**Coming from "SSTP VPN" (before the rename):** profiles and saved passwords are picked up automatically. Installing
the helper also removes the old one (`com.sstpvpn.sstpd`). Delete the old `SSTP VPN.app` from Applications yourself.

The app is signed with a local self-signed identity (`Sekisho Self-Signed`, created by `scripts/make-signing-identity.sh`
on the first build in its own `~/Library/Keychains/sekisho-signing.keychain-db`) and is not notarized. On another Mac, Gatekeeper needs
right-click → Open (or `xattr -dr com.apple.quarantine /Applications/Sekisho.app`). The stable identity keeps
the helper's client check valid across builds. Keychain access is not: without an Apple team ID, macOS ties saved passwords to one exact
build, so the first connection after every update asks for access. Choose **Always Allow**.

Before pushing, one command runs the build checks CI makes (selftest, universal app and DMG, signature, start-up):

```sh
scripts/check.sh              # add --open to try the result: quits the copy running from build/, opens the new one
```

Other build entry points:

```sh
scripts/build-app.sh          # just the app -> build/app.noindex/Sekisho.app (".noindex" keeps it out of Launchpad)
swift run selftest            # RFC 2759/3079 vectors, SSTP framing, scripted PPP exchange, input validation
scripts/e2e.sh <softether>    # real tunnel against a local SoftEther VPN Server (needs sudo; CI runs it)
sudo scripts/install-daemon.sh .build/release/sstpd   # install the helper by hand
sudo scripts/uninstall-daemon.sh                      # remove the helper (then delete the app)
scripts/release.sh            # DMG + appcast.xml as a GitHub release for the tag at HEAD (CI runs this)
```

The helper log is `/var/log/sekisho.log` (rotated at 1 MB to `sekisho.log.1`). The window shows the same lines live.

### Releasing

Commits follow [Conventional Commits](https://www.conventionalcommits.org/) (`feat:`, `fix:`, `docs:`, …) and
versions follow [SemVer](https://semver.org/): `fix` → patch, `feat` → minor, breaking change → major.

```sh
git tag -s v1.1.0 -m "Sekisho 1.1.0" && git push origin v1.1.0
```

`.github/workflows/release.yml` then checks that the tag is signed by Hiiruki, runs the selftest, builds and signs
the app, and publishes the DMG and `appcast.xml` as a GitHub Release, which installed copies pick up through Sparkle.
The release notes come from the `feat`, `fix` and breaking commits since the previous tag (`scripts/release-notes.sh`):
on the GitHub release, with the DMG's SHA-256, and in Sparkle's update dialog.
It uses two secrets of the `release` environment, which only jobs for `v*` tags can read: `SEKISHO_SIGNING_P12` (the self-signed identity, so CI builds keep the same code
signature as local ones) and `SPARKLE_ED_KEY` (the EdDSA private key; public half `SUPublicEDKey` in `build-app.sh`).
Keep an offline backup of both: without the Sparkle key, installed copies can no longer be updated.

Each DMG also gets a [build provenance attestation](https://docs.github.com/actions/security-for-github-actions/using-artifact-attestations):
proof that it was built by this repository's release workflow, from which commit, and not altered since. To check a
downloaded DMG:

```sh
gh attestation verify Sekisho-1.6.0.dmg --repo hiiruki/sekisho-vpn
```

Every push to `main` and every pull request also runs `.github/workflows/e2e.yml`: a real SSTP tunnel against a
SoftEther VPN Server on the runner (pinned certificate, crypto binding, MS-CHAPv2, routes, hostname routing, cleanup,
session history, failover to a backup server, Test Connection) and the selftest, on macOS 15, 26 and 27 and on macOS 15 on Intel. The last two also build the DMG and
start the universal app. GitHub no longer offers macOS 13 or 14 runners, so those are built for (minimum version 13.0) but not
tested. What needs a real server, Wi-Fi or a person is in [docs/TESTING.md](docs/TESTING.md). Dependabot
proposes Sparkle and GitHub Actions updates weekly. `main` and the `v*` tags are protected: signed commits only, no
force-push, tags cannot be moved or deleted.

## Using profiles

| Field | Meaning |
|---|---|
| Backup servers | Optional, comma-separated `host` or `host:port` (default: the main server's port), with the same username and password. When a server cannot be reached (no answer within 10 s, refused, error), the next one is tried right away. After a drop the same server comes first; a health check that keeps failing moves on to the next. Every connect starts with the main server again. Each server has its own pinned certificate. A wrong password or an untrusted certificate stops instead of trying the next |
| Split tunnel | Empty: all traffic through the VPN. Otherwise subnets/IPs and hostnames, e.g. `10.10.0.0/16, intranet.hiiruki.moe`. Hostnames are resolved by the VPN's DNS (they are added to split DNS) and their addresses refreshed every 5 minutes |
| Routes from the server | Split tunnel with the subnets and DNS suffix the server hands out over DHCP (DHCPINFORM through the tunnel, as Windows does; Windows RRAS and SoftEther answer), plus any listed under Split tunnel. No answer within 4 s: only the listed ones. Check the log for *Server routes: …* |
| DNS domains | Split tunnel only: domains resolved by the VPN's DNS, e.g. `hiiruki.moe`. Other names use your normal DNS |
| Bypass the VPN | Full tunnel only. Subnets or hostnames that keep using the normal network, e.g. for Discord or Zoom calls (SSTP runs over TCP, which voice and video handle badly). Hostnames are resolved and routed by address; services whose addresses change often need their subnets. Not together with the kill switch, which would block that traffic |
| Kill switch | Full tunnel only. On a drop, traffic stays blocked (except the local network and the VPN server) until the VPN is back or you disconnect |
| Reconnect automatically | Reconnects a session that was up and dropped. Wrong password or an untrusted certificate never retries |
| Pinned certificate | Set by **Trust This Certificate and Connect**. Compare the fingerprint with your administrator first |
| Always pin the server certificate | Only the pinned certificate is accepted, even when macOS trusts another one (a misused CA, a TLS-inspecting proxy). With nothing pinned, the next connection's certificate is pinned. A renewed certificate is refused and offered for review |
| Health check | Optional `host` or `host:port` (default 443) inside the network. Checked every 30 s over TCP; unreachable for 90 s reconnects (with Reconnect automatically). In split tunnel, list the host under Split tunnel too |
| Remember password | Off: the Keychain item is removed and the password is asked for on every connect |
| Ask for a one-time code | Asks for a code on connect and sends it right after the password (RADIUS OTP). Automatic reconnects cannot reuse it, so they fail once the code has expired |
| Auto-connect on Wi-Fi | Wi-Fi names (comma-separated) on which auto-connect uses this profile instead of the selected one |

### Example: internal sites over the VPN, everything else direct

With a full tunnel (Split tunnel empty), *everything* goes through the VPN, including Discord or Zoom voice, which
then stutters or drops: SSTP runs over TCP, and voice wants UDP. If you only need the company's internal sites, send
just those through the VPN and let the rest use your normal connection.

1. Find where the internal site lives, while connected with your current (full tunnel) settings:

   ```sh
   dig +short intranet.hiiruki.moe     # e.g. 10.10.20.15: inside 10.10.0.0/16
   ```

   Ask your VPN administrator for the internal subnets if there are several. Or turn on **Routes from the server**: if
   the server hands them out (as Windows RRAS does for Windows clients), you need not look them up at all.
2. Disconnect, then fill in the profile:

   | Field | Value |
   |---|---|
   | Server | `vpn.hiiruki.moe` |
   | Username / Password | your VPN account |
   | Split tunnel | `10.10.0.0/16` (the whole subnet), or just `intranet.hiiruki.moe` |
   | DNS domains | `hiiruki.moe`, so internal names are answered by the company's DNS |
   | Health check | `intranet.hiiruki.moe` (optional: shows ✓ when it is reachable) |

3. Connect and check:

   ```sh
   route -n get intranet.hiiruki.moe | grep interface   # utunN: through the VPN
   route -n get 1.1.1.1 | grep interface               # en0: your normal network
   ```

The internal site opens as before, and Discord, Zoom and everything else no longer pass through the VPN. Pick a subnet
that does not overlap your home or office Wi-Fi (usually `192.168.0.x` or `192.168.1.x`). If your company requires
all traffic through the VPN, keep the full tunnel and list the call service's subnets under **Bypass the VPN** instead.

## How it works

### Components

```mermaid
flowchart LR
    subgraph User session
        GUI["Sekisho.app<br/>SwiftUI window + menu bar"]
        KC[(Keychain)]
    end
    subgraph Root
        D["sstpd<br/>launchd daemon"]
        U["utunN"]
        SYS["routes · scutil DNS · pf"]
    end
    S["SSTP server<br/>TCP 443 / custom port"]

    GUI <-- "JSON lines over<br/>/var/run/sekisho.sock" --> D
    GUI --- KC
    D -- "IP packets" --- U
    D -- "configures" --> SYS
    D <-- "TLS: SSTP + PPP" --> S
```

Creating a `utun` interface, changing routes, DNS and pf all need root, so they live in `sstpd`, installed once under
`/Library/PrivilegedHelperTools` and started by launchd. The app never runs as root. It sends `connect`/`disconnect`
requests over a Unix socket and receives status, speeds and log lines back. Only **Test Connection** talks to the server
itself: it logs in, gets an address and hangs up, which needs no root because nothing on the Mac changes.

### Connecting

```mermaid
sequenceDiagram
    participant G as App
    participant D as sstpd
    participant S as SSTP server
    G->>D: connect(profile)
    D->>S: TLS handshake (≥ 1.2, system trust or pinned cert)
    D->>S: SSTP_DUPLEX_POST /sra_{BA195980-…}/
    S-->>D: HTTP 200
    D->>S: Call Connect Request
    S-->>D: Call Connect Ack (nonce, hash type)
    D->>S: PPP LCP (MRU, magic)
    D->>S: MS-CHAPv2 response
    S-->>D: Success + authenticator (verified)
    D->>S: Call Connected (crypto binding: HMAC over nonce + cert hash)
    D->>S: IPCP (address, DNS)
    S-->>D: IP + DNS servers
    D->>D: utunN, routes, DNS, pf
    D-->>G: status: connected (then speeds every second)
```

SSTP is PPP carried inside an HTTPS connection. After MS-CHAPv2, the client proves through the **crypto binding** that
the same party did both the TLS and the PPP authentication. The proof is an HMAC keyed from the MS-CHAPv2 session keys
over the server's certificate hash, and it stops a man-in-the-middle from relaying the login.

### What changes on the Mac while connected

| Change | Full tunnel | Split tunnel |
|---|---|---|
| `utunN` with the PPP address | ✓ | ✓ |
| Host route to the VPN server via the old gateway (keeps TLS off the tunnel) | ✓ | ✓ |
| `0.0.0.0/1` + `128.0.0.0/1` → tunnel (beats the default route without deleting it) | ✓ | |
| Listed subnets → tunnel | | ✓ |
| DNS: tunnel published as the primary network service (`OverridePrimary`) | ✓ | |
| DNS: supplemental resolver for the listed domains | | ✓ |
| pf anchor `com.apple/sekisho.ipv6`: block IPv6 except link-local (IPv6 is not tunnelled) | ✓ | |
| pf anchor `com.apple/sekisho.killswitch` (if enabled) | ✓ | |

Every change is journaled with its undo command in `/var/run/sekisho.*.undo` before it is made. A normal disconnect
replays the journal. If the daemon crashes, launchd restarts it and it replays the leftover journal first, so the
Mac never stays with dead DNS or routes. pf rules are loaded into sub-anchors of `com.apple/*`, which the stock
`/etc/pf.conf` already evaluates, so `pf.conf` is never edited.

**DNS details.** When the server offers private DNS servers (`10.x`, `172.16–31.x`, `192.168.x`, `100.64/10`), only
those are used. A public server such as `8.8.8.8` would make macOS switch the whole resolver to encrypted DNS
(DDR → `dns.google`), which cannot see internal names. The DNS cache is flushed on connect and disconnect.

### Session and reconnects

```mermaid
stateDiagram-v2
    [*] --> Disconnected
    Disconnected --> Connecting: connect
    Connecting --> Connected: PPP up, network configured
    Connecting --> Connecting: unreachable, next backup server
    Connecting --> Disconnected: no server left on first attempt / auth / certificate
    Connected --> Reconnecting: drop, server gone silent 45 s, network change
    Reconnecting --> Connecting: after 2, 4, 8 … 60 s
    Connected --> Disconnected: disconnect
    Reconnecting --> Disconnected: disconnect
    note right of Reconnecting
        kill switch stays on:
        only LAN + VPN server allowed
    end note
```

The daemon keeps the session (what you asked for) separate from the tunnel (one connection attempt). While
reconnecting, the last server address is reused if DNS is unreachable, for example behind the kill switch. With backup
servers, their addresses are looked up at the start of the session for the same reason, and the kill switch only ever
lets through the one being tried. The pause of 2, 4, 8 … 60 s comes after each round of all servers.

### Security model

- **Socket:** mode `0660`, group `admin`. The daemon also checks the peer: only root or the user logged in at the
  console, and that user's process must satisfy the app's code signature requirement, pinned in the launchd plist
  (`--client-requirement`) when the helper is installed from the app, and run with the hardened runtime. The runtime
  blocks `DYLD_INSERT_LIBRARIES`, which would otherwise run any code inside the genuine app (library validation is
  off only because Sparkle.framework has no Team ID). A process of the same user that can run `codesign` with the
  local signing key can still pass; a Developer ID (key off the Mac) would close that.
- **Updates:** Sparkle accepts only an appcast signed with the EdDSA key (`SURequireSignedFeed`) and checks each
  update's signature before unpacking it, so neither the feed (versions, URLs, release notes) nor the DMG can be swapped.
- **Input validation:** profiles are validated inside the root daemon. Subnets must be strict dotted quads with a
  prefix of 1–32, and split-tunnel hostnames, DNS domains and the health check host must be plain hostnames (no
  all-numeric names), because they end up in `route` arguments and `scutil` input.
- **Secrets:** passwords live in the Keychain and travel only over the local socket. They are never logged or
  written to disk by the daemon. Exported profiles and diagnostics never contain them.
- **Profile files and links:** an imported `.sekisho` file is validated like any profile and needs a confirmation that
  shows its pinned certificate, if any, because importing it means trusting that server. `sekisho://` links only
  connect, disconnect or switch between profiles you already have; they cannot add a server.
- **TLS:** the system trust store with hostname check, or an explicitly pinned SHA-256 certificate fingerprint. No "accept any certificate".
- **Root binary:** installed root-owned (`root:wheel 755`), so the app bundle cannot swap what runs as root later.
  This is also why the helper is not registered with `SMAppService.daemon`: that runs it from inside the user-writable
  app bundle, which without notarization would let any process of the user replace a root binary.

### Source map

| Path | Role |
|---|---|
| `Sources/SSTPKit/SSTP.swift` | SSTP packets, crypto binding |
| `Sources/SSTPKit/PPP.swift` | LCP, MS-CHAPv2, IPCP state machine |
| `Sources/SSTPKit/Crypto.swift` | MD4, DES, MS-CHAPv2 / MPPE key derivation |
| `Sources/SSTPKit/Tunnel.swift` | One connection: TLS → SSTP → PPP → utun, routes, DNS, IPv6 block |
| `Sources/SSTPKit/System.swift` | utun, route lookup, undo journal, pf, kill switch |
| `Sources/SSTPKit/IPC.swift` | Profile, Status, socket protocol, validation |
| `Sources/sstpd/Server.swift` | Socket server, session supervisor (reconnect, kill switch), crash recovery |
| `Sources/SSTPClient/` | SwiftUI app (`Glass.swift`: Liquid Glass window and Settings, `Views.swift`: classic window and shared parts, `Diagnostics.swift`: Test Connection, `Messages.swift`: what errors mean, `Commands.swift`: menus), menu bar, Keychain, hotkey and Wi-Fi watcher (`Watchers.swift`) |
| `Localization/` | Translations (`id.lproj`, `ja.lproj`), copied into the app by `build-app.sh` |
| `Sources/selftest/` | `swift run selftest` checks |

## Limits

- IPv4 inside the tunnel only (IPv6 is blocked in full tunnel, not carried).
- MS-CHAPv2 only: no PAP, EAP or client certificates.
- Not integrated with System Settings → VPN (that needs NetworkExtension and a paid developer account).
- Apps using iCloud Private Relay may resolve names outside the VPN; turn it off if an internal name fails.

## Details

| | |
|---|---|
| Bundle ID | `moe.hiiruki.sekisho` |
| Helper | `moe.hiiruki.sekisho.helper` (launchd, root) |
| Version | [SemVer](https://semver.org/) from git (`scripts/version.sh`): `1.3.0` exactly at the `v1.3.0` tag; after it, the next version as a pre-release, e.g. `1.4.0-dev.2+abc1234` two commits later, `.dirty` with uncommitted changes; build number = commit count |
| Icon | drawn by `scripts/make-art.swift` in the macOS 27 Liquid Glass look: a glass shield (VPN) holding a checkpoint gate with a keyhole |
