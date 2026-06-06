# Deploying to Raspberry Pi

The Pi is the **runtime machine**. All build steps happen on Mac first. See [update.md](update.md) for the build pipeline.

## Pi Details

| Item | Value |
|---|---|
| SSH hostname | `mo.local` |
| App URL | `http://mo.local` (via nginx on port 80) |
| User | `<your-pi-user>` |
| Flask service | `momir` (systemd) |
| Printer | `/dev/usb/lp0` |

---

## One-time Pi Setup

### 1. Install the systemd service (run on Pi)

```bash
cd ~/Mo
./scripts/deploy/install_momir_service.sh
```

This installs:
- system libraries Pillow links against (`libopenjp2-7`, `liblcms2-2`, `libfreetype6`, `libwebpdemux2`, `libwebpmux3`) — without these the app crash-loops with `ImportError: libopenjp2.so.7`
- `momir-netswitch.service` — reads GPIO14 switch at boot, selects WiFi mode, drives GPIO15 LED
- `momir.service` — Flask app, starts after network is up, auto-restarts on crash

### 2. nginx reverse proxy

nginx proxies port 80 → Flask port 5000. Config at `/etc/nginx/sites-available/momir`.

---

## Deploying Updates from Mac

Copy `config.example.sh` to `config.sh` and fill in your Pi username and path (it's gitignored):

```bash
cp config.example.sh config.sh
# edit config.sh: set PI_USER to your Pi username
```

Then deploy:

```bash
source config.sh && scripts/deploy/deploy_pi.sh
```

What it does:
1. Rsyncs project files to Pi over SSH (excludes `momir_env`, the entire `images/` folder, `cards_json`, `.git`). The Pi gets `images_dithered/` only.
2. Restarts the `momir` systemd service

### Options

```bash
source config.sh && scripts/deploy/deploy_pi.sh --dry-run      # preview only
source config.sh && scripts/deploy/deploy_pi.sh --target mo.local
```

The script auto-tries multiple targets: `mo.local`, `10.42.0.1`, `192.168.4.1`.

You can set up a shell alias for convenience:
```bash
alias deploy-momir='bash /path/to/Mo/scripts/deploy/deploy_pi.sh'
```

---

## Network Modes

WiFi mode is chosen **in software** — no hardware switch. On boot the Pi runs the
`MomirPrinter` AP for ~30s (a grace window to grab it for recovery), then a watchdog
(`momir-netwatch.timer`, every 60s) keeps it on the best available saved network:

- On a saved network that's in range → stay connected (never scans or bounces it).
- In AP mode **with a client connected** → hold the AP, no scan (so the connected user
  isn't interrupted — connecting during the boot grace window keeps the AP up as long as
  you stay on it).
- In AP mode with no clients, or disconnected → scan; join a saved network if one is in
  range, else run the `MomirPrinter` AP.

If home WiFi disappears the Pi falls back to the AP; when it returns, it rejoins.

### Manage saved networks (run on Pi)

```bash
scripts/deploy/wifi.sh list                      # saved networks + current connection
sudo scripts/deploy/wifi.sh add "<SSID>" "<pw>"  # save & connect to a network
sudo scripts/deploy/wifi.sh forget "<name>"      # remove a bad/stale network (never momir-ap)
```

### Recovery

If it joins a network where `mo.local` won't resolve, use the boot grace window:
power-cycle, join the `MomirPrinter` hotspot within ~30s, then `ssh afarris@10.42.0.1`
and fix it with `wifi.sh forget`/`add`. Staying connected to the hotspot holds it open.

### Install / update

`scripts/deploy/install_netwatch.sh` (run with `sudo`, or via `install_momir_service.sh`)
installs `iw` plus the boot-grace and watchdog systemd units.

---

## Service Management (on Pi)

```bash
sudo systemctl status momir
sudo systemctl restart momir
sudo systemctl stop momir
journalctl -u momir -f       # live logs
```

---

## Troubleshooting

### Pi becomes unreachable after idle (WiFi power management)

**Symptom:** App works fine during active use but stops responding after sitting idle for a while. SSH also times out.

**Cause:** The Pi's WiFi chip enters power-save mode when traffic drops, causing the router to consider it disconnected.

**Fix:** A cron job on the Pi pings the router every minute to keep the radio awake:

```bash
# Check current cron (on Pi)
crontab -l

# Add keepalive if missing
(crontab -l 2>/dev/null; echo '* * * * * ping -c 1 192.168.1.1 > /dev/null 2>&1') | crontab -
```

In **hotspot mode** the Pi is the AP so its radio never sleeps — the ping simply fails silently and is harmless.