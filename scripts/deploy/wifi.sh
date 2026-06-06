#!/usr/bin/env bash
# WiFi management helper for MomirPrinter. Run on the Pi.
#   wifi.sh list                       saved networks + current connection
#   wifi.sh status                     current mode / SSID / IP
#   sudo wifi.sh add "<SSID>" [pass]   save & connect to a network
#   sudo wifi.sh forget "<name>"       delete a saved network (never momir-ap)
set -euo pipefail

AP_CONN="momir-ap"

usage() {
  sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'
}

need_root() {
  [ "$(id -u)" -eq 0 ] || { echo "Error: '$1' needs root — run: sudo $0 $1 ..." >&2; exit 1; }
}

wlan_field() {  # $1 = field index (2=STATE, 3=CONNECTION) from device status
  nmcli -t -f DEVICE,STATE,CONNECTION device status | awk -F: -v i="$1" '$1=="wlan0"{print $i}'
}

case "${1:-}" in
  list)
    echo "Saved WiFi networks:"
    nmcli -t -f NAME,TYPE connection show | while IFS=: read -r name type; do
      [ "$type" = "802-11-wireless" ] || continue
      [ "$name" = "$AP_CONN" ] && echo "  - $name (hotspot)" || echo "  - $name"
    done
    echo "Current: $(wlan_field 2) ($(wlan_field 3))"
    echo "IP: $(hostname -I 2>/dev/null | awk '{print $1}')"
    ;;
  status)
    echo "wlan0: $(wlan_field 2) -> $(wlan_field 3)"
    echo "IP: $(hostname -I 2>/dev/null | awk '{print $1}')"
    ;;
  add)
    need_root add
    ssid="${2:-}"; pass="${3:-}"
    [ -z "$ssid" ] && { echo "Error: SSID required" >&2; usage; exit 1; }
    # Create a persistent profile (con-name = SSID). `nmcli device wifi connect`
    # makes an auto-generated profile that NM deletes if a later activation fails,
    # silently losing the saved network; a `connection add` profile survives that.
    nmcli connection delete "$ssid" >/dev/null 2>&1 || true   # idempotent re-add
    if [ -n "$pass" ]; then
      nmcli connection add type wifi con-name "$ssid" ifname wlan0 ssid "$ssid" \
        wifi-sec.key-mgmt wpa-psk wifi-sec.psk "$pass"
    else
      nmcli connection add type wifi con-name "$ssid" ifname wlan0 ssid "$ssid"
    fi
    nmcli connection up "$ssid"
    ;;
  forget)
    need_root forget
    name="${2:-}"
    [ -z "$name" ] && { echo "Error: connection name required (see: wifi.sh list)" >&2; exit 1; }
    if [ "$name" = "$AP_CONN" ]; then
      echo "Refusing to delete $AP_CONN (needed for hotspot fallback)." >&2; exit 1
    fi
    [ "$name" = "$(wlan_field 3)" ] && echo "Warning: '$name' is active; deleting will disconnect wlan0."
    nmcli connection delete "$name"
    ;;
  *)
    usage; exit 1 ;;
esac
