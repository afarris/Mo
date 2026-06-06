#!/usr/bin/env python3
"""Software WiFi mode selection for MomirPrinter — no hardware switch.

Run as root by systemd:
  netswitch.py --boot     boot grace: bring up the MomirPrinter AP (held ~60s by the timer)
  netswitch.py            watchdog: connect to the best available saved network, else AP
  netswitch.py --dry-run  print the decision and change nothing (safe to run as any user)

Watchdog decision:
  - already on a saved STA connection -> do nothing, NO scan
  - in AP mode with >=1 connected client -> hold AP, NO scan (don't disrupt the user)
  - AP with no clients, or disconnected -> scan; join a saved network if its SSID is
    in range, else ensure the AP is up
Bringing a STA connection up automatically drops the AP (single radio) and vice-versa.
"""

import argparse
import subprocess
import sys
import time

AP_CONN = 'momir-ap'
WIFI_TYPES = ('802-11-wireless', 'wifi')

# How long (seconds) to hold the boot-time AP grace window before the watchdog
# may switch away.
GRACE_SECONDS = 60


def uptime():
    try:
        with open('/proc/uptime') as f:
            return float(f.read().split()[0])
    except OSError:
        return float('inf')


def nmcli(*args):
    return subprocess.run(['nmcli', *args], capture_output=True, text=True)


def _terse_rows(out):
    """Parse `nmcli -t` output into field lists, honoring ':' escaped as '\\:'."""
    for line in out.splitlines():
        if not line:
            continue
        fields, buf, i = [], '', 0
        while i < len(line):
            c = line[i]
            if c == '\\' and i + 1 < len(line):
                buf += line[i + 1]
                i += 2
            elif c == ':':
                fields.append(buf)
                buf = ''
                i += 1
            else:
                buf += c
                i += 1
        fields.append(buf)
        yield fields


def active_wlan_conn():
    """Name of the connection active on wlan0, or None."""
    r = nmcli('-t', '-f', 'DEVICE,STATE,CONNECTION', 'device', 'status')
    for f in _terse_rows(r.stdout):
        if len(f) >= 3 and f[0] == 'wlan0':
            return f[2] or None
    return None


def saved_wifi_profiles():
    """[(name, ssid)] for saved wifi profiles, excluding the AP."""
    r = nmcli('-t', '-f', 'NAME,TYPE', 'connection', 'show')
    out = []
    for f in _terse_rows(r.stdout):
        if len(f) < 2 or f[1] not in WIFI_TYPES or f[0] == AP_CONN:
            continue
        name = f[0]
        s = nmcli('-t', '-f', '802-11-wireless.ssid', 'connection', 'show', name)
        ssid = ''
        for sf in _terse_rows(s.stdout):
            if len(sf) >= 2 and sf[0] == '802-11-wireless.ssid':
                ssid = sf[1]
        out.append((name, ssid))
    return out


def available_ssids():
    r = nmcli('-t', '-f', 'SSID', 'device', 'wifi', 'list', '--rescan', 'yes')
    return {f[0] for f in _terse_rows(r.stdout) if f and f[0]}


def ap_client_count():
    """Stations associated with the AP on wlan0. 0 if iw is unavailable (recoverable)."""
    try:
        r = subprocess.run(['iw', 'dev', 'wlan0', 'station', 'dump'],
                           capture_output=True, text=True)
    except FileNotFoundError:
        print('[netswitch] iw not installed — assuming 0 AP clients', file=sys.stderr, flush=True)
        return 0
    if r.returncode != 0:
        return 0
    return sum(1 for ln in r.stdout.splitlines() if ln.startswith('Station'))


def bring_up(conn, dry_run):
    print(f'[netswitch] -> activate {conn}', flush=True)
    if dry_run:
        return
    res = nmcli('connection', 'up', conn)
    if res.returncode != 0:
        print(f'[netswitch] nmcli up {conn} failed: {res.stderr.strip()}',
              file=sys.stderr, flush=True)


def boot_grace(dry_run):
    print(f'[netswitch] boot grace -> AP mode (held ~{GRACE_SECONDS}s)', flush=True)
    if dry_run:
        return
    # Win the race against NetworkManager autoconnecting home on wlan0: free the
    # radio (which also inhibits autoconnect) then bring up the AP, with retries.
    for attempt in range(1, 6):
        nmcli('device', 'disconnect', 'wlan0')
        res = nmcli('connection', 'up', AP_CONN)
        if res.returncode == 0:
            print(f'[netswitch] AP up (attempt {attempt})', flush=True)
            return
        print(f'[netswitch] AP up attempt {attempt} failed: {res.stderr.strip()}', flush=True)
        time.sleep(2)
    print('[netswitch] boot grace: could not bring up AP', file=sys.stderr, flush=True)


def watchdog(dry_run):
    up = uptime()
    if up < GRACE_SECONDS:
        print(f'[netswitch] boot grace window ({up:.0f}s < {GRACE_SECONDS}s) -> no action', flush=True)
        return
    active = active_wlan_conn()
    saved = saved_wifi_profiles()
    saved_names = {n for n, _ in saved}

    # Healthy on a saved network: leave it alone, don't scan/bounce it.
    if active and active != AP_CONN and active in saved_names:
        print(f'[netswitch] on saved STA {active} -> no action (no scan)', flush=True)
        return

    # In AP mode with someone connected: hold AP, don't scan (would blip them).
    if active == AP_CONN:
        clients = ap_client_count()
        if clients > 0:
            print(f'[netswitch] AP has {clients} client(s) -> hold AP (no scan)', flush=True)
            return

    # AP with no clients, or disconnected: scan and decide.
    avail = available_ssids()
    reachable = [n for n, ssid in saved if ssid and ssid in avail]
    print(f'[netswitch] active={active} saved={sorted(saved_names)} reachable={reachable}', flush=True)
    if reachable:
        if active != reachable[0]:
            bring_up(reachable[0], dry_run)
        else:
            print(f'[netswitch] already on {active} -> no action', flush=True)
    elif active != AP_CONN:
        bring_up(AP_CONN, dry_run)
    else:
        print('[netswitch] no saved network in range -> stay in AP', flush=True)


def main():
    ap = argparse.ArgumentParser(description='Software WiFi mode selection')
    ap.add_argument('--boot', action='store_true', help='Boot grace: bring up the AP')
    ap.add_argument('--dry-run', action='store_true', help='Print the decision, change nothing')
    args = ap.parse_args()
    if args.boot:
        boot_grace(args.dry_run)
    else:
        watchdog(args.dry_run)


if __name__ == '__main__':
    main()
