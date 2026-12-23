# Release test

CI runs `selftest` (protocol and validation) and `e2e` (a real tunnel against a local SoftEther server). What needs a
real VPN server, Wi-Fi changes or a person at the Mac is below: about 15 minutes, after installing the new build.

| # | Do | Expect |
|---|---|---|
| 1 | Open the new version | **Update the helper?** appears once; after the admin prompt the window shows no helper banner |
| 2 | Connect (full tunnel) | Notification *Connected to …*; latency in the window and menu bar; ↑/↓ speeds in the menu bar |
| 3 | Split tunnel: an internal host such as `intranet.hiiruki.moe`, DNS domains empty; connect | Log `intranet.hiiruki.moe → 10.…`; `route -n get intranet.hiiruki.moe` shows `utunN`; `route -n get 1.1.1.1` shows your Wi-Fi; the internal site opens |
| 4 | Health check: an internal `host:443` | ✓ in window and menu bar. Change it to `host:1`: ✗, and after ~90 s the log says *Health check failed* and it reconnects |
| 5 | Full tunnel + kill switch; connect, then turn Wi-Fi off and on | While reconnecting: *Can't reach the VPN server…* with **Open Login Page**; clicking it opens captive.apple.com and shows *paused until …*; `sudo pfctl -a com.apple/sekisho.killswitch -sr` is empty until the VPN is back |
| 6 | **Diagnostics** → **Save Report…** | One `.log` with Status (including `certExpires`), profile, the last test, `netstat`, `scutil --dns`, `ifconfig`, log; `grep -i password` finds only the empty field |
| 7 | Quit the app while connected, disconnect with the hotkey from a relaunched app, then reopen **Session History** | Sessions from while the app was closed are listed; *Dropped: …* for drops, with the reason |
| 8 | **File → Export Profile…**, then **Import Profile…** the file | The file has no password; import asks for confirmation (showing a pinned certificate, if any) and adds *… (imported)* |
| 9 | While connected: `open "sekisho://toggle"`, then `open "sekisho://connect?profile=nope"` | *Disconnect the VPN?* first (Cancel keeps it up; *Don't ask again for links* skips it later); then a notification *Unknown profile* |
| 10 | ⌃⌥⌘V in another app | The VPN toggles |
| 11 | VoiceOver (⌘F5) over the profile buttons and the menu bar item | *Add profile*, *Remove this profile*, *Share profiles*; the menu bar item reads its state and speeds |
| 12 | System Settings → General → Language & Region → Applications: Sekisho → Indonesian, then Japanese; relaunch each time | Window, menu bar, alerts and notifications in that language |
| 13 | **Sekisho → Uninstall Helper…** | After confirming and the admin prompt: *Install Helper…* banner; `/var/db/sekisho.sessions.json` is gone; install again |
| 14 | On the previous version: **Settings → About → Check for Updates…** | The update dialog lists the release notes |
| 15 | Turn off **Remember password**, connect | The password is asked for; `security find-generic-password -s com.sstpvpn.client -a <profile id>` finds nothing |
| 16 | Turn on **Ask for a one-time code** (server with OTP), connect | Password (if not remembered) and code are asked for; the server accepts password + code |
| 17 | Two profiles; connected to one, menu bar → **Switch to** the other | It disconnects, then connects to the other |
| 18 | **Auto-connect on Wi-Fi**: the current Wi-Fi name on a second profile; turn auto-connect off and on | It connects with that profile |
| 19 | Stop the server or block it while connected (or enter a wrong password and connect) | Notification with **Connect Again**; on a kill-switch profile, *Connection lost* with **Open Login Page** |
| 20 | **Session History → Export CSV…** | One line per session, oldest first; opens in Numbers or Excel |
| 21 | `DYLD_INSERT_LIBRARIES=<any dylib> /Applications/Sekisho.app/Contents/MacOS/SSTPClient` | The library is not loaded (hardened runtime) |
| 22 | Connected (full tunnel), then **Quit** from the menu bar, and again with ⌘Q | The VPN disconnects before the app exits: no `utunN` with an address in `ifconfig`, `netstat -rn` has no `0/1` route |
| 23 | **Settings → General**, the shortcut: record a new one (e.g. ⌃⌥⌘K), use it in another app; then **Turn Off** | The new shortcut toggles the VPN and ⌃⌥⌘V no longer does; turned off, neither does |
| 24 | Connect, watch the menu bar; then lose the network on a kill-switch profile | Half shield while connecting, speeds when connected, exclamation shield while the kill switch holds |
| 25 | On an Intel Mac: install the DMG, install the helper, connect | Same as on Apple silicon (`lipo -archs` lists x86_64 arm64) |
| 26 | Connected, then `killall -9 SSTPClient` (do not reopen) | After ~30 s the VPN is down: no `utunN` with an address, the helper log says *No Sekisho app connected for 30 s*. Reopening within 30 s keeps it up |
| 27 | Connected, then log out (or fast-switch to another user) | The VPN is down for the next user; the helper log says *no longer at the console* |
| 28 | Full tunnel, **Bypass the VPN**: a subnet and a hostname (e.g. `zoom.us`); connect | `route -n get <an address in the subnet>` and `route -n get zoom.us` show your Wi-Fi, `route -n get 1.1.1.1` shows `utunN`; a Discord or Zoom call over a bypassed range sounds normal. With the kill switch on, the profile shows an error instead |
| 29 | **Always pin** on a server macOS trusts; connect, then check the profile | The certificate is now pinned. Change the pin to another server's fingerprint (or have the server renew): the connection is refused with *does not match the pinned certificate* and the prompt explains renewal versus impersonation |
| 30 | **Routes from the server**, Split tunnel empty; connect | The log says *Server routes: …* (or that the server did not answer); `route -n get <an internal address>` shows `utunN`, `route -n get 1.1.1.1` your Wi-Fi |
| 31 | Auto-connect on, **Trusted host** = an internal host (e.g. `intranet.hiiruki.moe`); at the office, then elsewhere | At the office: *answers without the VPN* and no connection; elsewhere: it connects. Typing in the field never connects |
| 32 | `gh attestation verify Sekisho-X.Y.Z.dmg --repo hiiruki/sekisho-vpn` on the downloaded DMG | Verification succeeds and names the release workflow and the tag's commit |
| 33 | macOS 26 or later: **Settings → Appearance**: Classic, then Liquid Glass | The window changes at once, without a restart, and the VPN stays connected; the choice survives a relaunch. In System Settings, also try light mode and **Reduce transparency**: everything stays readable |
| 34 | After an update (or a new build): open the app, then connect with a saved password | The window opens at once and the field says *saved in the Keychain*; only **Connect** makes macOS ask for access, without freezing the window. **Deny**: a message, no connection attempt. A newly typed password replaces the saved one, and turning off **Remember password** removes it (as in 15), without any dialog |
| 35 | Liquid Glass, two profiles, connected to one: right-click the other → **Switch to This Profile**; watch **Log** meanwhile; then disconnect and right-click → **Remove Profile…** | It disconnects, then connects to the other, and the rows show *Connected — time* and *Last used …*; the log stays open while connecting. Removing asks first, and a removed profile's password is gone from the Keychain |
| 36 | Drag a profile to another place in the sidebar; right-click → **Duplicate Profile**; relaunch | The order and the copy (without a password) survive; the menu bar lists the same order |
| 37 | Auto-connect on: watch the bottom of the sidebar on a trusted network, elsewhere, and offline | *Trusted network*, *Not trusted · auto-connect on*, *No network*; a click opens Settings |
| 38 | **Backup servers** with a second real server (or the same one by another name), then make the main one unreachable: a wrong port, and separately its address blocked at the router while connected | It connects through the backup: *Connected — …, backup server …*. While connected, the drop reconnects through the backup. With the kill switch on, nothing else gets out in between |
| 39 | A backup server with a self-signed certificate | The prompt names that server; trusting it pins it next to the main server's pin, not over it |
| 40 | A profile used this month | *This month* above its settings adds up its lines in **Session History** |
| 41 | Disconnected: **Diagnostics** → **Test Connection** (⌘T), then again with a wrong password, a wrong port and Wi-Fi off | ✓ on all six steps, with the server's address, certificate expiry and the assigned address; then ✗ at the login, the port and the server name, each with what to check. `ifconfig` and `netstat -rn` stay the same throughout |
| 42 | Type in a profile field and press Return; ⌘K; **Session History → Clear** | Return does nothing, ⌘K connects, Clear asks first |
| 43 | Classic look on the smallest screen you have (or **Displays → Larger Text**) | The window fits and scrolls; every control can be reached |
| 44 | Let a profile fail to connect (wrong port), then select another one, and go back | The error shows only while the profile that failed is selected; **Connect** always connects the one named next to it |
