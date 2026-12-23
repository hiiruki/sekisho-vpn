#!/bin/sh
# End-to-end tunnel test against a local SoftEther VPN Server (SSTP + SecureNAT on 192.168.30.0/24), run by CI:
# TLS with a pinned self-signed certificate, SSTP crypto binding, MS-CHAPv2, IPCP, utun, split-tunnel subnet and
# hostname routes, disconnect cleanup, the session history and Test Connection. Needs sudo; usage: e2e.sh <SoftEther build dir>.
# Split tunnel only: a full tunnel would take the machine's own connection (and SecureNAT's) into the tunnel.
set -eu
SE=$1
SOCK=/tmp/sekisho-e2e.sock
cd "$(dirname "$0")/.."

# leave nothing running for the CI steps that follow
trap 'sudo pkill -x sstpd || true; sudo "$SE/vpnserver" stop || true' EXIT
sudo "$SE/vpnserver" start
for _ in $(seq 30); do nc -z 127.0.0.1 5555 2>/dev/null && break; sleep 1; done
vpncmd() { "$SE/vpncmd" localhost:5555 /SERVER "$@"; }
vpncmd /CMD ProtoOptionsSet SSTP /NAME:Enabled /VALUE:true # SoftEther 5 (4.x had SstpEnable)
vpncmd /CMD ProtoOptionsGet SSTP
vpncmd /ADMINHUB:DEFAULT /CMD UserCreate test /GROUP:none /REALNAME:none /NOTE:none
vpncmd /ADMINHUB:DEFAULT /CMD UserPasswordSet test /PASSWORD:e2e-pass
vpncmd /ADMINHUB:DEFAULT /CMD SecureNatEnable
# routes and DNS suffix handed to VPN clients over DHCP, which "Routes from the server" picks up (DHCPINFORM)
vpncmd /ADMINHUB:DEFAULT /CMD DhcpSet /START:192.168.30.10 /END:192.168.30.200 /MASK:255.255.255.0 /EXPIRE:7200 \
  /GW:192.168.30.1 /DNS:192.168.30.1 /DNS2:none /DOMAIN:corp.hiiruki.moe /LOG:yes \
  /PUSHROUTE:"10.123.0.0/255.255.0.0/192.168.30.1"
PIN=$(openssl s_client -connect 127.0.0.1:443 </dev/null 2>/dev/null | openssl x509 -outform der | shasum -a 256 | cut -d' ' -f1)
echo "server certificate SHA-256 $PIN"

# Test Connection, as the app runs it: without root, and it stops before the network would change
swift build --product selftest
expect() { # <expected result> <port> <password> <pin>
  for _ in 1 2 3; do # SoftEther now and then does not answer a login
    result=$("$(swift build --show-bin-path)/selftest" --test-connection 127.0.0.1 "$2" test@DEFAULT "$3" "$4" || true)
    case "$result" in "$1"*) echo "ok: $result"; return ;; esac
    echo "  (got $result)"
    sleep 3
  done
  echo "FAIL: expected $1"
  exit 1
}
expect "stage=address failure=- ip=192.168.30." 443 e2e-pass "$PIN"
expect "stage=login failure=login" 443 wrong-pass "$PIN"
expect "stage=certificate failure=wrongPin" 443 e2e-pass "$(printf '00%.0s' $(seq 32))"
expect "stage=port failure=refused" 4443 e2e-pass "$PIN"

swift build --product sstpd
sudo env SSTPD_SOCKET=$SOCK "$(swift build --show-bin-path)/sstpd" > /tmp/sstpd.log 2>&1 &
for _ in $(seq 30); do [ -S $SOCK ] && break; sleep 1; done

# root client: the helper accepts root without the app's code signature
sudo python3 - "$SOCK" "$PIN" <<'EOF'
import json, socket, subprocess, sys, threading, time

sock_path, pin = sys.argv[1], sys.argv[2]

def open_client():
    global s, f
    s = socket.socket(socket.AF_UNIX)
    s.connect(sock_path)
    f = s.makefile("rwb")

open_client()

def send(req):
    f.write((json.dumps(req) + "\n").encode())
    f.flush()

def wait(done, secs):
    s.settimeout(secs)
    end = time.time() + secs
    while time.time() < end:
        line = f.readline()
        if not line:
            sys.exit("helper closed the socket")
        e = json.loads(line)
        for l in e.get("log") or []:
            print("  |", l)
        st = e.get("status")
        if st and done(st):
            return st
    sys.exit("timeout")

def out(*cmd):
    return subprocess.run(cmd, capture_output=True, text=True).stdout

def check(ok, what):
    if not ok:
        sys.exit("FAIL: " + what)
    print("ok:", what)

wait(lambda st: True, 10)  # first event: current status and log backlog
profile = {
    "name": "e2e", "server": "127.0.0.1", "port": 443, "username": "test@DEFAULT", "password": "e2e-pass",
    "pinnedCert": pin, "routes": "192.168.30.0/24, example.com", "healthCheck": "example.com:80", "autoReconnect": False,
    "alwaysPin": True}

# Always pin: any other certificate is refused, whatever its trust
send({"cmd": "connect", "profile": dict(profile, pinnedCert="00" * 32)})
st = wait(lambda st: st["state"] == "disconnected" and st.get("message"), 60)
check("does not match the pinned certificate" in st["message"], "wrong pin refused: " + st["message"])
check(st.get("profileName") == "e2e", "the failure names its profile")

