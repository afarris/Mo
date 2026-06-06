#!/usr/bin/env bash
set -euo pipefail

# Run this script ON the Raspberry Pi.
# Installs:
#   1. Software WiFi mode selection (boot grace + watchdog) via install_netwatch.sh —
#      connects to a saved network if one is in range, else runs the MomirPrinter AP.
#   2. momir.service            — Flask app (starts after network is up)
#
# NetworkManager profile created below if missing:
#   momir-ap   — hotspot (MomirPrinter / prompted at install time), autoconnect=no

PROJECT_DIR="${PROJECT_DIR:-$HOME/Mo}"
SERVICE_NAME="${SERVICE_NAME:-momir}"
SERVICE_PATH="/etc/systemd/system/${SERVICE_NAME}.service"

# Prompt for hotspot password if not set via environment
if [[ -z "${HOTSPOT_PASSWORD:-}" ]]; then
  read -rsp "Enter hotspot password for MomirPrinter AP: " HOTSPOT_PASSWORD
  echo
fi

if [[ ! -d "$PROJECT_DIR" ]]; then
  echo "Project directory not found: $PROJECT_DIR" >&2
  exit 1
fi

if [[ ! -x "$PROJECT_DIR/momir_env/bin/python3" ]]; then
  echo "Virtualenv missing at $PROJECT_DIR/momir_env/bin/python3" >&2
  echo "Create it first:"
  echo "  cd $PROJECT_DIR"
  echo "  python3 -m venv momir_env"
  echo "  source momir_env/bin/activate"
  echo "  pip install -r requirements.txt"
  exit 1
fi

# ── System libraries Pillow's wheels link against ─────────────────────────────
# Pi OS Lite doesn't ship these; without them the app crash-loops on startup
# with e.g. "ImportError: libopenjp2.so.7: cannot open shared object file".
echo "Installing image libraries Pillow needs (OpenJPEG, LCMS, FreeType, WebP)..."
sudo apt-get update
sudo apt-get install -y libopenjp2-7 liblcms2-2 libfreetype6 libwebpdemux2 libwebpmux3

cat > /tmp/${SERVICE_NAME}.service <<EOF
[Unit]
Description=MomirPrinter Flask App
After=network-online.target momir-netswitch.service
Wants=network-online.target momir-netswitch.service

[Service]
Type=simple
User=$USER
WorkingDirectory=$PROJECT_DIR
Environment=PYTHONUNBUFFERED=1
ExecStart=$PROJECT_DIR/momir_env/bin/python3 -m flask --app app run --host 0.0.0.0 --port 8000
Restart=always
RestartSec=2

[Install]
WantedBy=multi-user.target
EOF

sudo mv /tmp/${SERVICE_NAME}.service "$SERVICE_PATH"

# ── Add user to lp group for USB printer access (/dev/usb/lp0) ───────────────
sudo usermod -aG lp "$USER"
echo "User $USER added to lp group (USB printer access)"

# ── Create momir-ap hotspot profile (autoconnect=no — netswitch handles it) ───
if ! nmcli connection show momir-ap &>/dev/null; then
  echo "Creating momir-ap hotspot profile..."
  sudo nmcli connection add \
    type wifi ifname wlan0 con-name momir-ap ssid MomirPrinter \
    mode ap ipv4.method shared \
    wifi-sec.key-mgmt wpa-psk wifi-sec.psk "$HOTSPOT_PASSWORD" \
    connection.autoconnect no
  echo "momir-ap profile created (autoconnect=no)"
else
  # Ensure existing profile has autoconnect disabled
  sudo nmcli connection modify momir-ap autoconnect no
  echo "momir-ap profile already exists — autoconnect=no enforced"
fi

# ── Install software WiFi mode selection (boot grace + watchdog + iw) ─────────
sudo bash "$PROJECT_DIR/scripts/deploy/install_netwatch.sh"

# ── Install and start main momir service ──────────────────────────────────────
sudo systemctl daemon-reload
sudo systemctl enable "$SERVICE_NAME"
sudo systemctl restart "$SERVICE_NAME"

# ── Set hostname to mo (→ mo.local via mDNS) ────────────────────────────────
sudo sed -i 's/preserve_hostname: false/preserve_hostname: true/' /etc/cloud/cloud.cfg 2>/dev/null || true
echo 'mo' | sudo tee /etc/hostname > /dev/null
sudo sed -i "s/$(hostname)/mo/g" /etc/hosts 2>/dev/null || true
sudo hostnamectl set-hostname mo
echo "Hostname set to mo (will be mo.local after reboot)"

# ── Install nginx reverse proxy (port 80 → Flask 8000) ───────────────────────
sudo apt-get install -y nginx 2>&1 | tail -3
sudo tee /etc/nginx/sites-available/momir > /dev/null << 'NGINXEOF'
server {
    listen 80 default_server;
    server_name _;
    location / {
        proxy_pass http://127.0.0.1:8000;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
    }
}
NGINXEOF
sudo rm -f /etc/nginx/sites-enabled/default
sudo ln -sf /etc/nginx/sites-available/momir /etc/nginx/sites-enabled/momir
sudo nginx -t && sudo systemctl enable nginx && sudo systemctl restart nginx
echo "nginx configured (http://mo.local after reboot)"

sudo systemctl --no-pager --full status "$SERVICE_NAME" | sed -n '1,20p'

echo "Service installed: $SERVICE_NAME"
echo "Logs: sudo journalctl -u $SERVICE_NAME -f"
echo "Reboot for mo.local to take effect"
