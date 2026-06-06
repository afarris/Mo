#!/usr/bin/env bash
# Install/upgrade the software WiFi mode selector (replaces the GPIO switch).
# Idempotent and non-interactive. Run on the Pi as root:  sudo bash install_netwatch.sh
#
# Installs `iw`, the boot-grace + watchdog systemd units, and the watchdog timer.
# Does NOT start the boot-grace service (that AP-forcing only takes effect on the
# next reboot); it DOES run the watchdog once, which no-ops while on a saved network.
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Run with sudo: sudo bash $0" >&2; exit 1; }

PROJECT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
NETSWITCH="$PROJECT_DIR/app/netswitch.py"
[ -f "$NETSWITCH" ] || { echo "netswitch.py not found at $NETSWITCH" >&2; exit 1; }

echo "Installing iw (AP client detection)..."
apt-get install -y iw

echo "Writing systemd units..."
cat > /etc/systemd/system/momir-netswitch.service <<EOF
[Unit]
Description=MomirPrinter boot network grace (AP for first ~60s)
After=NetworkManager.service
Wants=NetworkManager.service

[Service]
Type=oneshot
ExecStart=/usr/bin/python3 $NETSWITCH --boot

[Install]
WantedBy=multi-user.target
EOF

cat > /etc/systemd/system/momir-netwatch.service <<EOF
[Unit]
Description=MomirPrinter network watchdog
After=NetworkManager.service
Wants=NetworkManager.service

[Service]
Type=oneshot
ExecStart=/usr/bin/python3 $NETSWITCH
EOF

cat > /etc/systemd/system/momir-netwatch.timer <<EOF
[Unit]
Description=Run MomirPrinter network watchdog periodically

[Timer]
OnBootSec=30
OnUnitActiveSec=60

[Install]
WantedBy=timers.target
EOF

systemctl daemon-reload
systemctl enable momir-netswitch.service     # boot grace — enabled, NOT started now
systemctl enable --now momir-netwatch.timer  # periodic watchdog

echo "Running the watchdog once (no-op if already on a saved network)..."
systemctl start momir-netwatch.service || true

echo
echo "Done. Watchdog active (every 60s). Boot-grace AP takes effect on NEXT reboot."
journalctl -u momir-netwatch -n 5 --no-pager 2>/dev/null || true