def connect(p, what):
    # SoftEther on the runners now and then never answers PPP authentication; a second attempt gets through
    for attempt in (1, 2):
        send({"cmd": "connect", "profile": p})
        st = wait(lambda st: st["state"] == "connected" or (st["state"] == "disconnected" and st.get("message")), 70)
        if st["state"] == "connected" or "timed out" not in st.get("message", "") or attempt == 2:
            break
        print("  (server did not answer, retrying once: " + st["message"] + ")")
        time.sleep(3)
    check(st["state"] == "connected", what + ": " + st.get("message", ""))
    return st

st = connect(profile, "connected")
ip, ifname = st["localIP"], st["interface"]
check(ip.startswith("192.168.30."), f"address {ip} from SecureNAT")
check(f"interface: {ifname}" in out("route", "-n", "get", "192.168.30.1"), f"subnet route via {ifname}")
check(subprocess.run(["ping", "-c", "3", "-t", "10", "192.168.30.1"]).returncode == 0, "ping through the tunnel")

# hostname: resolved by the VPN's DNS (SecureNAT) and routed by address
for _ in range(75):  # a first lookup can time out (30 s) and is retried every 10 s
    if f"interface: {ifname}" in out("route", "-n", "get", "example.com"):
        break
    time.sleep(1)
check(f"interface: {ifname}" in out("route", "-n", "get", "example.com"), f"example.com routed via {ifname}")
for _ in range(6):  # SoftEther's DNS can take minutes on the Intel runner
    code = out("curl", "-s", "-o", "/dev/null", "-w", "%{http_code}", "--max-time", "30", "http://example.com/")
    if code == "200":
        break
check(code == "200", f"HTTP through the tunnel ({code})")
wait(lambda st: st.get("reachable"), 180)  # the first check can come before the VPN's DNS answers; the next is 30 s later
print("ok: health check example.com:80 reachable through the tunnel")

send({"cmd": "disconnect"})
wait(lambda st: st["state"] == "disconnected", 15)
check(ifname not in out("ifconfig", "-l").split(), f"{ifname} removed")
check(f"interface: {ifname}" not in out("route", "-n", "get", "192.168.30.1"), "routes removed")
h = json.load(open("/var/db/sekisho.sessions.json"))
check(h and h[0]["profile"] == "e2e" and not h[0]["dropped"], "session recorded as disconnected")

# Routes from the server: split tunnel with the subnet SoftEther's DHCP pushes, nothing listed in the profile
time.sleep(2)
st = connect(dict(profile, routes="", healthCheck="", serverRoutes=True), "connected with server routes")
ifname = st["interface"]
check(f"interface: {ifname}" in out("route", "-n", "get", "10.123.4.5"), f"pushed 10.123.0.0/16 routed via {ifname}")
check(f"interface: {ifname}" not in out("route", "-n", "get", "1.1.1.1"), "everything else outside the tunnel")
send({"cmd": "disconnect"})
wait(lambda st: st["state"] == "disconnected", 15)

# Backup servers: nothing listens on the main server's port, so the session goes to the backup
time.sleep(2)
two = dict(profile, port=4443, routes="192.168.30.0/24", healthCheck="", autoReconnect=True,
           backupServers="127.0.0.1:443", backupPins={"127.0.0.1:443": pin})
st = connect(two, "connected although the main server is down")
check(st["server"] == "127.0.0.1:443", "to the backup server " + st["server"])
send({"cmd": "disconnect"})
wait(lambda st: st["state"] == "disconnected", 15)

# and a main server that dies in mid-session: a forwarder on its port, which then goes away
class Forwarder:
    def __init__(self):
        self.listener = socket.create_server(("127.0.0.1", 4443))
        self.socks = [self.listener]
        threading.Thread(target=self.accept, daemon=True).start()

    def accept(self):
        while True:
            try:
                a = self.listener.accept()[0]
            except OSError:
                return
            b = socket.create_connection(("127.0.0.1", 443))
            self.socks += [a, b]
            for pair in ((a, b), (b, a)):
                threading.Thread(target=self.copy, args=pair, daemon=True).start()

    def copy(self, src, dst):
        try:
            while data := src.recv(65536):
                dst.sendall(data)
        except OSError:
            pass

    def die(self):
        for x in self.socks:
            try:
                x.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass
            x.close()

time.sleep(2)
main = Forwarder()
st = connect(two, "connected again, the main server is back")
check(st["server"] == "127.0.0.1:4443", "to the main server " + st["server"])
main.die()
st = wait(lambda st: st["state"] == "connected" and st["server"] == "127.0.0.1:443", 180)
check(st["localIP"].startswith("192.168.30."), "main server gone, reconnected through the backup")
send({"cmd": "disconnect"})
wait(lambda st: st["state"] == "disconnected", 15)

# the app crashes or is force-quit: the socket closes without a disconnect, and the helper must not leave the tunnel up
time.sleep(2)  # as a person would: SoftEther is slow to take a new session right after the last one ended
st = connect(profile, "connected again")
ifname = st["interface"]
f.close(); s.close()
time.sleep(40)  # 30 s grace for a restarting app
check(ifname not in out("ifconfig", "-l").split(), f"{ifname} removed after the app went away")
open_client()
st = wait(lambda st: True, 10)
check(st["state"] == "disconnected", "helper reports disconnected")
print("e2e passed")
EOF
